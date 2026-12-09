//! `aw desk advisories`: the audit log parser, the lock-file match and the
//! `gh` reader on fixture JSON. No network.

use std::collections::HashMap;
use std::process::Command;

use aw::application::desk::{advisories, advisory_repos};
use aw::domain::desk::advisories::{
    AuditRead, FailedJob, Holdings, LockFile, OpenIssue, fixed, lock_versions, parse_log, report,
};
use aw::domain::desk::ports::{AdvisorySource, ReadError};
use aw::infrastructure::desk::{Api, GhDesk};
use base64::Engine;

/// A part of the log of faberline/lumen, run 47785475767, job
/// `test: dependency audit` (2026-12-07), with its timestamps and colours.
const LOG: &str = include_str!("desk_advisories_audit.log");
const ID: &str = "RUSTSEC-2026-0649";

fn lock(packages: &[(&str, &str)]) -> String {
    let mut out = String::from("version = 4\n");
    for (name, version) in packages {
        out.push_str(&format!(
            "\n[[package]]\nname = \"{name}\"\nversion = \"{version}\"\n"
        ));
    }
    out
}

fn range(text: &[&str]) -> Vec<String> {
    text.iter().map(|t| t.to_string()).collect()
}

#[test]
fn the_real_log_gives_the_id_the_crate_and_the_fixed_range() {
    let found = parse_log(LOG);
    assert_eq!(found.len(), 1, "{found:?}");
    let a = &found[0];
    assert_eq!(a.id, ID);
    assert_eq!(a.krate, "serde_json");
    assert_eq!(a.found, "1.0.149");
    assert_eq!(
        a.title,
        "Deserializing RawValue from Map skips JSON validation"
    );
    assert_eq!(a.patched, range(&[">=1.0.157"]));
}

#[test]
fn a_plain_log_gives_each_advisory_once() {
    let log = "\
error[vulnerability]: first
   ┌─ /w/Cargo.lock:1:1
   │
 1 │ alpha 0.9.1 registry+https://github.com/rust-lang/crates.io-index
   │ ━━━━ security vulnerability detected
   │
   ├ ID: RUSTSEC-2026-0001
   ├ Solution: Upgrade to ^0.9.3 OR >=0.10.2 (try `cargo update -p alpha`)
   ├ alpha v0.9.1
     └── app v0.1.0

error[unmaintained]: second
 2 │ beta 2.0.0 registry+https://github.com/rust-lang/crates.io-index
   ├ ID: RUSTSEC-2026-0002
   ├ Solution: No safe upgrade is available!

error[vulnerability]: first
 3 │ alpha 0.9.1 registry+https://github.com/rust-lang/crates.io-index
   ├ ID: RUSTSEC-2026-0001
   ├ Solution: Upgrade to ^0.9.3 OR >=0.10.2

error[yanked]: detected yanked crate
 4 │ gamma 1.0.0 registry+https://github.com/rust-lang/crates.io-index
   │ ━━━━ yanked version

error[vulnerability]: no crate line
   ├ ID: RUSTSEC-2026-0003
";
    let found = parse_log(log);
    let ids: Vec<&str> = found.iter().map(|a| a.id.as_str()).collect();
    assert_eq!(ids, ["RUSTSEC-2026-0001", "RUSTSEC-2026-0002"]);
    assert_eq!(found[0].patched, range(&["^0.9.3", ">=0.10.2"]));
    assert_eq!(found[1].krate, "beta");
    assert!(found[1].patched.is_empty());
    assert!(parse_log("   ├ ID: RUSTSEC-2026-0009\nall good\n").is_empty());
}

