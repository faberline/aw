//! The coverage ratchet script of standard S8,
//! `.github/actions/coverage/check.sh`. It needs bash, jq and python3 3.11
//! or later, as on the GitHub runners.

use std::path::{Path, PathBuf};
use std::process::{Command, Output};

use serde_json::{Value, json};

const SCRIPT: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/.github/actions/coverage/check.sh"
);

/// A fresh directory with a `cargo llvm-cov --json --summary-only` file.
/// `files` are (path, lines, covered lines).
fn workspace(name: &str, files: &[(&str, u64, u64)]) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("aw-it-cov-{}-{name}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let root = dir.display().to_string();
    let files: Vec<Value> = files
        .iter()
        .map(|(path, count, covered)| {
            json!({
                "filename": format!("{root}/{path}"),
                "summary": {"lines": {
                    "count": count,
                    "covered": covered,
                    "percent": *covered as f64 / *count as f64 * 100.0,
                }},
            })
        })
        .collect();
    let summary = json!({"data": [{"files": files}], "type": "llvm.coverage.json.export"});
    std::fs::write(dir.join("summary.json"), summary.to_string()).unwrap();
    dir
}

fn write(dir: &Path, name: &str, text: &str) -> String {
    let path = dir.join(name);
    std::fs::write(&path, text).unwrap();
    path.display().to_string()
}

fn check(dir: &Path, config: &str, base: Option<&str>) -> (Output, Value) {
    let mut command = Command::new("bash");
    command
        .arg(SCRIPT)
        .arg(dir.join("summary.json"))
        .arg(config)
        .args(base)
        .env("COVERAGE_ROOT", dir)
        .env_remove("GITHUB_STEP_SUMMARY");
    let out = command.output().unwrap();
    let report = serde_json::from_slice(&out.stdout).unwrap_or(Value::Null);
    (out, report)
}

fn status<'a>(report: &'a Value, check: &str) -> &'a str {
    report["findings"]
        .as_array()
        .unwrap()
        .iter()
        .find(|f| f["check"] == check)
        .and_then(|f| f["status"].as_str())
        .unwrap()
}

const FILES: &[(&str, u64, u64)] = &[("src/a.rs", 100, 90), ("src/main.rs", 100, 60)];

