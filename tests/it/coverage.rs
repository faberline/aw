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

const FILES_SCRIPT: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/.github/actions/coverage/files.sh"
);

/// The data that check.sh writes to COVERAGE_FILES_OUT.
fn files_of(dir: &Path) -> String {
    let config = write(
        dir,
        "aw.toml",
        "[standards.coverage]\nline = 50.0\ntarget = 100\n",
    );
    let path = dir.join("files.txt");
    let out = Command::new("bash")
        .arg(SCRIPT)
        .arg(dir.join("summary.json"))
        .arg(config)
        .env("COVERAGE_ROOT", dir)
        .env("COVERAGE_FILES_OUT", &path)
        .env_remove("GITHUB_STEP_SUMMARY")
        .output()
        .unwrap();
    let report: Value = serde_json::from_slice(&out.stdout).unwrap();
    assert!(report.get("uncovered_files").is_none(), "{report}");
    path.display().to_string()
}

fn files_sh(args: &[&str]) -> String {
    let out = Command::new("bash")
        .arg(FILES_SCRIPT)
        .args(args)
        .env_remove("GITHUB_STEP_SUMMARY")
        .output()
        .unwrap();
    assert!(
        out.status.success(),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    String::from_utf8(out.stdout).unwrap()
}

#[test]
fn the_change_per_file_is_printed_and_recorded() {
    // faberline/aw#824 item 6: a cloud run cannot download the artifact.
    let base = files_of(&workspace(
        "files-base",
        &[
            ("src/a.rs", 100, 90),
            ("src/b c.rs", 50, 40),
            ("src/s.rs", 9, 8),
        ],
    ));
    let head = files_of(&workspace(
        "files-head",
        &[
            ("src/a.rs", 100, 80),
            ("src/b c.rs", 50, 50),
            ("src/s.rs", 9, 8),
        ],
    ));
    assert_eq!(
        std::fs::read_to_string(&head).unwrap(),
        "20 100 src/a.rs\n1 9 src/s.rs\n"
    );
    let out = files_sh(&[&head, &base]);
    assert!(
        out.contains(
            "::notice title=aw-coverage-files::part 1/1%0A20 100 src/a.rs%0A1 9 src/s.rs\n"
        ),
        "{out}"
    );
    assert!(out.contains("| `src/a.rs` | 10 | 20 | +10 |"), "{out}");
    assert!(out.contains("| `src/b c.rs` | 10 | 0 | -10 |"), "{out}");
    assert!(!out.contains("| `src/s.rs`"), "{out}");
    assert!(
        out.contains("::notice title=aw-coverage-change::2 files differ in uncovered lines (change, base, now, file)%0A+10 10 20 src/a.rs%0A-10 10 0 src/b c.rs\n"),
        "{out}"
    );
    let same = files_sh(&[&head, &head]);
    assert!(
        same.contains("aw-coverage-change::0 files differ"),
        "{same}"
    );
    // The largest rise is first: 20 comes before 5, and a fall comes last.
    let dir = workspace("files-order", &[]);
    let before = write(&dir, "base.txt", "30 40 src/fall.rs\n");
    let after = write(&dir, "now.txt", "5 9 src/a.rs\n20 99 src/z.rs\n");
    let ordered = files_sh(&[&after, &before]);
    assert!(
        ordered.contains("%0A+20 0 20 src/z.rs%0A+5 0 5 src/a.rs%0A-30 30 0 src/fall.rs\n"),
        "{ordered}"
    );
    // Without data of the base there is no change.
    let alone = files_sh(&[&head, "/no/such/file"]);
    assert!(!alone.contains("aw-coverage-change"), "{alone}");
}

#[test]
fn large_data_is_split_into_parts_and_too_large_data_is_not_recorded() {
    let dir = workspace("files-large", FILES);
    let line = |i: usize| format!("1 2 src/{}/{i}.rs\n", "x".repeat(90));
    let two = write(&dir, "two", &(0..60).map(line).collect::<String>());
    let out = files_sh(&[&two]);
    assert!(out.contains("aw-coverage-files::part 1/2%0A"), "{out}");
    assert!(out.contains("aw-coverage-files::part 2/2%0A"), "{out}");
    let many = write(&dir, "many", &(0..600).map(line).collect::<String>());
    let out = files_sh(&[&many]);
    assert!(
        out.contains("aw-coverage-files::not recorded: 600 files"),
        "{out}"
    );
    assert!(!out.contains("part 1/"), "{out}");
    let none = write(&dir, "none", "");
    assert!(files_sh(&[&none]).contains("aw-coverage-files::part 1/1\n"));
}

/// The data that base-measured.sh writes for these annotation messages of the
/// title `aw-coverage-files`; `None` when it writes no file.
fn base_files(name: &str, messages: &[&str]) -> Option<String> {
    let dir = std::env::temp_dir().join(format!("aw-it-basef-{}-{name}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let mut annotations = vec![json!({"title": "aw-coverage", "message": "measured=80"})];
    annotations.extend(
        messages
            .iter()
            .map(|m| json!({"title": "aw-coverage-files", "message": m})),
    );
    let annotations = Value::Array(annotations);
    let fake = format!(
        r#"#!/usr/bin/env bash
case "$*" in
  *"commits?sha="*) echo basesha ;;
  *"/check-runs?"*) echo 7 ;;
  *"/annotations"*) echo '{annotations}' | jq -r "${{@: -1}}" ;;
esac
"#
    );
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
    let files = dir.join("base.txt");
    let _ = std::fs::remove_file(&files);
    let out = Command::new("bash")
        .args([script, "faberline/x", "abc"])
        .arg(&files)
        .env("PATH", path)
        .output()
        .unwrap();
    assert_eq!(String::from_utf8(out.stdout).unwrap().trim(), "80");
    std::fs::read_to_string(files).ok()
}

