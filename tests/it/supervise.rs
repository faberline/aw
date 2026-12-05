//! `aw supervise --check`: the check with a fake source, the `gh` reads with a
//! fake API, and the line and exit code through the binary.

use std::collections::HashMap;
use std::process::Command;

use aw::application::supervise::{board_title, check};
use aw::domain::desk::facts::{CommentFact, IssueFact, RepoFacts, RunFact};
use aw::domain::desk::ports::ReadError;
use aw::domain::supervise::core_pin::Pins;
use aw::domain::supervise::{Marker, SuperviseSource};
use aw::infrastructure::desk::{Api, GhDesk};

#[derive(Default)]
struct Source {
    board: Option<String>,
    fail: Option<&'static str>,
    /// The result of the newest `ci.yml` run of `main`, when there is one.
    main: Option<&'static str>,
    /// The labels and the comment bodies of issue 397, when it is open.
    stuck: Option<(&'static [&'static str], &'static [&'static str])>,
    /// The body of issue 1 (`stage:spec`).
    body: &'static str,
    /// The targets (`repo#n`) that are open; other targets are closed.
    open: &'static [&'static str],
    /// The targets that cannot be read.
    denied: &'static [&'static str],
    /// The tags that `Cargo.toml` pins for `o/core`.
    pins: &'static [&'static str],
    /// The tags of `o/core`.
    tags: &'static [&'static str],
    /// The title, the body and the comment bodies of issue 615, when it is
    /// open.
    repin: Option<(&'static str, &'static str, &'static [&'static str])>,
    /// The commit date of the newest tag of `o/core`.
    released: &'static str,
    /// `(number, labels, body)` of more open issues.
    more: Vec<(u64, &'static [&'static str], &'static str)>,
    /// The issues that somebody removed `expedite` from.
    removed: &'static [u64],
    /// The tags that `aw.toml` takes out of the pins.
    ignored: &'static [&'static str],
    /// The version of the root `Cargo.toml` of `o/r`.
    version: Option<&'static str>,
    /// The tags of `o/r`.
    own_tags: &'static [&'static str],
    /// Title and body of the `decision` items of `o/aw`.
    decisions: &'static [(&'static str, &'static str)],
    /// `aw.toml` turns the untagged check off.
    untagged_off: bool,
    /// The newest commit of `o/r` has no green `ci` run.
    not_green: bool,
    /// `(number, created_at)` of the newest open issues of `o/r`.
    created: &'static [(u64, &'static str)],
}

impl SuperviseSource for Source {
    fn facts(&self, repo: &str) -> Result<RepoFacts, ReadError> {
        if self.fail == Some("facts") {
            return Err("facts failed".into());
        }
        Ok(RepoFacts {
            repo: repo.into(),
            issues: std::iter::once(IssueFact {
                number: 1,
                body: self.body.into(),
                labels: vec!["stage:spec".into()],
                ..IssueFact::default()
            })
            .chain(self.stuck.map(|(labels, _)| IssueFact {
                number: 397,
                labels: labels.iter().map(|l| l.to_string()).collect(),
                ..IssueFact::default()
            }))
            .chain(self.repin.map(|(title, body, _)| IssueFact {
                number: 615,
                title: title.into(),
                body: body.into(),
                ..IssueFact::default()
            }))
            .chain(self.more.iter().map(|(number, labels, body)| IssueFact {
                number: *number,
                labels: labels.iter().map(|l| l.to_string()).collect(),
                body: (*body).into(),
                ..IssueFact::default()
            }))
            .collect(),
            main_runs: self
                .main
                .iter()
                .map(|conclusion| RunFact {
                    workflow: "ci.yml".into(),
                    created_at: "2026-11-18T08:00:00Z".into(),
                    sha: "abcdef123456".into(),
                    conclusion: (*conclusion).into(),
                    ..RunFact::default()
                })
                .collect(),
            ..RepoFacts::default()
        })
    }
    fn running(&self, _: &str) -> Result<Vec<String>, ReadError> {
        if self.fail == Some("running") {
            return Err("running failed".into());
        }
        Ok(Vec::new())
    }
    fn board(&self, board_repo: &str, title: &str) -> Result<Option<String>, ReadError> {
        assert_eq!(board_repo, "o/aw");
        assert_eq!(title, "status(r)");
        if self.fail == Some("board") {
            return Err("board failed".into());
        }
        Ok(self.board.clone())
    }
    fn issue_is_open(&self, repo: &str, number: u64) -> Result<bool, ReadError> {
        let key = format!("{repo}#{number}");
        if self.denied.contains(&key.as_str()) {
            return Err("HTTP 403".into());
        }
        Ok(self.open.contains(&key.as_str()))
    }
    fn tags(&self, repo: &str) -> Result<Vec<String>, ReadError> {
        let tags = match repo {
            "o/core" => self.tags,
            "o/r" => self.own_tags,
            other => panic!("tags of {other}"),
        };
        if self.fail == Some("tags") {
            return Err("tags failed".into());
        }
        Ok(tags.iter().map(|t| t.to_string()).collect())
    }
    fn core_pins(&self, repo: &str, core: &str) -> Result<Pins, ReadError> {
        assert_eq!((repo, core), ("o/r", "o/core"));
        if self.fail == Some("pins") {
            return Err("pins failed".into());
        }
        let owned = |list: &[&str]| list.iter().map(|t| t.to_string()).collect();
        Ok(Pins {
            tags: owned(self.pins),
            ignored: owned(self.ignored),
        })
    }
    fn manifest_version(&self, repo: &str) -> Result<Option<String>, ReadError> {
        assert_eq!(repo, "o/r");
        if self.fail == Some("version") {
            return Err("version failed".into());
        }
        Ok(self.version.map(str::to_string))
    }
    fn untagged_release_on(&self, repo: &str) -> Result<bool, ReadError> {
        assert_eq!(repo, "o/r");
        if self.fail == Some("config") {
            return Err("config failed".into());
        }
        Ok(!self.untagged_off)
    }
    fn newest_ci_green(&self, repo: &str) -> Result<bool, ReadError> {
        assert_eq!(repo, "o/r");
        if self.fail == Some("ci") {
            return Err("ci failed".into());
        }
        Ok(!self.not_green)
    }
    fn decisions(&self, board_repo: &str) -> Result<Vec<(String, String)>, ReadError> {
        assert_eq!(board_repo, "o/aw");
        if self.fail == Some("decisions") {
            return Err("decisions failed".into());
        }
        Ok(self
            .decisions
            .iter()
            .map(|(title, body)| (title.to_string(), body.to_string()))
            .collect())
    }
    fn tag_date(&self, repo: &str, _: &str) -> Result<String, ReadError> {
        assert_eq!(repo, "o/core");
        if self.fail == Some("date") {
            return Err("date failed".into());
        }
        Ok(self.released.into())
    }
    fn was_unlabeled(&self, repo: &str, number: u64, label: &str) -> Result<bool, ReadError> {
        assert_eq!((repo, label), ("o/r", "expedite"));
        if self.fail == Some("events") {
            return Err("events failed".into());
        }
        Ok(self.removed.contains(&number))
    }
    fn newest_issues(&self, repo: &str) -> Result<Vec<(u64, String)>, ReadError> {
        assert_eq!(repo, "o/r");
        if self.fail == Some("created") {
            return Err("created failed".into());
        }
        Ok(self
            .created
            .iter()
            .map(|(number, at)| (*number, at.to_string()))
            .collect())
    }
    fn comments(&self, _: &str, number: u64) -> Result<Vec<CommentFact>, ReadError> {
        if self.fail == Some("comments") {
            return Err("comments failed".into());
        }
        let bodies = match (self.stuck, self.repin) {
            (Some((_, bodies)), _) if number == 397 => bodies,
            (_, Some((_, _, bodies))) if number == 615 => bodies,
            _ => &[],
        };
        Ok(bodies
            .iter()
            .enumerate()
            .map(|(i, body)| CommentFact {
                body: (*body).into(),
                created_at: format!("2026-11-18T0{i}:00:00Z"),
            })
            .collect())
    }
}

