//! `aw supervise --check`: the check with a fake source, the `gh` reads with a
//! fake API, and the line and exit code through the binary.

use std::collections::HashMap;
use std::process::Command;

use aw::application::supervise::{board_title, check};
use aw::domain::desk::facts::{CommentFact, IssueFact, RepoFacts, RunFact};
use aw::domain::desk::ports::ReadError;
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
    fn comments(&self, _: &str, number: u64) -> Result<Vec<CommentFact>, ReadError> {
        if self.fail == Some("comments") {
            return Err("comments failed".into());
        }
        let bodies = match self.stuck {
            Some((_, bodies)) if number == 397 => bodies,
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
            .ends_with(" unclaimable=397 unreadable_wait=none"),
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
                .ends_with(" unclaimable=none unreadable_wait=none"),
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
                .ends_with(" unclaimable=none unreadable_wait=1"),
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
        assert!(c.to_string().ends_with("unreadable_wait=none"), "{c}");
    }
}