#[test]
fn a_baseline_at_the_measured_value_passes() {
    let dir = workspace("pass", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.0\ntarget = 100\n",
    );
    let base = write(
        &dir,
        "base.toml",
        "[standards.coverage]\nline = 74.5\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, Some(&base));
    assert!(out.status.success(), "{report}");
    assert_eq!(report["measured"], 75.0);
    for id in ["COV1", "COV2", "COV3", "COV4", "COV5"] {
        assert_eq!(status(&report, id), "pass", "{id}: {report}");
    }
    assert_eq!(report["most_uncovered"][0]["file"], "src/main.rs");
    assert_eq!(report["most_uncovered"][0]["uncovered"], 40);
}

#[test]
fn coverage_below_the_baseline_fails_cov3() {
    let dir = workspace("drop", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.2\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, None);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(status(&report, "COV3"), "fail");
    assert_eq!(status(&report, "COV5"), "skipped");
}

#[test]
fn a_drop_inside_the_tolerance_passes() {
    let dir = workspace("noise", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.1\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, None);
    assert!(out.status.success(), "{report}");
}

#[test]
fn a_stale_baseline_only_warns_in_cov4_with_the_new_value() {
    // aw#551: a feature PR must not have to edit `line`, so a stale line is
    // a warning. COV3 and COV5 still keep the ratchet.
    let dir = workspace("stale", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, None);
    assert!(out.status.success(), "{report}");
    assert_eq!(status(&report, "COV4"), "warn");
    let detail = report["findings"][3]["detail"].as_str().unwrap();
    assert!(detail.contains("raised to 75"), "{detail}");
}

#[test]
fn an_unchanged_line_passes_when_main_moved_up() {
    // Two parallel PRs: neither edits `line`, so neither conflicts.
    let dir = workspace("unchanged", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let base = write(
        &dir,
        "base.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, Some(&base));
    assert!(out.status.success(), "{report}");
    assert_eq!(status(&report, "COV5"), "pass");
}

#[test]
fn a_lower_baseline_than_the_base_fails_cov5() {
    let dir = workspace("lowered", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.0\ntarget = 100\n",
    );
    let base = write(
        &dir,
        "base.toml",
        "[standards.coverage]\nline = 80.0\ntarget = 100\n",
    );
    let (out, report) = check(&dir, &config, Some(&base));
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(status(&report, "COV5"), "fail");
}

#[test]
fn a_base_without_the_section_skips_cov5() {
    let dir = workspace("first", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.0\ntarget = 100\n",
    );
    let missing = dir.join("no-base.toml").display().to_string();
    let (out, report) = check(&dir, &config, Some(&missing));
    assert!(out.status.success(), "{report}");
    assert_eq!(status(&report, "COV5"), "skipped");
}

#[test]
fn no_section_fails_cov1_and_names_the_measured_value() {
    let dir = workspace("none", FILES);
    let config = write(&dir, "aw.toml", "[project]\nname = \"x\"\n");
    let (out, report) = check(&dir, &config, None);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(status(&report, "COV1"), "fail");
    let detail = report["findings"][0]["detail"].as_str().unwrap();
    assert!(detail.contains("line = 75"), "{detail}");
}

#[test]
fn a_target_other_than_100_fails_cov1() {
    let dir = workspace("target", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 75.0\ntarget = 80\n",
    );
    let (_, report) = check(&dir, &config, None);
    assert_eq!(status(&report, "COV1"), "fail");
}

#[test]
fn an_exclude_removes_its_files_from_the_total() {
    let dir = workspace("exclude", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 90.0\ntarget = 100\n\n\
         [[standards.coverage.exclude]]\npath = '^src/main\\.rs$'\nreason = \"covered by e2e\"\n",
    );
    let (out, report) = check(&dir, &config, None);
    assert!(out.status.success(), "{report}");
    assert_eq!(report["measured"], 90.0);
    assert_eq!(report["excluded_files"], 1);
    assert_eq!(report["new_excludes"][0], "^src/main\\.rs$");
}

#[test]
fn an_exclude_without_a_reason_fails_cov2() {
    let dir = workspace("reason", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 90.0\ntarget = 100\n\n\
         [[standards.coverage.exclude]]\npath = '^src/main\\.rs$'\n",
    );
    let (out, report) = check(&dir, &config, None);
    assert_eq!(out.status.code(), Some(1));
    assert_eq!(status(&report, "COV2"), "fail");
}

fn check_with_base_measured(dir: &Path, config: &str, measured: &str) -> (Output, Value) {
    let out = Command::new("bash")
        .arg(SCRIPT)
        .arg(dir.join("summary.json"))
        .arg(config)
        .env("COVERAGE_ROOT", dir)
        .env("COVERAGE_BASE_MEASURED", measured)
        .env_remove("GITHUB_STEP_SUMMARY")
        .output()
        .unwrap();
    let report = serde_json::from_slice(&out.stdout).unwrap_or(Value::Null);
    (out, report)
}

#[test]
fn a_pr_half_a_point_below_the_base_measured_value_fails_cov6() {
    // aw#551: `line` can lag behind main, so COV6 compares with what the
    // base commit measured. This run measures 75; main measured 75.5.
    let dir = workspace("cov6-fail", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let (out, report) = check_with_base_measured(&dir, &config, "75.5");
    assert_eq!(out.status.code(), Some(1), "{report}");
    assert_eq!(status(&report, "COV6"), "fail");
    // COV3 and COV5 alone would have passed: line is 74 and measured is 75.
    assert_eq!(status(&report, "COV3"), "pass");
}

#[test]
fn a_pr_within_noise_of_the_base_measured_value_passes_cov6() {
    let dir = workspace("cov6-pass", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let (out, report) = check_with_base_measured(&dir, &config, "75.05");
    assert!(out.status.success(), "{report}");
    assert_eq!(status(&report, "COV6"), "pass");
}

#[test]
fn cov6_is_skipped_without_a_base_measured_value() {
    let dir = workspace("cov6-skip", FILES);
    let config = write(
        &dir,
        "aw.toml",
        "[standards.coverage]\nline = 74.0\ntarget = 100\n",
    );
    let (_, report) = check(&dir, &config, None);
    assert_eq!(status(&report, "COV6"), "skipped");
}

/// A fake `gh` that answers the three calls of base-measured.sh from a
/// table: `message` is the annotation of check run 7 on the base commit.
fn base_measured(message: Option<&str>) -> String {
    let dir = std::env::temp_dir().join(format!(
        "aw-it-basem-{}-{}",
        std::process::id(),
        message.is_some()
    ));
    std::fs::create_dir_all(&dir).unwrap();
    let annotations = match message {
        Some(m) => json!([{"title": "aw-coverage", "message": m}]),
        None => json!([]),
    };
    let fake = format!(
        r#"#!/usr/bin/env bash
args="$*"
case "$args" in
  *"commits?sha="*) echo basesha ;;
  *"/check-runs?"*) echo 3; echo 7 ;;
  *"/annotations"*) echo '{annotations}' | jq -r "${{@: -1}}" ;;
esac
"#
    );
    // The fake ignores --jq for the first two calls and applies it for the
    // annotations call, like gh does.
    std::fs::write(dir.join("gh"), fake).unwrap();
    Command::new("chmod")
        .arg("+x")
        .arg(dir.join("gh"))
        .status()
        .unwrap();
    let path = format!("{}:{}", dir.display(), std::env::var("PATH").unwrap());
    let script = concat!(
        env!("CARGO_MANIFEST_DIR"),
        "/.github/actions/coverage/base-measured.sh"
    );
    let out = Command::new("bash")
        .args([script, "faberline/x", "abc"])
        .env("PATH", path)
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    String::from_utf8(out.stdout).unwrap().trim().to_string()
}

#[test]
fn the_base_measured_value_is_read_from_the_annotation() {
    assert_eq!(base_measured(Some("measured=83.32")), "83.32");
}

#[test]
fn no_annotation_prints_nothing() {
    assert_eq!(base_measured(None), "");
}

/// One file of 10000 lines, so `covered` is the measured value in whole
/// hundredths.
fn measured_workspace(name: &str, covered: u64) -> PathBuf {
    workspace(name, &[("src/a.rs", 10_000, covered)])
}

/// (limit, covered lines at limit minus 0.1). In floating point each limit
/// minus 0.1 is more than the measured value: 87.06 - 0.1 is
/// 86.96000000000001. The first pair is defer pull request 322.
const AT_THE_LIMIT: &[(&str, u64)] = &[("87.06", 8696), ("64.01", 6391), ("73.84", 7374)];

#[test]
fn a_pr_exactly_at_the_base_measured_value_minus_the_tolerance_passes_cov6() {
    for (base, covered) in AT_THE_LIMIT {
        let dir = measured_workspace(&format!("cov6-at-{covered}"), *covered);
        let config = write(
            &dir,
            "aw.toml",
            "[standards.coverage]\nline = 50.0\ntarget = 100\n",
        );
        let (out, report) = check_with_base_measured(&dir, &config, base);
        assert_eq!(report["measured"], *covered as f64 / 100.0, "{report}");
        assert_eq!(status(&report, "COV6"), "pass", "{base}: {report}");
        assert!(out.status.success(), "{report}");
    }
}

#[test]
fn a_pr_one_hundredth_below_the_cov6_limit_fails() {
    for (base, covered) in AT_THE_LIMIT {
        let dir = measured_workspace(&format!("cov6-below-{covered}"), covered - 1);
        let config = write(
            &dir,
            "aw.toml",
            "[standards.coverage]\nline = 50.0\ntarget = 100\n",
        );
        let (out, report) = check_with_base_measured(&dir, &config, base);
        assert_eq!(report["measured"], (covered - 1) as f64 / 100.0, "{report}");
        assert_eq!(status(&report, "COV6"), "fail", "{base}: {report}");
        assert_eq!(out.status.code(), Some(1), "{report}");
    }
}

#[test]
fn a_measured_value_exactly_at_line_minus_the_tolerance_passes_cov3() {
    for (line, covered) in AT_THE_LIMIT {
        let dir = measured_workspace(&format!("cov3-at-{covered}"), *covered);
        let config = write(
            &dir,
            "aw.toml",
            &format!("[standards.coverage]\nline = {line}\ntarget = 100\n"),
        );
        let (out, report) = check(&dir, &config, None);
        assert_eq!(report["measured"], *covered as f64 / 100.0, "{report}");
        assert_eq!(status(&report, "COV3"), "pass", "{line}: {report}");
        assert!(out.status.success(), "{report}");
    }
}

#[test]
fn a_measured_value_one_hundredth_below_the_cov3_limit_fails() {
    for (line, covered) in AT_THE_LIMIT {
        let dir = measured_workspace(&format!("cov3-below-{covered}"), covered - 1);
        let config = write(
            &dir,
            "aw.toml",
            &format!("[standards.coverage]\nline = {line}\ntarget = 100\n"),
        );
        let (out, report) = check(&dir, &config, None);
        assert_eq!(report["measured"], (covered - 1) as f64 / 100.0, "{report}");
        assert_eq!(status(&report, "COV3"), "fail", "{line}: {report}");
        assert_eq!(out.status.code(), Some(1), "{report}");
    }
}

#[test]
fn cov4_passes_exactly_at_line_plus_the_slack_and_warns_one_hundredth_above() {
    // In floating point 63.51 + 0.5 is less than 64.01.
    let config_text = "[standards.coverage]\nline = 63.51\ntarget = 100\n";
    let dir = measured_workspace("cov4-at", 6401);
    let config = write(&dir, "aw.toml", config_text);
    let (_, report) = check(&dir, &config, None);
    assert_eq!(report["measured"], 64.01, "{report}");
    assert_eq!(status(&report, "COV4"), "pass", "{report}");

    let dir = measured_workspace("cov4-above", 6402);
    let config = write(&dir, "aw.toml", config_text);
    let (_, report) = check(&dir, &config, None);
    assert_eq!(report["measured"], 64.02, "{report}");
    assert_eq!(status(&report, "COV4"), "warn", "{report}");
}