/// The field lines that `cargo audit` prints, with the timestamps of GitHub.
#[test]
fn a_cargo_audit_log_gives_the_same_fields() {
    let log = "\
2026-12-07T09:01:13.1Z     Scanning Cargo.lock for vulnerabilities (412 crate dependencies)
2026-12-07T09:01:13.2Z Crate:     serde_json
2026-12-07T09:01:13.2Z Version:   1.0.149
2026-12-07T09:01:13.2Z Title:     Deserializing RawValue from Map skips JSON validation
2026-12-07T09:01:13.2Z Date:      2026-12-06
2026-12-07T09:01:13.2Z ID:        RUSTSEC-2026-0649
2026-12-07T09:01:13.2Z URL:       https://rustsec.org/advisories/RUSTSEC-2026-0649
2026-12-07T09:01:13.2Z Solution:  Upgrade to >=1.0.157
2026-12-07T09:01:13.2Z Dependency tree:
2026-12-07T09:01:13.2Z serde_json 1.0.149
2026-12-07T09:01:13.2Z
2026-12-07T09:01:13.3Z Crate:     beta
2026-12-07T09:01:13.3Z Version:   2.0.0
2026-12-07T09:01:13.3Z Warning:   unmaintained
2026-12-07T09:01:13.3Z Title:     beta is not maintained
2026-12-07T09:01:13.3Z ID:        RUSTSEC-2026-0002
2026-12-07T09:01:13.3Z Solution:  No fixed upgrade is available!
2026-12-07T09:01:13.4Z error: 1 vulnerability found!
";
    let found = parse_log(log);
    assert_eq!(found.len(), 2, "{found:?}");
    assert_eq!(found[0], parse_log(LOG)[0]);
    assert_eq!(found[1].krate, "beta");
    assert_eq!(found[1].found, "2.0.0");
    assert_eq!(found[1].title, "beta is not maintained");
    assert!(found[1].patched.is_empty());
}

#[test]
fn fixed_reads_the_comparators_of_a_requirement() {
    let ge = range(&[">=1.0.157"]);
    assert_eq!(fixed("1.0.149", &ge), Some(false));
    assert_eq!(fixed("1.0.157", &ge), Some(true));
    assert_eq!(fixed("1.1.0", &ge), Some(true));
    assert_eq!(fixed("1.0.157-rc.1", &ge), Some(false));
    assert_eq!(fixed("1.0.158+build.2", &ge), Some(true));

    let two = range(&["^0.9.3", ">=0.10.2"]);
    assert_eq!(fixed("0.9.1", &two), Some(false));
    assert_eq!(fixed("0.9.7", &two), Some(true));
    assert_eq!(fixed("0.10.0", &two), Some(false));
    assert_eq!(fixed("0.10.2", &two), Some(true));
    assert_eq!(fixed("1.0.0", &two), Some(true));

    // Caret: the first number that is not 0 stays.
    assert_eq!(fixed("1.9.0", &range(&["^1.2.3"])), Some(true));
    assert_eq!(fixed("2.0.0", &range(&["^1.2.3"])), Some(false));
    assert_eq!(fixed("1.2.2", &range(&["1.2.3"])), Some(false));
    assert_eq!(fixed("0.0.3", &range(&["^0.0.3"])), Some(true));
    assert_eq!(fixed("0.0.4", &range(&["^0.0.3"])), Some(false));
    assert_eq!(fixed("0.0.9", &range(&["^0.0"])), Some(true));
    assert_eq!(fixed("0.1.0", &range(&["^0.0"])), Some(false));
    assert_eq!(fixed("1.4.0", &range(&["^1"])), Some(true));

    // Tilde, part versions and a list with commas.
    assert_eq!(fixed("1.2.9", &range(&["~1.2.3"])), Some(true));
    assert_eq!(fixed("1.3.0", &range(&["~1.2.3"])), Some(false));
    assert_eq!(fixed("1.9.0", &range(&["~1"])), Some(true));
    assert_eq!(fixed("2.0.0", &range(&["~1"])), Some(false));
    assert_eq!(fixed("1.2.5", &range(&[">1.2"])), Some(false));
    assert_eq!(fixed("1.3.0", &range(&[">1.2"])), Some(true));
    assert_eq!(fixed("1.2.5", &range(&["<1.3"])), Some(true));
    assert_eq!(fixed("1.2.5", &range(&["<=1.2"])), Some(true));
    assert_eq!(fixed("1.2.5", &range(&["=1.2.5"])), Some(true));
    assert_eq!(fixed("1.2.5", &range(&["1.2.*"])), Some(true));
    assert_eq!(fixed("1.5.0", &range(&[">=1.2.0, <2.0.0"])), Some(true));
    assert_eq!(fixed("2.5.0", &range(&[">=1.2.0, <2.0.0"])), Some(false));

    // No fixed version: every version is affected.
    assert_eq!(fixed("9.9.9", &[]), Some(false));
    // A requirement or a version with another form: a person checks.
    assert_eq!(fixed("1.0.0", &range(&[">=one"])), None);
    assert_eq!(fixed("1.0.0", &range(&[">=1.2.3.4"])), None);
    assert_eq!(fixed("1.0", &range(&[">=1.0.0"])), None);
    assert_eq!(fixed("1.0.0", &range(&[">=one", ">=0.5.0"])), Some(true));
}