const NOW: i64 = 1_795_000_000;

fn run(source: &Source) -> Result<aw::application::supervise::Check, String> {
    check(source, "o/r", "o/aw", NOW)
}

#[test]
fn the_title_of_the_board_uses_the_name() {
    assert_eq!(board_title("faberline/core"), "status(core)");
    assert_eq!(board_title("core"), "status(core)");
}

#[test]
fn a_matching_fresh_marker_is_a_quick_exit() {
    let none = run(&Source {
        board: None,
        fail: None,
        ..Source::default()
    })
    .unwrap();
    assert!(!none.quick);
    assert_eq!(none.reason.word(), "no-board");
    assert_eq!(none.last_fp, None);
    assert!(
        none.to_string().starts_with("full reason=no-board fp="),
        "{none}"
    );
    assert!(
        none.to_string()
            .contains("last_fp=none full_age_min=none main=none:ok")
    );

    let marker = Marker {
        fp: none.fp.clone(),
        full: "2026-11-18T03:00:00Z".into(),
    };
    // 1_795_000_000 is 2026-11-18T11:06:40Z: the full run is 8 hours old.
    let stale = run(&Source {
        board: Some(marker.render()),
        fail: None,
        ..Source::default()
    })
    .unwrap();
    assert_eq!(stale.reason.word(), "stale");
    let marker = Marker {
        full: "2026-11-18T09:10:40Z".into(),
        ..marker
    };
    let quick = run(&Source {
        board: Some(format!("x\n{}", marker.render())),
        fail: None,
        ..Source::default()
    })
    .unwrap();
    assert!(quick.quick, "{quick}");
    assert_eq!(quick.last_fp.as_deref(), Some(quick.fp.as_str()));
    assert_eq!(quick.full_age_min, Some(116));
    let changed = Marker {
        fp: "0".into(),
        ..marker
    };
    let changed = run(&Source {
        board: Some(changed.render()),
        fail: None,
        ..Source::default()
    })
    .unwrap();
    assert_eq!(changed.reason.word(), "changed");
}

/// The check with a `main` whose newest run ended with `conclusion`, and a
/// board marker of the same fingerprint from a full run 116 minutes ago.
fn with_same_marker(conclusion: &'static str) -> aw::application::supervise::Check {
    let first = run(&Source {
        main: Some(conclusion),
        ..Source::default()
    })
    .unwrap();
    let marker = Marker {
        fp: first.fp,
        full: "2026-11-18T09:10:40Z".into(),
    };
    run(&Source {
        board: Some(marker.render()),
        main: Some(conclusion),
        ..Source::default()
    })
    .unwrap()
}

#[test]
fn a_red_main_with_the_same_fingerprint_is_a_full_run() {
    // faberline/aw#793: defer run 46509805992 stayed at attempt 1, because
    // the fingerprint of a red main does not change.
    for conclusion in ["failure", "timed_out", "startup_failure"] {
        let red = with_same_marker(conclusion);
        assert!(!red.quick, "{red}");
        assert_eq!(red.reason.word(), "red");
        assert_eq!(red.last_fp.as_deref(), Some(red.fp.as_str()));
        assert_eq!(red.full_age_min, Some(116));
        assert!(red.to_string().starts_with("full reason=red fp="), "{red}");
        assert!(red.to_string().contains(" main=abcdef1:red "), "{red}");
    }
}

#[test]
fn a_green_main_with_the_same_fingerprint_is_still_a_quick_exit() {
    for conclusion in ["success", "cancelled", "skipped"] {
        let ok = with_same_marker(conclusion);
        assert!(ok.quick, "{ok}");
        assert_eq!(ok.reason.word(), "same");
        assert!(ok.to_string().starts_with("quick reason=same fp="), "{ok}");
        assert!(ok.to_string().contains(" main=abcdef1:ok "), "{ok}");
    }
}

#[test]
fn a_read_error_is_an_error() {
    for part in ["facts", "running", "board", "comments"] {
        let err = run(&Source {
            board: None,
            fail: Some(part),
            ..Source::default()
        })
        .unwrap_err();
        assert_eq!(err, format!("{part} failed"));
    }
}

const TDD_BLOCKED: &str = "<!-- aw:signal stage=tdd agent=claude outcome=blocked -->\nwaits";

/// The check with issue 397 on the board, and a board marker of the same
/// fingerprint from a full run 116 minutes ago.
fn with_issue(
    labels: &'static [&'static str],
    bodies: &'static [&'static str],
) -> aw::application::supervise::Check {
    let stuck = Some((labels, bodies));
    let first = run(&Source {
        stuck,
        ..Source::default()
    })
    .unwrap();
    let marker = Marker {
        fp: first.fp,
        full: "2026-11-18T09:10:40Z".into(),
    };
    run(&Source {
        board: Some(marker.render()),
        stuck,
        ..Source::default()
    })
    .unwrap()
}