#[test]
fn the_base_files_are_read_from_all_parts() {
    let both = ["part 2/2\n3 4 src/b.rs", "part 1/2\n1 2 src/a.rs"];
    assert_eq!(
        base_files("both", &both).as_deref(),
        Some("1 2 src/a.rs\n3 4 src/b.rs\n")
    );
    assert_eq!(base_files("empty", &["part 1/1"]).as_deref(), Some(""));
    assert_eq!(base_files("half", &both[..1]), None);
    assert_eq!(base_files("old", &[]), None);
    assert_eq!(
        base_files("big", &["not recorded: 900 files need 9 parts"]),
        None
    );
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

const STABLE_SCRIPT: &str = concat!(
    env!("CARGO_MANIFEST_DIR"),
    "/.github/actions/coverage/stable.py"
);

/// One function of a test binary: (name, start line, lines, missed lines).
type Function<'a> = (&'a str, u64, u64, u64);

/// A `llvm-cov-target` directory with a profile data file and one binary for
/// each entry of `binaries`. `llvm-cov` is a fake that prints the files
/// `<binary>.export` and `<binary>.report`, which hold what the real tool
/// prints for the functions of `src/a.rs`.
fn llvm_cov_target(dir: &Path, binaries: &[(&str, &[Function])]) -> (PathBuf, PathBuf) {
    use std::os::unix::fs::PermissionsExt;
    let executable = std::fs::Permissions::from_mode(0o755);
    let target = dir.join("llvm-cov-target");
    let deps = target.join("debug/deps");
    std::fs::create_dir_all(&deps).unwrap();
    std::fs::write(target.join("x.profdata"), "").unwrap();
    let file = format!("{}/src/a.rs", dir.display());
    for (binary, functions) in binaries {
        let path = deps.join(binary);
        std::fs::write(&path, "").unwrap();
        std::fs::set_permissions(&path, executable.clone()).unwrap();
        let export: Vec<Value> = functions
            .iter()
            .map(|(name, start, _, _)| {
                json!({
                    "name": name,
                    "filenames": [file],
                    "regions": [[start, 1, start + 1, 2, 0, 0, 0, 0]],
                })
            })
            .collect();
        let export = json!({"data": [{"functions": export}]});
        std::fs::write(deps.join(format!("{binary}.export")), export.to_string()).unwrap();
        let mut report = format!(
            "File '{file}':\nName  Regions  Miss  Cover  Lines  Miss  Cover  Branches  Miss  Cover\n---\n"
        );
        for (name, _, lines, missed) in *functions {
            report.push_str(&format!(
                "{name}  1  0  100.00%  {lines}  {missed}  0.00%  0  0  0.00%\n"
            ));
        }
        report.push_str("---\nTOTAL  1  0  100.00%  1  0  100.00%  0  0  0.00%\n");
        std::fs::write(deps.join(format!("{binary}.report")), report).unwrap();
    }
    let tool = dir.join("fake-llvm-cov");
    std::fs::write(
        &tool,
        "#!/bin/sh\nif [ \"$1\" = export ]; then cat \"$3.export\"; else cat \"$4.report\"; fi\n",
    )
    .unwrap();
    std::fs::set_permissions(&tool, executable).unwrap();
    (target, tool)
}