#[test]
fn lock_versions_lists_every_version_of_the_crate() {
    let text = lock(&[("serde", "1.0.229"), ("syn", "1.0.109"), ("syn", "3.0.9")]);
    assert_eq!(lock_versions(&text, "syn").unwrap(), ["1.0.109", "3.0.9"]);
    assert!(lock_versions(&text, "serde_json").unwrap().is_empty());
    assert!(lock_versions("version = 4\n", "syn").unwrap().is_empty());
    assert_eq!(
        lock_versions("not [ toml", "syn").unwrap_err(),
        "not valid TOML"
    );
}

fn clean(workflows: usize) -> Result<AuditRead, ReadError> {
    Ok(AuditRead {
        workflows,
        failed: Vec::new(),
    })
}

fn failed(run: u64, job: u64, name: &str, log: &str) -> Result<AuditRead, ReadError> {
    Ok(AuditRead {
        workflows: 1,
        failed: vec![FailedJob {
            run,
            job,
            name: name.to_string(),
            log: log.to_string(),
        }],
    })
}

fn holds(packages: &[(&str, &str)], issues: &[(u64, &str, &str)]) -> Result<Holdings, ReadError> {
    Ok(Holdings {
        locks: vec![LockFile {
            path: "Cargo.lock".to_string(),
            text: lock(packages),
        }],
        issues: issues
            .iter()
            .map(|(number, title, body)| OpenIssue {
                number: *number,
                title: title.to_string(),
                body: body.to_string(),
            })
            .collect(),
    })
}

/// The acceptance case of aw#869: one repository with a failed audit; the
/// output names the other repositories whose lock holds the affected version.
#[test]
fn the_report_names_the_repositories_that_hold_the_affected_version() {
    let down = "gh api repos/o/tape: HTTP 502".to_string();
    let audits = vec![
        (
            "o/lumen".to_string(),
            failed(47785475767, 146515195777, "test: dependency audit", LOG),
        ),
        ("o/core".to_string(), clean(2)),
        ("o/sift".to_string(), clean(0)),
        (
            "o/keep".to_string(),
            failed(8, 9, "e2e: smoke", "error: the pod did not start\n"),
        ),
        ("o/kit".to_string(), clean(1)),
        ("o/tape".to_string(), Err(down.clone())),
    ];
    let two_locks = Ok(Holdings {
        locks: vec![
            LockFile {
                path: "Cargo.lock".to_string(),
                text: lock(&[("serde_json", "1.0.157")]),
            },
            LockFile {
                path: "tools/gen/Cargo.lock".to_string(),
                text: lock(&[("serde_json", "1.0.120"), ("serde_json", "1.0.120")]),
            },
        ],
        issues: Vec::new(),
    });
    let holdings = vec![
        (
            "o/lumen".to_string(),
            holds(
                &[("serde_json", "1.0.149")],
                &[(729, "security: rustsec-2026-0649 in serde_json", "")],
            ),
        ),
        (
            "o/core".to_string(),
            holds(
                &[("serde_json", "1.0.154")],
                &[(7, "other", "names RUSTSEC-2026-0001 only")],
            ),
        ),
        ("o/sift".to_string(), two_locks),
        (
            "o/keep".to_string(),
            holds(&[("serde_json", "1.0.160")], &[]),
        ),
        ("o/kit".to_string(), holds(&[("serde", "1.0.229")], &[])),
        ("o/tape".to_string(), Err(down)),
    ];
    let r = report(&audits, &holdings);
    assert_eq!(
        r.summary,
        "Advisories: 1 (RUSTSEC-2026-0649). Affected with no open issue: 2. \
         Affected with an open issue: 1. To check by hand: 1. Audit not read: 1."
    );
    assert!(r.has_unknown());
    let states: Vec<(&str, &str)> = r.advisories[0]
        .repos
        .iter()
        .map(|l| (l.repo.as_str(), l.state.as_str()))
        .collect();
    assert_eq!(
        states,
        [
            ("o/lumen", "affected"),
            ("o/core", "affected"),
            ("o/sift", "affected"),
            ("o/keep", "not-affected"),
            ("o/kit", "not-affected"),
            ("o/tape", "unknown"),
        ]
    );
    let text = r.markdown();
    let want = "\
## RUSTSEC-2026-0649: serde_json, fixed in >=1.0.157

Deserializing RawValue from Map skips JSON validation
Seen in o/lumen: run 47785475767, job 146515195777 (serde_json 1.0.149)

- o/lumen: affected, Cargo.lock holds serde_json 1.0.149; open issue #729
- [ ] o/core: affected, Cargo.lock holds serde_json 1.0.154; no open issue names RUSTSEC-2026-0649
- [ ] o/sift: affected, tools/gen/Cargo.lock holds serde_json 1.0.120; no open issue names RUSTSEC-2026-0649
- o/keep: not affected, Cargo.lock holds serde_json 1.0.160
- o/kit: not affected, no serde_json in 1 lock file(s)
- [ ] o/tape: unknown, cannot read gh api repos/o/tape: HTTP 502

## Audits

- o/lumen: advisory (run 47785475767, job 146515195777 `test: dependency audit`: RUSTSEC-2026-0649)
- o/core: clean (no failed job in the newest run of 2 workflow(s))
- o/sift: no-run (no push or schedule run on the default branch)
- o/keep: red (1 failed job(s), no advisory id in the logs)
- o/kit: clean (no failed job in the newest run of 1 workflow(s))
- o/tape: unknown (cannot read gh api repos/o/tape: HTTP 502)
";
    assert!(text.ends_with(want), "{text}");
    let json: serde_json::Value = serde_json::from_str(&r.json()).unwrap();
    assert_eq!(json["advisories"][0]["id"], ID);
    assert_eq!(
        json["advisories"][0]["repos"][1]["holds"][0]["version"],
        "1.0.154"
    );
}