#[test]
fn an_unclaimable_issue_with_the_same_fingerprint_is_a_full_run() {
    // faberline/aw#801: faberline/kit#397 had `stage:tdd`, no `blocked` and
    // an unanswered `blocked` signal for 21 hours.
    let stuck = with_issue(&["stage:tdd", "agent:claude", "p1"], &[TDD_BLOCKED]);
    assert!(!stuck.quick, "{stuck}");
    assert_eq!(stuck.reason.word(), "unclaimable");
    assert_eq!(stuck.unclaimable, [397]);
    assert!(
        stuck.to_string().starts_with("full reason=unclaimable fp="),
        "{stuck}"
    );
    assert!(
        stuck
            .to_string()
            .ends_with(" unclaimable=397 unreadable_wait=none core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
        "{stuck}"
    );
}

#[test]
fn an_answered_or_a_blocked_issue_is_still_a_quick_exit() {
    let answered = with_issue(
        &["stage:tdd", "agent:claude"],
        &[TDD_BLOCKED, "desk: the blockers are closed."],
    );
    let labelled = with_issue(&["stage:tdd", "agent:claude", "blocked"], &[TDD_BLOCKED]);
    let no_signal = with_issue(&["stage:tdd", "agent:claude"], &[]);
    for ok in [answered, labelled, no_signal] {
        assert!(ok.quick, "{ok}");
        assert_eq!(ok.reason.word(), "same");
        assert!(ok.unclaimable.is_empty());
        assert!(
            ok.to_string()
                .ends_with(" unclaimable=none unreadable_wait=none core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
            "{ok}"
        );
    }
}

struct Paths(HashMap<String, String>);

impl Api for Paths {
    fn get(&self, path: &str) -> Result<String, String> {
        let key = path.split("&per_page").next().unwrap_or(path);
        let key = key.split("?per_page").next().unwrap_or(key);
        self.0
            .get(key)
            .cloned()
            .ok_or_else(|| format!("gh api {path}: HTTP 404"))
    }
}

#[test]
fn gh_reads_running_runs_and_the_board() {
    let mut m = HashMap::new();
    m.insert(
        "repos/o/r/actions/runs?status=queued".to_string(),
        r#"{"workflow_runs":[{"id":5}]}"#.to_string(),
    );
    m.insert(
        "repos/o/r/actions/runs?status=in_progress".to_string(),
        r#"{"workflow_runs":[{"id":9},{"id":7}]}"#.to_string(),
    );
    m.insert(
        "repos/o/aw/issues?state=open&labels=status".to_string(),
        r#"[{"title":"status(x)","body":"no"},{"title":"status(r)","body":"B"},{"title":"status(s)","body":null}]"#
            .to_string(),
    );
    m.insert(
        "repos/o/r/issues/397/comments?sort=created".to_string(),
        r#"[{"body":"waits","created_at":"2026-11-30T13:39:00Z"}]"#.to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    let comments = SuperviseSource::comments(&desk, "o/r", 397).unwrap();
    assert_eq!(comments.len(), 1);
    assert_eq!(comments[0].body, "waits");
    assert_eq!(desk.running("o/r").unwrap(), ["5", "9", "7"]);
    assert_eq!(
        desk.board("o/aw", "status(r)").unwrap().as_deref(),
        Some("B")
    );
    assert_eq!(
        desk.board("o/aw", "status(s)").unwrap().as_deref(),
        Some("")
    );
    assert_eq!(desk.board("o/aw", "status(z)").unwrap(), None);
    assert!(desk.running("o/none").is_err());
    assert!(SuperviseSource::comments(&desk, "o/r", 4).is_err());
    assert!(SuperviseSource::facts(&desk, "o/none").is_err());
}

fn cli(extra: &[&str], gh_ok: bool) -> (i32, String, String) {
    let dir = std::env::temp_dir().join(format!(
        "aw-supervise-cli-{}-{}-{gh_ok}",
        std::process::id(),
        extra.len()
    ));
    std::fs::create_dir_all(&dir).unwrap();
    let fake = if gh_ok {
        r#"#!/bin/bash
case "$2" in
  *"/actions/runs?"*) echo '{"workflow_runs":[]}' ;;
  "repos/o/r/issues?state=open"*) echo '[{"number":1,"title":"a","updated_at":"t","body":"","labels":[{"name":"stage:tdd"}]}]' ;;
  "repos/o/aw/issues?state=open&labels=status"*) echo '[]' ;;
  "repos/o/r/pulls?state=open"*) echo '[]' ;;
  "repos/o/r/pulls?state=closed"*) echo '[]' ;;
  "repos/o/r/commits?per_page=1"*) echo '[]' ;;
  *) echo '[]' ;;
esac
"#
    } else {
        "#!/bin/bash\necho nope >&2\nexit 1\n"
    };
    std::fs::write(dir.join("gh"), fake).unwrap();
    Command::new("chmod")
        .arg("+x")
        .arg(dir.join("gh"))
        .status()
        .unwrap();
    let path = format!("{}:{}", dir.display(), std::env::var("PATH").unwrap());
    let out = Command::new(env!("CARGO_BIN_EXE_aw"))
        .args(["supervise", "--check"])
        .args(extra)
        .env("PATH", path)
        .output()
        .unwrap();
    let _ = std::fs::remove_dir_all(&dir);
    (
        out.status.code().unwrap(),
        String::from_utf8(out.stdout).unwrap(),
        String::from_utf8(out.stderr).unwrap(),
    )
}

#[test]
fn the_binary_prints_one_line_and_exits_by_the_verdict() {
    let (code, line, _) = cli(&["--repo", "o/r", "--board-repo", "o/aw"], true);
    assert_eq!(code, 2, "{line}");
    assert!(line.starts_with("full reason=no-board fp="), "{line}");
    assert_eq!(line.lines().count(), 1);
    assert!(line.contains("spec=0 tdd=1 review=0"), "{line}");
    let (code, line, err) = cli(&["--repo", "o/r", "--board-repo", "o/aw"], false);
    assert_eq!(code, 1, "{line}");
    assert!(err.contains("gh api"), "{err}");
    assert!(line.is_empty());
}

/// The check of issue 1 with a body, and a board marker of the same
/// fingerprint from a full run 116 minutes ago.
fn with_body(
    body: &'static str,
    open: &'static [&'static str],
    denied: &'static [&'static str],
) -> aw::application::supervise::Check {
    let source = Source {
        body,
        open,
        denied,
        ..Source::default()
    };
    let first = run(&source).unwrap();
    let marker = Marker {
        fp: first.fp,
        full: "2026-11-18T09:10:40Z".into(),
    };
    run(&Source {
        board: Some(marker.render()),
        ..source
    })
    .unwrap()
}