/// The covered lines of `src/a.rs` after stable.py.
fn stable_covered(dir: &Path, target: &Path, tool: &Path) -> (Output, Value) {
    let out_path = dir.join("stable.json");
    let out = Command::new("python3")
        .arg(STABLE_SCRIPT)
        .arg(dir.join("summary.json"))
        .arg(target)
        .arg(&out_path)
        .env("LLVM_COV", tool)
        .output()
        .unwrap();
    let summary = std::fs::read(&out_path)
        .ok()
        .and_then(|bytes| serde_json::from_slice(&bytes).ok())
        .unwrap_or(Value::Null);
    (out, summary)
}

#[test]
fn the_stable_value_does_not_depend_on_the_order_of_the_binaries() {
    // faberline/aw#826: `f` runs only in the tests of its own crate and `g`
    // only in the other binary. llvm-cov keeps the record of the first
    // binary, so cargo llvm-cov sees 6 or 4 covered lines of 10.
    let own: &[Function] = &[("f", 1, 6, 0), ("g", 20, 4, 4)];
    let other: &[Function] = &[("f", 1, 6, 6), ("g", 20, 4, 0)];
    for (name, cargo, first, second) in [
        ("stable-order-1", 6, own, other),
        ("stable-order-2", 4, other, own),
    ] {
        let dir = workspace(name, &[("src/a.rs", 10, cargo), ("src/b.rs", 5, 5)]);
        let (target, tool) = llvm_cov_target(&dir, &[("it-1aaa", first), ("it-2bbb", second)]);
        let (out, summary) = stable_covered(&dir, &target, &tool);
        assert!(
            out.status.success(),
            "{}",
            String::from_utf8_lossy(&out.stderr)
        );
        let data = &summary["data"][0];
        assert_eq!(data["files"][0]["summary"]["lines"]["covered"], 10);
        assert_eq!(data["files"][0]["summary"]["lines"]["count"], 10);
        assert_eq!(data["files"][0]["summary"]["lines"]["percent"], 100.0);
        assert_eq!(data["files"][1]["summary"]["lines"]["covered"], 5);
        assert_eq!(data["totals"]["lines"]["covered"], 15);
        assert_eq!(data["totals"]["lines"]["count"], 15);
        assert_eq!(data["aw_stable_lines"]["raised_lines"], 10 - cargo);
    }
}

#[test]
fn the_instances_of_a_generic_function_are_one_group() {
    // Two instances start at the same place: the group has the lines of the
    // best instance, not the sum.
    let dir = workspace("stable-generic", &[("src/a.rs", 8, 2)]);
    let functions: &[Function] = &[("f::<u8>", 1, 8, 6), ("f::<u16>", 1, 8, 3)];
    let (target, tool) = llvm_cov_target(&dir, &[("it-1aaa", functions)]);
    let (out, summary) = stable_covered(&dir, &target, &tool);
    assert!(out.status.success());
    assert_eq!(
        summary["data"][0]["files"][0]["summary"]["lines"]["covered"],
        5
    );
}

#[test]
fn the_stable_value_is_never_below_the_value_of_cargo_llvm_cov() {
    // The binaries that the script finds can be fewer than those of cargo
    // llvm-cov, for example without the trybuild binaries.
    let dir = workspace("stable-floor", &[("src/a.rs", 10, 9)]);
    let functions: &[Function] = &[("f", 1, 6, 2)];
    let (target, tool) = llvm_cov_target(&dir, &[("it-1aaa", functions)]);
    let (out, summary) = stable_covered(&dir, &target, &tool);
    assert!(out.status.success());
    let data = &summary["data"][0];
    assert_eq!(data["files"][0]["summary"]["lines"]["covered"], 9);
    assert_eq!(data["aw_stable_lines"]["raised_lines"], 0);
    assert_eq!(data["aw_stable_lines"]["below_files"], 1);
}

#[test]
fn stable_py_fails_without_profile_data_or_binaries() {
    let dir = workspace("stable-none", &[("src/a.rs", 10, 9)]);
    let (target, tool) = llvm_cov_target(&dir, &[]);
    let (out, summary) = stable_covered(&dir, &target, &tool);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("no binary"));
    assert_eq!(summary, Value::Null);

    std::fs::remove_file(target.join("x.profdata")).unwrap();
    let (out, _) = stable_covered(&dir, &target, &tool);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains(".profdata"));

    let (out, _) = stable_covered(&dir, &dir.join("absent"), &tool);
    assert!(!out.status.success());
    assert!(String::from_utf8_lossy(&out.stderr).contains("not a directory"));
}