#[test]
fn a_range_or_a_lock_that_is_not_read_is_a_thing_to_check() {
    let log = "\
error[vulnerability]: odd range
 1 │ alpha 1.0.0 registry+https://github.com/rust-lang/crates.io-index
   ├ ID: RUSTSEC-2026-0001
   ├ Solution: Upgrade to >=next
error[unmaintained]: no fix
 2 │ beta 2.0.0 registry+https://github.com/rust-lang/crates.io-index
   ├ ID: RUSTSEC-2026-0002
   ├ Solution: No safe upgrade is available!
";
    // Two jobs of o/a name the same advisories: one place for each repository.
    let twice = Ok(AuditRead {
        workflows: 1,
        failed: vec![
            FailedJob {
                run: 1,
                job: 2,
                name: "test: cargo deny".to_string(),
                log: log.to_string(),
            },
            FailedJob {
                run: 1,
                job: 3,
                name: "test: cargo audit".to_string(),
                log: log.to_string(),
            },
        ],
    });
    let audits = vec![
        ("o/a".to_string(), twice),
        ("o/b".to_string(), failed(4, 5, "lint", log)),
    ];
    let bad_lock = Ok(Holdings {
        locks: vec![LockFile {
            path: "Cargo.lock".to_string(),
            text: "not [ toml".to_string(),
        }],
        issues: vec![OpenIssue {
            number: 4,
            title: "t".to_string(),
            body: "see RUSTSEC-2026-0002".to_string(),
        }],
    });
    let holdings = vec![
        (
            "o/a".to_string(),
            holds(&[("alpha", "1.0.0"), ("beta", "2.0.0")], &[]),
        ),
        ("o/b".to_string(), bad_lock),
    ];
    let r = report(&audits, &holdings);
    let seen: Vec<(&str, u64)> = r.advisories[0]
        .seen
        .iter()
        .map(|s| (s.repo.as_str(), s.job))
        .collect();
    assert_eq!(seen, [("o/a", 2), ("o/b", 5)]);
    assert!(r.has_unknown());
    let text = r.markdown();
    for line in [
        "## RUSTSEC-2026-0001: alpha, fixed in >=next\n",
        "- [ ] o/a: check by hand, the fixed range was not read, Cargo.lock holds alpha 1.0.0; no open issue names RUSTSEC-2026-0001\n",
        "- [ ] o/b: check by hand, a lock file was not read; no open issue names RUSTSEC-2026-0001; Cargo.lock: not valid TOML\n",
        "## RUSTSEC-2026-0002: beta, no fixed version\n",
        "- [ ] o/a: affected, Cargo.lock holds beta 2.0.0; no open issue names RUSTSEC-2026-0002\n",
        "- [ ] o/b: check by hand, a lock file was not read; open issue #4; Cargo.lock: not valid TOML\n",
        "- o/a: advisory (run 1, job 2 `test: cargo deny`: RUSTSEC-2026-0001, RUSTSEC-2026-0002; run 1, job 3 `test: cargo audit`: RUSTSEC-2026-0001, RUSTSEC-2026-0002)\n",
    ] {
        assert!(text.contains(line), "missing {line:?} in\n{text}");
    }
    assert!(r.summary.contains("To check by hand: 3."), "{}", r.summary);
}