#[test]
fn a_stale_cross_repo_wait_with_the_same_fingerprint_is_a_full_run() {
    // faberline/aw#804: faberline/tape#215 held for 7 hours.
    for (open, denied) in [(&[][..], &[][..]), (&[][..], &["o/core#705"][..])] {
        let c = with_body("Waits for: o/core#705", open, denied);
        assert!(!c.quick, "{c}");
        assert_eq!(c.reason.word(), "unreadable-wait");
        assert_eq!(c.unreadable_wait, [1]);
        assert!(
            c.to_string()
                .ends_with(" unclaimable=none unreadable_wait=1 core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
            "{c}"
        );
    }
}

#[test]
fn an_open_target_or_no_other_repo_target_is_still_a_quick_exit() {
    for c in [
        with_body("Waits for: o/core#705", &["o/core#705"], &[]),
        with_body("Waits for: #7", &[], &[]),
        with_body("Waits for: none", &[], &[]),
        with_body("no line", &[], &[]),
    ] {
        assert!(c.quick, "{c}");
        assert!(c.unreadable_wait.is_empty());
        assert!(
            c.to_string()
                .ends_with("unreadable_wait=none core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
            "{c}"
        );
    }
}

const CORE_TAGS: &[&str] = &["v0.6.1", "v0.6.1-rc.1", "v0.6.0", "v0.5.5", "v0.5.4"];

/// The check with a core pin, and a board marker of the same fingerprint
/// from a full run 116 minutes ago.
fn with_pin(source: Source) -> aw::application::supervise::Check {
    let first = run(&source).unwrap();
    let marker = Marker {
        fp: first.fp,
        full: "2026-11-18T09:10:40Z".into(),
    };
    run(&Source {
        board: Some(marker.render()),
        ..source
    })
    .unwrap()
}

fn pinned(pin: &'static [&'static str]) -> Source {
    Source {
        pins: pin,
        tags: CORE_TAGS,
        released: "2026-11-16T11:06:40Z",
        ..Source::default()
    }
}

#[test]
fn a_pin_that_is_the_newest_release_and_no_pin_are_still_a_quick_exit() {
    for c in [with_pin(pinned(&["v0.6.1"])), with_pin(pinned(&[]))] {
        assert!(c.quick, "{c}");
        assert_eq!(c.reason.word(), "same");
        assert_eq!(c.core_note, None);
        assert!(
            c.to_string()
                .ends_with(" core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
            "{c}"
        );
    }
    // A repository with no pin does not read the tags of core.
    let no_pin = with_pin(Source {
        fail: Some("tags"),
        ..Source::default()
    });
    assert!(no_pin.quick, "{no_pin}");
    assert_eq!(no_pin.core_note, None);
}

#[test]
fn an_old_core_pin_with_the_same_fingerprint_is_a_full_run() {
    // The desk patrol of 2026-12-04: keep pinned v0.5.5 for 38 hours after
    // core v0.6.1, and no supervisor opened the issue.
    // NOW is 2026-11-18T11:06:40Z: a release of 2 days ago leaves 120 hours
    // of grace to a pin one release back, and none to an older pin.
    for (pin, word, back, hours) in [
        (&["v0.6.0"][..], "v0.6.0..v0.6.1", 1, 120),
        (&["v0.5.5"][..], "v0.5.5..v0.6.1", 2, 0),
        (&["v0.6.1", "v0.5.4"][..], "v0.5.4..v0.6.1", 3, 0),
    ] {
        let c = with_pin(pinned(pin));
        assert!(!c.quick, "{c}");
        assert_eq!(c.reason.word(), "core-pin");
        assert_eq!(c.core_pin.word(), word);
        assert_eq!(c.core_pin.back(), back);
        assert!(c.to_string().starts_with("full reason=core-pin fp="), "{c}");
        assert!(
            c.to_string().ends_with(&format!(
                " core_pin={word} core_back={back} core_cr3_h={hours} expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"
            )),
            "{c}"
        );
    }
}

#[test]
fn an_open_issue_that_names_the_newest_release_stops_the_reason() {
    let comments: &[&str] = &["supervisor r: the newest core release is v0.6.1 (G49)"];
    for repin in [
        ("re-pin core to v0.6.1", "", &[][..]),
        (
            "bump the core pin",
            "pins v0.5.5; current is v0.6.1.",
            &[][..],
        ),
        ("re-pin core to v0.6.0", "", comments),
    ] {
        let c = with_pin(Source {
            repin: Some(repin),
            ..pinned(&["v0.5.5"])
        });
        assert!(c.quick, "{c}");
        assert_eq!(c.reason.word(), "same");
        // The line still gives the fact.
        assert!(
            c.to_string().ends_with(
                " core_pin=v0.5.5..v0.6.1 core_back=2 core_cr3_h=0 expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"
            ),
            "{c}"
        );
    }
    // An issue for an older release, a comment on an issue with another
    // title, or an issue without the word `core`: the reason stays.
    for repin in [
        ("re-pin core to v0.6.0", "", &[][..]),
        ("bump the core pin", "", comments),
        ("upgrade everything", "to v0.6.1", &[][..]),
    ] {
        let c = with_pin(Source {
            repin: Some(repin),
            ..pinned(&["v0.5.5"])
        });
        assert!(!c.quick, "{c}");
        assert_eq!(c.reason.word(), "core-pin");
    }
}

#[test]
fn a_core_pin_that_cannot_be_read_keeps_the_result() {
    for part in ["tags", "pins"] {
        let c = with_pin(Source {
            fail: Some(part),
            ..pinned(&["v0.5.5"])
        });
        assert!(c.quick, "{c}");
        assert_eq!(c.reason.word(), "same");
        assert_eq!(c.core_note, Some(format!("{part} failed")));
        assert!(
            c.to_string()
                .ends_with(" core_pin=unread core_back=0 core_cr3_h=unread expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
            "{c}"
        );
    }
    // The other reasons are as before.
    let red = with_pin(Source {
        fail: Some("tags"),
        main: Some("failure"),
        ..pinned(&["v0.5.5"])
    });
    assert_eq!(red.reason.word(), "red");
    assert_eq!(red.core_note.as_deref(), Some("tags failed"));
}

#[test]
fn a_release_date_that_cannot_be_read_changes_only_the_hours() {
    let c = with_pin(Source {
        fail: Some("date"),
        ..pinned(&["v0.6.0"])
    });
    assert_eq!(c.reason.word(), "core-pin");
    assert!(
        c.to_string().ends_with(
            " core_pin=v0.6.0..v0.6.1 core_back=1 core_cr3_h=unread expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"
        ),
        "{c}"
    );
    // A pin two releases back has no grace, so no date is read.
    let c = with_pin(Source {
        fail: Some("date"),
        ..pinned(&["v0.5.5"])
    });
    assert_eq!(c.core_cr3.word(), "0");
}

/// An open `expedite` issue that waits for #533.
const WAITING: (u64, &[&str], &str) = (
    538,
    &["expedite", "blocked", "stage:spec"],
    "Waits for: #533",
);

fn blocked_expedite(removed: &'static [u64]) -> Source {
    Source {
        more: vec![WAITING, (533, &["stage:spec", "p1"], "")],
        removed,
        ..Source::default()
    }
}

#[test]
fn an_expedite_blocker_with_the_same_fingerprint_is_a_full_run() {
    // faberline/aw#824: faberline/lumen#533 had no `expedite` after a full
    // run, and the quick exits did not look.
    let c = with_pin(blocked_expedite(&[]));
    assert!(!c.quick, "{c}");
    assert_eq!(c.reason.word(), "expedite-blocker");
    assert_eq!(c.expedite_blockers, [533]);
    assert!(
        c.to_string()
            .starts_with("full reason=expedite-blocker fp="),
        "{c}"
    );
    assert!(
        c.to_string().ends_with(
            " expedite_blockers=533 core_pin_ignored=0 untagged=none unlabelled_new=none"
        ),
        "{c}"
    );
}

#[test]
fn an_expedite_label_that_somebody_removed_is_not_asked_for_again() {
    let c = with_pin(blocked_expedite(&[533]));
    assert!(c.quick, "{c}");
    assert!(c.expedite_blockers.is_empty());
    assert!(
        c.to_string().ends_with(
            " expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"
        ),
        "{c}"
    );
}

#[test]
fn the_check_gives_at_most_five_expedite_blockers() {
    let mut more: Vec<(u64, &[&str], &str)> = vec![(
        10,
        &["expedite"],
        "Waits for: #27, #26, #25, #24, #23, #22, #21",
    )];
    more.extend((21..=27).map(|n| (n, &["stage:tdd"][..], "")));
    // A removed label does not use one of the five places.
    let c = with_pin(Source {
        more,
        removed: &[22],
        ..Source::default()
    });
    assert_eq!(c.expedite_blockers, [21, 23, 24, 25, 26]);
    assert!(
        c.to_string().ends_with(
            " expedite_blockers=21,23,24,25,26 core_pin_ignored=0 untagged=none unlabelled_new=none"
        ),
        "{c}"
    );
}

#[test]
fn events_that_cannot_be_read_keep_the_result() {
    let c = with_pin(Source {
        fail: Some("events"),
        ..blocked_expedite(&[])
    });
    assert!(c.quick, "{c}");
    assert_eq!(c.expedite_note.as_deref(), Some("events failed"));
    assert!(
        c.to_string().ends_with(
            " expedite_blockers=unread core_pin_ignored=0 untagged=none unlabelled_new=none"
        ),
        "{c}"
    );
    // With no candidate, no event is read.
    let c = with_pin(Source {
        fail: Some("events"),
        ..Source::default()
    });
    assert_eq!(c.expedite_note, None);
}

#[test]
fn a_candidate_pin_one_release_back_has_no_grace() {
    let c = with_pin(pinned(&["v0.6.1-rc.1"]));
    assert_eq!(c.core_pin.back(), 1);
    assert_eq!(c.core_cr3.word(), "0");
}

#[test]
fn an_untagged_release_waits_for_a_green_main_a_free_board_and_the_config() {
    // `main` is not known: the tag is shown, and the run stays quick.
    let c = with_pin(Source {
        not_green: true,
        ..prepared()
    });
    assert!(c.quick, "{c}");
    assert_eq!(c.untagged.word(), "v0.6.2");
    // `aw.toml` turns the check off.
    let c = with_pin(Source {
        untagged_off: true,
        ..prepared()
    });
    assert!(c.quick, "{c}");
    assert_eq!(c.untagged.word(), "off");
    // The board holds the tag while the named issue is open.
    for (issue, word) in [(1, "none"), (999, "v0.6.2")] {
        let first = run(&prepared()).unwrap();
        let marker = Marker {
            fp: first.fp,
            full: "2026-11-18T09:10:40Z".into(),
        };
        let board = format!(
            "{}\n<!-- aw:untagged tag=v0.6.2 issue=#{issue} -->",
            marker.render()
        );
        let c = run(&Source {
            board: Some(board),
            ..prepared()
        })
        .unwrap();
        assert_eq!(c.untagged.word(), word, "{c}");
        assert_eq!(c.quick, word == "none", "{c}");
    }
}

#[test]
fn gh_reads_the_untagged_switch_and_the_newest_ci_run() {
    let mut m = HashMap::new();
    for (repo, config) in [
        ("off", "[supervise]\nuntagged_release = false\n"),
        ("on", "[desk]\norg = \"o\"\n"),
        ("word", "[supervise]\nuntagged_release = \"no\"\n"),
        ("bad", "= x"),
    ] {
        m.insert(format!("repos/o/{repo}/contents/aw.toml"), packed(config));
    }
    for (repo, status, conclusion) in [
        ("green", "completed", "\"success\""),
        ("red", "completed", "\"failure\""),
        ("runs", "in_progress", "null"),
    ] {
        m.insert(
            format!("repos/o/{repo}/commits"),
            r#"[{"sha":"abc"}]"#.to_string(),
        );
        m.insert(
            format!("repos/o/{repo}/actions/workflows/ci.yml/runs?head_sha=abc"),
            format!(r#"{{"workflow_runs":[{{"status":"{status}","conclusion":{conclusion}}}]}}"#),
        );
    }
    m.insert(
        "repos/o/noci/commits".to_string(),
        r#"[{"sha":"abc"}]"#.to_string(),
    );
    m.insert("repos/o/empty/commits".to_string(), "[]".to_string());
    let desk = GhDesk::with_api(Paths(m));
    assert!(!desk.untagged_release_on("o/off").unwrap());
    assert!(desk.untagged_release_on("o/on").unwrap());
    assert!(desk.untagged_release_on("o/none").unwrap());
    assert!(desk.untagged_release_on("o/word").is_err());
    assert!(desk.untagged_release_on("o/bad").is_err());
    assert!(desk.newest_ci_green("o/green").unwrap());
    for repo in ["o/red", "o/runs", "o/noci"] {
        assert!(!desk.newest_ci_green(repo).unwrap(), "{repo}");
    }
    assert!(desk.newest_ci_green("o/empty").is_err());
    assert!(desk.newest_ci_green("o/none").is_err());
}

#[test]
fn gh_reads_the_date_of_a_tag_and_the_removed_labels() {
    let mut m = HashMap::new();
    m.insert(
        "repos/o/core/commits/v0.6.1".to_string(),
        r#"{"commit":{"committer":{"date":"2026-11-30T11:24:00Z"}}}"#.to_string(),
    );
    m.insert(
        "repos/o/core/commits/v0.0.0".to_string(),
        r#"{"commit":{}}"#.to_string(),
    );
    m.insert(
        "repos/o/r/issues/1/events".to_string(),
        r#"[{"event":"labeled","label":{"name":"expedite"}},{"event":"unlabeled","label":{"name":"p1"}}]"#
            .to_string(),
    );
    m.insert(
        "repos/o/r/issues/2/events".to_string(),
        r#"[{"event":"closed"},{"event":"unlabeled","label":{"name":"expedite"}}]"#.to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    assert_eq!(
        desk.tag_date("o/core", "v0.6.1").unwrap(),
        "2026-11-30T11:24:00Z"
    );
    let err = desk.tag_date("o/core", "v0.0.0").unwrap_err();
    assert!(err.ends_with("no committer date"), "{err}");
    assert!(desk.tag_date("o/core", "v9.9.9").is_err());
    assert!(!desk.was_unlabeled("o/r", 1, "expedite").unwrap());
    assert!(desk.was_unlabeled("o/r", 2, "expedite").unwrap());
    assert!(desk.was_unlabeled("o/r", 3, "expedite").is_err());
}

#[test]
fn an_ignored_old_pin_is_counted_and_is_not_a_reason() {
    // faberline/aw#825: defer keeps one old tag for an upgrade test.
    let c = with_pin(Source {
        ignored: &["v0.5.4"],
        ..pinned(&["v0.6.1"])
    });
    assert!(c.quick, "{c}");
    assert!(
        c.to_string()
            .ends_with(" core_pin=none core_back=0 core_cr3_h=none expedite_blockers=none core_pin_ignored=1 untagged=none unlabelled_new=none"),
        "{c}"
    );
    // With no other pin, the tags of core are not read.
    let c = with_pin(Source {
        ignored: &["v0.5.4"],
        fail: Some("tags"),
        ..Source::default()
    });
    assert_eq!(c.core_note, None);
    assert_eq!(c.core_ignored, 1);
}

/// A repository whose `main` has the version 0.6.2 and the newest tag
/// `v0.6.1`.
fn prepared() -> Source {
    Source {
        version: Some("0.6.2"),
        own_tags: &["v0.6.1", "v0.6.0"],
        ..Source::default()
    }
}

#[test]
fn a_merged_release_with_no_tag_and_no_question_is_a_full_run() {
    // faberline/aw#824: faberline/core#742 was merged, and nobody asked for
    // the tag v0.6.2.
    let c = with_pin(prepared());
    assert!(!c.quick, "{c}");
    assert_eq!(c.reason.word(), "untagged-release");
    assert!(
        c.to_string()
            .starts_with("full reason=untagged-release fp="),
        "{c}"
    );
    assert!(
        c.to_string()
            .ends_with(" untagged=v0.6.2 unlabelled_new=none"),
        "{c}"
    );
}

#[test]
fn a_tag_that_something_names_is_not_a_reason() {
    for source in [
        Source {
            body: "Waits for the tag v0.6.2.",
            ..prepared()
        },
        Source {
            decisions: &[("decision(r): push the tag", "v0.6.2 on abc")],
            ..prepared()
        },
        // The tag is there, or the repository has no version.
        Source {
            own_tags: &["v0.6.2"],
            ..prepared()
        },
        Source {
            version: None,
            ..prepared()
        },
    ] {
        let c = with_pin(source);
        assert!(c.quick, "{c}");
        assert_eq!(c.untagged.word(), "none");
    }
    // A decision item of another repository does not name it.
    let c = with_pin(Source {
        decisions: &[("decision(x): push v0.6.2", "")],
        ..prepared()
    });
    assert_eq!(c.reason.word(), "untagged-release");
}

#[test]
fn a_release_that_cannot_be_read_keeps_the_result() {
    for part in ["version", "tags", "config", "decisions", "ci"] {
        let c = with_pin(Source {
            fail: Some(part),
            ..prepared()
        });
        assert!(c.quick, "{c}");
        assert_eq!(c.untagged_note, Some(format!("{part} failed")));
        assert!(
            c.to_string()
                .ends_with(" untagged=unread unlabelled_new=none"),
            "{c}"
        );
    }
}

#[test]
fn gh_reads_the_old_pins_the_version_and_the_decisions() {
    let config = "[[standards.core_reuse.intentional_old_pins]]\nname = \"raft-runtime\"\nreason = \"upgrade test\"\n";
    let mut m = HashMap::new();
    m.insert(
        "repos/o/r/contents/Cargo.toml".to_string(),
        packed(MANIFEST),
    );
    m.insert("repos/o/r/contents/aw.toml".to_string(), packed(config));
    m.insert(
        "repos/o/w/contents/Cargo.toml".to_string(),
        packed("[workspace.package]\nversion = \"0.2.0\"\n"),
    );
    m.insert(
        "repos/o/p/contents/Cargo.toml".to_string(),
        packed("[package]\nversion = \"0.3.0\"\n"),
    );
    m.insert("repos/o/bad/contents/Cargo.toml".to_string(), packed("= x"));
    m.insert(
        "repos/o/cfg/contents/Cargo.toml".to_string(),
        packed(MANIFEST),
    );
    m.insert("repos/o/cfg/contents/aw.toml".to_string(), packed("= x"));
    m.insert(
        "repos/o/aw/issues?state=all&labels=decision".to_string(),
        r#"[{"title":"decision(r): x","body":"y"},{"title":"decision(s): z","body":null}]"#
            .to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    let pins = desk.core_pins("o/r", "o/core").unwrap();
    assert_eq!(pins.tags, ["v0.5.5"]);
    assert_eq!(pins.ignored, ["v0.6.0"]);
    let err = desk.core_pins("o/cfg", "o/core").unwrap_err();
    assert!(err.ends_with("contents/aw.toml: not TOML"), "{err}");
    for (repo, version) in [("o/w", "0.2.0"), ("o/p", "0.3.0")] {
        assert_eq!(
            desk.manifest_version(repo).unwrap().as_deref(),
            Some(version)
        );
    }
    assert_eq!(desk.manifest_version("o/r").unwrap().as_deref(), None);
    assert_eq!(desk.manifest_version("o/none").unwrap(), None);
    assert!(desk.manifest_version("o/bad").is_err());
    let found = desk.decisions("o/aw").unwrap();
    assert_eq!(found[0], ("decision(r): x".into(), "y".into()));
    assert_eq!(found[1].1, "");
    assert!(desk.decisions("o/none").is_err());
}

#[test]
fn gh_reads_the_manifests_of_a_repository_with_no_root_manifest() {
    let service = "[workspace.dependencies]\nservice-http = { git = \"https://github.com/o/core\", tag = \"v0.6.1\" }\nraft-runtime = { git = \"https://github.com/o/core\", tag = \"v0.4.14\" }\n";
    let tool =
        "[dependencies]\ncompass = { git = \"https://github.com/o/core.git\", tag = \"v0.6.0\" }\n";
    let config = "[[standards.core_reuse.intentional_old_pins]]\nname = \"raft-runtime\"\nreason = \"upgrade test\"\n";
    let tree = r#"{"truncated":false,"tree":[
        {"path":"svc","type":"tree"},
        {"path":"svc/Cargo.toml","type":"blob"},
        {"path":"svc/src/Cargo.toml.md","type":"blob"},
        {"path":"svc/tools/check/Cargo.toml","type":"blob"},
        {"path":"svc/Cargo.toml","type":"tree"}]}"#;
    let mut m = HashMap::new();
    m.insert(
        "repos/o/s/git/trees/HEAD?recursive=1".to_string(),
        tree.to_string(),
    );
    m.insert(
        "repos/o/s/contents/svc/Cargo.toml".to_string(),
        packed(service),
    );
    m.insert(
        "repos/o/s/contents/svc/tools/check/Cargo.toml".to_string(),
        packed(tool),
    );
    m.insert("repos/o/s/contents/aw.toml".to_string(), packed(config));
    m.insert(
        "repos/o/cut/git/trees/HEAD?recursive=1".to_string(),
        r#"{"truncated":true,"tree":[]}"#.to_string(),
    );
    m.insert(
        "repos/o/bad/git/trees/HEAD?recursive=1".to_string(),
        r#"{"tree":[{"path":"svc/Cargo.toml","type":"blob"}]}"#.to_string(),
    );
    m.insert(
        "repos/o/bad/contents/svc/Cargo.toml".to_string(),
        packed("= x"),
    );
    m.insert(
        "repos/o/json/git/trees/HEAD?recursive=1".to_string(),
        "x".to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    // Each manifest of the tree is read, and `aw.toml` stays at the root.
    let pins = desk.core_pins("o/s", "o/core").unwrap();
    assert_eq!(pins.tags, ["v0.6.0", "v0.6.1"]);
    assert_eq!(pins.ignored, ["v0.4.14"]);
    // No root manifest and no tree: the repository pins nothing.
    assert_eq!(desk.core_pins("o/none", "o/core").unwrap(), Pins::default());
    let err = desk.core_pins("o/cut", "o/core").unwrap_err();
    assert!(err.ends_with("the tree is truncated"), "{err}");
    let err = desk.core_pins("o/bad", "o/core").unwrap_err();
    assert!(err.ends_with("contents/svc/Cargo.toml: not TOML"), "{err}");
    assert!(desk.core_pins("o/json", "o/core").is_err());
}

#[test]
fn core_itself_has_no_core_pin() {
    use aw::application::supervise::core_of;
    assert_eq!(core_of("faberline/tape").as_deref(), Some("faberline/core"));
    assert_eq!(core_of("faberline/core"), None);
    assert_eq!(core_of("tape"), None);
}

const MANIFEST: &str = r#"
[package]
name = "r"
repository = "https://github.com/o/core"

[workspace.dependencies]
cli-std = { git = "https://github.com/o/core", tag = "v0.5.5", default-features = false }
peer-tls = { git = "https://github.com/o/core.git", tag = "v0.5.5" }
other = { git = "https://github.com/o/core-x", tag = "v9.9.9" }
branch = { git = "https://github.com/o/core", branch = "main" }
serde = "1"

[dependencies.raft-runtime]
git = "ssh://git@github.com/o/core/"
tag = "v0.6.0"
"#;

fn packed(text: &str) -> String {
    use base64::Engine;
    let b64 = base64::engine::general_purpose::STANDARD.encode(text);
    // GitHub breaks the content into lines.
    let (a, b) = b64.split_at(b64.len() / 2);
    serde_json::json!({ "content": format!("{a}\n{b}\n") }).to_string()
}

#[test]
fn a_manifest_gives_each_core_tag_once() {
    use aw::infrastructure::supervise::manifest_core_pins;
    let tags = |text: &str, core: &str| manifest_core_pins(text, core, &[]).unwrap().tags;
    assert_eq!(tags(MANIFEST, "o/core"), ["v0.5.5", "v0.6.0"]);
    assert!(tags(MANIFEST, "o/none").is_empty());
    assert!(tags("", "o/core").is_empty());
    assert_eq!(
        manifest_core_pins("= x", "o/core", &[]).unwrap_err(),
        "not TOML"
    );
}

#[test]
fn gh_reads_the_tags_and_the_core_pins() {
    let mut m = HashMap::new();
    m.insert(
        "repos/o/core/tags".to_string(),
        r#"[{"name":"v0.6.1"},{"name":"v0.6.0"},{"commit":{}}]"#.to_string(),
    );
    m.insert(
        "repos/o/r/contents/Cargo.toml".to_string(),
        packed(MANIFEST),
    );
    m.insert(
        "repos/o/bad/contents/Cargo.toml".to_string(),
        r#"{"content":"***"}"#.to_string(),
    );
    m.insert(
        "repos/o/bin/contents/Cargo.toml".to_string(),
        r#"{"content":"//79"}"#.to_string(),
    );
    m.insert(
        "repos/o/toml/contents/Cargo.toml".to_string(),
        packed("= x"),
    );
    m.insert(
        "repos/o/dir/contents/Cargo.toml".to_string(),
        "[]".to_string(),
    );
    let desk = GhDesk::with_api(Paths(m));
    assert_eq!(desk.tags("o/core").unwrap(), ["v0.6.1", "v0.6.0"]);
    assert!(desk.tags("o/none").is_err());
    assert_eq!(
        desk.core_pins("o/r", "o/core").unwrap().tags,
        ["v0.5.5", "v0.6.0"]
    );
    // No root manifest (HTTP 404), or a path that is not a file: no pin.
    assert_eq!(desk.core_pins("o/none", "o/core").unwrap(), Pins::default());
    assert_eq!(desk.core_pins("o/dir", "o/core").unwrap(), Pins::default());
    for (repo, why) in [
        ("o/bad", "content is not base64"),
        ("o/bin", "content is not UTF-8"),
        ("o/toml", "not TOML"),
    ] {
        let err = desk.core_pins(repo, "o/core").unwrap_err();
        assert!(err.ends_with(why), "{err}");
    }
}

/// The binary with a fake `gh`: the repository `o/r` pins `o/core` at
/// `v0.5.5`, and the board has `board`.
fn cli_core(name: &str, tags_ok: bool, board: &str) -> (i32, String, String) {
    let dir = std::env::temp_dir().join(format!("aw-supervise-core-{}-{name}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let manifest =
        packed("[dependencies]\na = { git = \"https://github.com/o/core\", tag = \"v0.5.5\" }\n");
    let tags = if tags_ok {
        r#"echo '[{"name":"v0.6.1"},{"name":"v0.6.0"},{"name":"v0.5.5"}]'"#
    } else {
        "echo 'HTTP 403' >&2; exit 1"
    };
    let fake = format!(
        r#"#!/bin/bash
case "$2" in
  *"/actions/runs?"*) echo '{{"workflow_runs":[]}}' ;;
  "repos/o/r/contents/Cargo.toml") cat "$(dirname "$0")/manifest.json" ;;
  "repos/o/core/tags?"*) {tags} ;;
  "repos/o/aw/issues?state=open&labels=status"*) cat "$(dirname "$0")/board.json" ;;
  *) echo '[]' ;;
esac
"#
    );
    std::fs::write(dir.join("gh"), fake).unwrap();
    std::fs::write(dir.join("manifest.json"), manifest).unwrap();
    let rows = serde_json::json!([{ "title": "status(r)", "body": board }]);
    std::fs::write(dir.join("board.json"), rows.to_string()).unwrap();
    Command::new("chmod")
        .arg("+x")
        .arg(dir.join("gh"))
        .status()
        .unwrap();
    let path = format!("{}:{}", dir.display(), std::env::var("PATH").unwrap());
    let out = Command::new(env!("CARGO_BIN_EXE_aw"))
        .args([
            "supervise",
            "--check",
            "--repo",
            "o/r",
            "--board-repo",
            "o/aw",
        ])
        .env("PATH", path)
        .output()
        .unwrap();
    let _ = std::fs::remove_dir_all(&dir);
    (
        out.status.code().unwrap(),
        String::from_utf8(out.stdout).unwrap(),
        String::from_utf8(out.stderr).unwrap(),
    )
}

fn field<'a>(line: &'a str, key: &str) -> &'a str {
    line.split_whitespace()
        .find_map(|w| w.strip_prefix(key))
        .unwrap_or_else(|| panic!("no {key} in {line}"))
}