#[test]
fn no_failed_audit_gives_no_advisory() {
    let audits = vec![
        ("o/a".to_string(), clean(3)),
        (
            "o/b".to_string(),
            failed(
                2,
                3,
                "lint",
                "error: could not fetch the advisory database\n",
            ),
        ),
    ];
    let r = report(&audits, &[]);
    assert_eq!(r.summary, "No failed dependency audit names an advisory.");
    assert!(!r.has_unknown());
    assert!(
        r.markdown()
            .contains("- o/b: red (1 failed job(s), no advisory id in the logs)\n")
    );
}

/// A fake of `gh api`: an exact path to a text.
struct Paths(HashMap<String, String>);

impl Api for Paths {
    fn get(&self, path: &str) -> Result<String, String> {
        self.0
            .get(path)
            .cloned()
            .ok_or_else(|| format!("gh api {path}: HTTP 404"))
    }
}

fn blob(text: &str) -> String {
    let packed = base64::engine::general_purpose::STANDARD.encode(text);
    // GitHub breaks the text into lines.
    let (a, b) = packed.split_at(packed.len() / 2);
    serde_json::json!({ "content": format!("{a}\n{b}\n"), "encoding": "base64" }).to_string()
}

fn gh_fixture() -> HashMap<String, String> {
    let mut m = HashMap::new();
    let mut put = |k: &str, v: &str| {
        m.insert(k.to_string(), v.to_string());
    };
    // o/red: the newest `ci` run is in progress and its audit job failed
    // already. The older `ci` run and the run started by hand do not count.
    put("repos/o/red", r#"{"default_branch":"trunk"}"#);
    put(
        "repos/o/red/actions/runs?branch=trunk&per_page=30",
        r#"{"workflow_runs":[
          {"id":90,"event":"workflow_dispatch","path":".github/workflows/ci.yml","status":"completed","conclusion":"failure"},
          {"id":80,"event":"push","path":".github/workflows/docs.yml","status":"completed","conclusion":"success"},
          {"id":70,"event":"push","path":".github/workflows/ci.yml","status":"in_progress","conclusion":null},
          {"id":60,"event":"push","path":".github/workflows/ci.yml","status":"completed","conclusion":"failure"},
          {"id":55,"event":"schedule","name":"nightly","status":"completed","conclusion":"failure"},
          {"id":54,"event":"schedule","name":"nightly","status":"completed","conclusion":"failure"}]}"#,
    );
    put(
        "repos/o/red/actions/runs/70/jobs?per_page=100",
        r#"{"jobs":[{"id":3,"name":"lint: fmt, clippy","status":"completed","conclusion":"success"},
                    {"id":4,"name":"test: cargo deny","status":"completed","conclusion":"failure"},
                    {"id":5,"name":"e2e: GKE","status":"in_progress","conclusion":null},
                    {"id":6,"name":"gate","status":"completed","conclusion":"failure"}]}"#,
    );
    put(
        "repos/o/red/actions/runs/55/jobs?per_page=100",
        r#"{"jobs":[{"id":7,"name":"soak","status":"completed","conclusion":"failure"}]}"#,
    );
    put("repos/o/red/actions/jobs/4/logs", LOG);
    put("repos/o/red/actions/jobs/7/logs", "error: timed out\n");
    put(
        "repos/o/red/git/trees/trunk?recursive=1",
        r#"{"tree":[
          {"path":"Cargo.lock","type":"blob","sha":"aaa"},
          {"path":"docs/Cargo.lock","type":"tree","sha":"ddd"},
          {"path":"notCargo.lock","type":"blob","sha":"eee"},
          {"path":"tools/gen/Cargo.lock","type":"blob","sha":"bbb"}]}"#,
    );
    put(
        "repos/o/red/git/blobs/aaa",
        &blob(&lock(&[("serde_json", "1.0.149")])),
    );
    put(
        "repos/o/red/git/blobs/bbb",
        &blob(&lock(&[("serde_json", "1.0.157")])),
    );
    put(
        "repos/o/red/issues?state=open&per_page=100&page=1",
        r#"[{"number":1,"title":"pr RUSTSEC-2026-0649","body":null,"pull_request":{}},
            {"number":2,"title":"fix","body":"RUSTSEC-2026-0649 in serde_json"}]"#,
    );
    // o/green: the newest run passed; its jobs are not read.
    put("repos/o/green", r#"{"default_branch":"main"}"#);
    put(
        "repos/o/green/actions/runs?branch=main&per_page=30",
        r#"{"workflow_runs":[{"id":50,"event":"schedule","path":".github/workflows/ci.yml","conclusion":"success"}]}"#,
    );
    put(
        "repos/o/green/git/trees/main?recursive=1",
        r#"{"tree":[{"path":"Cargo.lock","type":"blob","sha":"ccc"}]}"#,
    );
    put(
        "repos/o/green/git/blobs/ccc",
        &blob(&lock(&[("serde_json", "1.0.154")])),
    );
    put("repos/o/green/issues?state=open&per_page=100&page=1", "[]");
    // o/none: no run, no lock file.
    put("repos/o/none", r#"{"default_branch":"main"}"#);
    put(
        "repos/o/none/actions/runs?branch=main&per_page=30",
        r#"{"workflow_runs":[]}"#,
    );
    put("repos/o/none/git/trees/main?recursive=1", r#"{"tree":[]}"#);
    put("repos/o/none/issues?state=open&per_page=100&page=1", "[]");
    m
}

#[test]
fn the_gh_reader_reads_the_failed_jobs_the_locks_and_the_issues() {
    let desk = GhDesk::with_api(Paths(gh_fixture()));
    let red = desk.audit("o/red").unwrap();
    assert_eq!(red.workflows, 3);
    let jobs: Vec<(u64, u64, &str)> = red
        .failed
        .iter()
        .map(|f| (f.run, f.job, f.name.as_str()))
        .collect();
    assert_eq!(jobs, [(70, 4, "test: cargo deny"), (55, 7, "soak")]);
    assert_eq!(red.failed[0].log, LOG);
    assert_eq!(desk.audit("o/green").unwrap(), clean(1).unwrap());
    assert_eq!(desk.audit("o/none").unwrap(), clean(0).unwrap());

    let red = desk.holdings("o/red").unwrap();
    let paths: Vec<&str> = red.locks.iter().map(|l| l.path.as_str()).collect();
    assert_eq!(paths, ["Cargo.lock", "tools/gen/Cargo.lock"]);
    assert_eq!(red.locks[0].text, lock(&[("serde_json", "1.0.149")]));
    assert_eq!(red.issues.len(), 1);
    assert_eq!(red.issues[0].number, 2);
    assert_eq!(red.issues[0].body, "RUSTSEC-2026-0649 in serde_json");
}

#[test]
fn the_gh_reader_reads_the_logs_of_eight_failed_jobs_at_most() {
    let mut m = gh_fixture();
    let jobs: Vec<String> = (1..=10)
        .map(|n| format!(r#"{{"id":{n},"name":"job {n}","conclusion":"failure"}}"#))
        .collect();
    m.insert(
        "repos/o/red/actions/runs/70/jobs?per_page=100".to_string(),
        format!(r#"{{"jobs":[{}]}}"#, jobs.join(",")),
    );
    for n in 1..=10 {
        m.insert(format!("repos/o/red/actions/jobs/{n}/logs"), String::new());
    }
    let desk = GhDesk::with_api(Paths(m));
    assert_eq!(desk.audit("o/red").unwrap().failed.len(), 8);
}

#[test]
fn the_gh_reader_names_the_call_that_failed() {
    let mut m = gh_fixture();
    m.insert("repos/o/odd".to_string(), "{}".to_string());
    m.remove("repos/o/red/actions/jobs/4/logs");
    m.insert(
        "repos/o/green/git/blobs/ccc".to_string(),
        r#"{"content":"***"}"#.to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    assert_eq!(
        desk.audit("o/odd").unwrap_err(),
        "gh api repos/o/odd: no default_branch"
    );
    assert_eq!(
        desk.holdings("o/gone").unwrap_err(),
        "gh api repos/o/gone: HTTP 404"
    );
    assert_eq!(
        desk.audit("o/red").unwrap_err(),
        "gh api repos/o/red/actions/jobs/4/logs: HTTP 404"
    );
    assert_eq!(
        desk.holdings("o/green").unwrap_err(),
        "gh api repos/o/green/git/blobs/ccc: not base64"
    );
}

#[test]
fn the_scan_reads_the_holdings_of_every_repository() {
    let desk = GhDesk::with_api(Paths(gh_fixture()));
    let repos = advisory_repos(
        &[
            "o/red".to_string(),
            "o/green".to_string(),
            "o/none".to_string(),
            "o/red".to_string(),
        ],
        Some("o/gone"),
    );
    assert_eq!(repos, ["o/red", "o/green", "o/none", "o/gone"]);
    assert_eq!(advisory_repos(&repos[..1], None), ["o/red"]);
    let r = advisories(&desk, &repos);
    let text = r.markdown();
    for line in [
        "- o/red: affected, Cargo.lock holds serde_json 1.0.149; open issue #2\n",
        "- [ ] o/green: affected, Cargo.lock holds serde_json 1.0.154; no open issue names RUSTSEC-2026-0649\n",
        "- o/none: not affected, no serde_json in 0 lock file(s)\n",
        "- [ ] o/gone: unknown, cannot read gh api repos/o/gone: HTTP 404\n",
        "- o/red: advisory (run 70, job 4 `test: cargo deny`: RUSTSEC-2026-0649)\n",
        "- o/gone: unknown (cannot read gh api repos/o/gone: HTTP 404)\n",
    ] {
        assert!(text.contains(line), "missing {line:?} in\n{text}");
    }
    assert!(r.has_unknown());
}

/// A source that counts the reads and can panic.
struct Counting {
    holdings: std::sync::atomic::AtomicUsize,
}

impl AdvisorySource for Counting {
    fn audit(&self, repo: &str) -> Result<AuditRead, ReadError> {
        assert!(repo != "o/panic", "a read that panics");
        clean(1)
    }

    fn holdings(&self, _repo: &str) -> Result<Holdings, ReadError> {
        self.holdings
            .fetch_add(1, std::sync::atomic::Ordering::SeqCst);
        Ok(Holdings::default())
    }
}

#[test]
fn the_scan_reads_no_lock_file_when_no_audit_names_an_advisory() {
    let source = Counting { holdings: 0.into() };
    let repos = ["o/a".to_string(), "o/panic".to_string()];
    let r = advisories(&source, &repos);
    assert_eq!(source.holdings(""), Ok(Holdings::default()));
    assert_eq!(source.holdings.into_inner(), 1);
    assert_eq!(
        r.summary,
        "No failed dependency audit names an advisory. Audit not read: 1."
    );
    assert_eq!(r.audits[1].detail, "cannot read the read panicked");
}

#[test]
fn the_cli_has_the_command_and_refuses_a_bad_aw_toml() {
    let help = Command::new(env!("CARGO_BIN_EXE_aw"))
        .args(["desk", "advisories", "--help"])
        .output()
        .unwrap();
    assert!(help.status.success());
    let text = String::from_utf8_lossy(&help.stdout);
    assert!(
        text.contains("--repo <REPO>") && text.contains("--json"),
        "{text}"
    );

    let dir = std::env::temp_dir().join(format!("aw-advisories-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    std::fs::write(dir.join("aw.toml"), "[desk]\nrepos = []\n").unwrap();
    let out = Command::new(env!("CARGO_BIN_EXE_aw"))
        .args(["desk", "advisories", "--dir"])
        .arg(&dir)
        .output()
        .unwrap();
    std::fs::remove_dir_all(&dir).unwrap();
    assert_eq!(out.status.code(), Some(2));
    assert!(String::from_utf8_lossy(&out.stderr).contains("[desk] needs `org`"));
}