#[test]
fn the_binary_gives_the_reason_core_pin_and_a_note_for_an_unread_pin() {
    let now = Command::new("date")
        .args(["-u", "+%Y-%m-%dT%H:%M:%SZ"])
        .output()
        .unwrap();
    let now = String::from_utf8(now.stdout).unwrap().trim().to_string();
    let (code, first, _) = cli_core("first", true, "no marker");
    assert_eq!(code, 2, "{first}");
    assert!(first.starts_with("full reason=no-marker fp="), "{first}");
    let marker = Marker {
        fp: field(&first, "fp=").to_string(),
        full: now,
    }
    .render();

    let (code, line, err) = cli_core("old", true, &marker);
    assert_eq!(code, 2, "{line}");
    assert!(line.starts_with("full reason=core-pin fp="), "{line}");
    assert!(
        line.trim_end()
            .ends_with(" core_pin=v0.5.5..v0.6.1 core_back=2 core_cr3_h=0 expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
        "{line}"
    );
    assert_eq!(line.lines().count(), 1);
    assert!(err.is_empty(), "{err}");

    // The tags of core cannot be read: the check keeps `quick`, and says so.
    let (code, line, err) = cli_core("unread", false, &marker);
    assert_eq!(code, 0, "{line}");
    assert!(line.starts_with("quick reason=same fp="), "{line}");
    assert!(
        line.trim_end()
            .ends_with(" core_pin=unread core_back=0 core_cr3_h=unread expedite_blockers=none core_pin_ignored=0 untagged=none unlabelled_new=none"),
        "{line}"
    );
    assert!(
        err.contains("aw: core pin not read, the check keeps its result: gh api repos/o/core/tags"),
        "{err}"
    );
}

/// A body that ends with the footer of a worker run.
const WORKER: &str = "Tracks #1.\n\n---\n_Generated by [Claude Code](https://claude.ai/code)_\n";

/// Issues 197 and 198 of a worker run with no label, and 199 of a person.
/// `NOW` is 2026-11-18T11:06:40Z.
fn unlabelled() -> Source {
    Source {
        more: vec![
            (197, &[], WORKER),
            (198, &["p2"], WORKER),
            (199, &[], "A person."),
        ],
        created: &[
            (199, "2026-11-18T08:00:00Z"),
            (198, "2026-11-17T08:00:00Z"),
            (197, "2026-11-18T04:00:00Z"),
        ],
        ..Source::default()
    }
}

#[test]
fn a_new_unlabelled_worker_issue_with_the_same_fingerprint_is_a_full_run() {
    let c = with_pin(unlabelled());
    // 198 is older than 24 hours (G85), and a person opened 199.
    assert!(!c.quick, "{c}");
    assert_eq!(c.reason.word(), "unlabelled-new");
    assert_eq!(c.unlabelled_new, [197]);
    assert!(
        c.to_string().ends_with(" untagged=none unlabelled_new=197"),
        "{c}"
    );
}

#[test]
fn a_held_number_and_no_candidate_are_still_a_quick_exit() {
    let first = run(&unlabelled()).unwrap();
    let board = format!(
        "{}\n<!-- aw:unlabelled held=197 -->\n",
        Marker {
            fp: first.fp,
            full: "2026-11-18T08:00:00Z".into(),
        }
        .render()
    );
    let c = run(&Source {
        board: Some(board),
        ..unlabelled()
    })
    .unwrap();
    assert!(c.quick, "{c}");
    assert!(c.to_string().ends_with(" unlabelled_new=none"), "{c}");
    // With no candidate, the creation times are not read.
    let c = with_pin(Source {
        fail: Some("created"),
        ..Source::default()
    });
    assert_eq!(c.unlabelled_note, None);
}

#[test]
fn creation_times_that_cannot_be_read_keep_the_result() {
    let c = with_pin(Source {
        fail: Some("created"),
        ..unlabelled()
    });
    assert!(c.quick, "{c}");
    assert_eq!(c.unlabelled_note.as_deref(), Some("created failed"));
    assert!(c.to_string().ends_with(" unlabelled_new=unread"), "{c}");
}

#[test]
fn gh_reads_the_creation_times_of_the_newest_open_issues() {
    let mut m = HashMap::new();
    let path = |repo: &str| format!("repos/{repo}/issues?state=open&sort=created&direction=desc");
    m.insert(
        path("o/r"),
        r#"[{"number":7,"created_at":"2026-11-18T04:00:00Z"},{"number":6}]"#.to_string(),
    );
    m.insert(path("o/dir"), "{}".to_string());
    let desk = GhDesk::with_api(Paths(m));
    assert_eq!(
        desk.newest_issues("o/r").unwrap(),
        [(7, "2026-11-18T04:00:00Z".to_string())]
    );
    assert!(desk.newest_issues("o/none").is_err());
    let err = desk.newest_issues("o/dir").unwrap_err();
    assert!(err.ends_with("not a list"), "{err}");
}
