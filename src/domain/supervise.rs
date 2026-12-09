//! The supervisor quick exit: a fingerprint of everything the supervisor acts
//! on, and the rule that says when the last full run is still good enough.
//!
//! The supervisor stores `<!-- aw:supervise fp=<hex> full=<UTC time> -->` in
//! the body of its status board. A run whose fingerprint is the same, within
//! [`BACKSTOP_HOURS`] of the last full run, has nothing new to decide.
//!
//! A red `main` is the exception: its fingerprint does not change while the
//! supervisor still has work that only time brings (the rerun of G15 after
//! the one-hour hold), so it is never a quick exit (faberline/aw#793).

pub mod core_pin;
pub mod expedite;
pub mod unlabelled;
pub mod untagged;

use sha2::{Digest, Sha256};

use crate::domain::desk::facts::{CommentFact, IssueFact, RepoFacts};
use crate::domain::desk::ports::ReadError;
use crate::domain::desk::time::epoch;
use crate::domain::supervise::core_pin::Pins;
use crate::domain::work::issue::{Comment, unanswered_blocked_signal};

/// A full run is due at least this often, whatever the fingerprint says. It
/// covers what a fingerprint cannot see: time-based items (stuck stages,
/// quiet routines) and a run that is stuck without change.
pub const BACKSTOP_HOURS: i64 = 6;

/// The UTC hour when the day of the fingerprint changes. The first check after
/// it is a full run, so a new RustSec advisory waits at most one day.
pub const DAILY_HOUR: i64 = 4;

/// Issues the supervisor and the desk answer: a change is an event.
pub const CONTROL_LABELS: [&str; 3] = ["decision", "pipeline", "needs-human"];

/// What the quick exit needs from the outside.
pub trait SuperviseSource {
    /// The facts of the patrol for one repository.
    fn facts(&self, repo: &str) -> Result<RepoFacts, ReadError>;
    /// The ids of the queued and running workflow runs.
    fn running(&self, repo: &str) -> Result<Vec<String>, ReadError>;
    /// The body of the open status board issue named `title` in `board_repo`.
    fn board(&self, board_repo: &str, title: &str) -> Result<Option<String>, ReadError>;
    /// Every comment of one issue, oldest first.
    fn comments(&self, repo: &str, number: u64) -> Result<Vec<CommentFact>, ReadError>;
    /// Is the issue `repo#number` open? An error means it cannot be read.
    fn issue_is_open(&self, repo: &str, number: u64) -> Result<bool, ReadError>;
    /// The names of the tags of `repo`.
    fn tags(&self, repo: &str) -> Result<Vec<String>, ReadError>;
    /// The tags that the root `Cargo.toml` of `repo` pins for a dependency
    /// from the repository `core` (`owner/name`). Empty when there is none.
    /// `intentional_old_pins` of `aw.toml` moves a tag to `ignored`.
    fn core_pins(&self, repo: &str, core: &str) -> Result<Pins, ReadError>;
    /// The version of the root `Cargo.toml` of `repo`; `None` when there is
    /// no file or no version.
    fn manifest_version(&self, repo: &str) -> Result<Option<String>, ReadError>;
    /// `[supervise] untagged_release` of `aw.toml` of `repo`; `true` when
    /// there is no file or no key.
    fn untagged_release_on(&self, repo: &str) -> Result<bool, ReadError>;
    /// Did the `ci.yml` run of the newest commit of the default branch of
    /// `repo` end with success (G73)? `false` when it runs, failed or is not
    /// there.
    fn newest_ci_green(&self, repo: &str) -> Result<bool, ReadError>;
    /// Title and body of every issue of `board_repo` with the label
    /// `decision`, open and closed.
    fn decisions(&self, board_repo: &str) -> Result<Vec<(String, String)>, ReadError>;
    /// The committer date of the commit that `tag` of `repo` names.
    fn tag_date(&self, repo: &str, tag: &str) -> Result<String, ReadError>;
    /// `(number, created_at)` of the newest open issues of `repo`, one page.
    fn newest_issues(&self, repo: &str) -> Result<Vec<(u64, String)>, ReadError>;
    /// Did somebody remove `label` from the issue at some time?
    fn was_unlabeled(&self, repo: &str, number: u64, label: &str) -> Result<bool, ReadError>;
}

/// The issue may wait for a target that its stage run cannot read
/// (faberline/aw#804): it has a stage label and no `blocked` label, and its
/// `Waits for:` line names an issue of another repository.
pub fn names_other_repo_wait(issue: &IssueFact, repo: &str) -> bool {
    may_be_unclaimable(issue)
        && issue
            .waits()
            .iter()
            .any(|p| p.repo.as_deref().is_some_and(|r| r != repo))
}

/// The issue is in the state `unreadable_wait`: `names_other_repo_wait`, and
/// no target is open. Each target is closed, or cannot be read by the
/// supervisor too. Such an issue holds in the queue with no open blocker, so
/// the run that waits for it never sees the cause (faberline/aw#804).
pub fn unreadable_wait(
    issue: &IssueFact,
    repo: &str,
    mut is_open: impl FnMut(&str, u64) -> Result<bool, ReadError>,
) -> bool {
    if !names_other_repo_wait(issue, repo) {
        return false;
    }
    for p in issue.waits() {
        let target = p.repo.as_deref().unwrap_or(repo);
        if target == repo && p.number == issue.number {
            continue;
        }
        if matches!(is_open(target, p.number), Ok(true)) {
            return false;
        }
    }
    true
}

/// The issue can have the unclaimable state of faberline/aw#801: it has a
/// `stage:spec|tdd|review` label and no `blocked` label. Only such an issue
/// needs its comments.
pub fn may_be_unclaimable(issue: &IssueFact) -> bool {
    issue.stage().is_some() && !issue.blocked() && !issue.has("status")
}

/// No run can claim the issue: `blocked` was removed, and the newest signal
/// is `blocked` of the stage of the label with no answer comment after it.
pub fn unclaimable(issue: &IssueFact, comments: &[CommentFact]) -> bool {
    let comments: Vec<Comment> = comments
        .iter()
        .map(|c| Comment {
            id: 0,
            body: c.body.clone(),
            created_at: c.created_at.clone(),
        })
        .collect();
    may_be_unclaimable(issue) && unanswered_blocked_signal(&issue.labels, &comments).is_some()
}

/// The marker the supervisor keeps in the board body.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Marker {
    pub fp: String,
    pub full: String,
}

impl Marker {
    pub fn render(&self) -> String {
        format!("<!-- aw:supervise fp={} full={} -->", self.fp, self.full)
    }

    /// The marker in a board body, or `None` when there is none.
    pub fn parse(body: &str) -> Option<Marker> {
        let start = body.find("<!-- aw:supervise")?;
        let rest = &body[start + "<!-- aw:supervise".len()..];
        let inner = &rest[..rest.find("-->")?];
        let value = |key: &str| {
            inner
                .split_whitespace()
                .find_map(|w| w.strip_prefix(key))
                .map(str::to_string)
        };
        Some(Marker {
            fp: value("fp=")?,
            full: value("full=")?,
        })
    }
}

/// The fingerprint of one repository and a short readable summary.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Snapshot {
    pub fp: String,
    pub summary: String,
    /// The newest run of a workflow of `main` failed.
    pub red: bool,
}

fn is_red(conclusion: &str) -> bool {
    matches!(conclusion, "failure" | "timed_out" | "startup_failure")
}

/// The fingerprint at the Unix time `now`.
pub fn snapshot(facts: &RepoFacts, running: &[String], now: i64) -> Snapshot {
    let issues: Vec<_> = facts.issues.iter().filter(|i| !i.has("status")).collect();
    let stage = |name: &str| issues.iter().filter(|i| i.stage() == Some(name)).count();
    let blocked = issues.iter().filter(|i| i.blocked()).count();

    // Main: the newest run sha and the result of the newest run of each
    // workflow (G28).
    let mut runs: Vec<String> = facts
        .main_runs
        .iter()
        .map(|r| format!("{}={}", r.workflow, r.conclusion))
        .collect();
    runs.sort();
    let main_sha = facts
        .main_runs
        .iter()
        .max_by(|a, b| a.created_at.cmp(&b.created_at))
        .map(|r| r.sha.clone())
        .unwrap_or_default();
    let red = facts.main_runs.iter().any(|r| is_red(&r.conclusion));

    // Issues the desk answers, and blocked issues with the blockers that are
    // closed now (G21, G53, G54).
    let mut control: Vec<String> = issues
        .iter()
        .filter(|i| CONTROL_LABELS.iter().any(|l| i.has(l)))
        .map(|i| format!("{}@{}", i.number, i.updated_at))
        .collect();
    control.sort();
    let mut waits: Vec<String> = issues
        .iter()
        .filter(|i| i.blocked())
        .map(|i| format!("{}@{}", i.number, i.updated_at))
        .collect();
    waits.sort();
    let mut closed: Vec<String> = facts
        .closed_refs
        .iter()
        .chain(&facts.split_refs)
        .cloned()
        .collect();
    closed.sort();

    let mut prs: Vec<String> = facts
        .prs
        .iter()
        .map(|p| {
            format!(
                "{}@{}:{}:{}",
                p.number, p.updated_at, p.merge_state, p.failed_checks
            )
        })
        .collect();
    prs.sort();
    let mut run_ids = running.to_vec();
    run_ids.sort();

    // The day changes at DAILY_HOUR UTC (G47).
    let day = (now - DAILY_HOUR * 3600).div_euclid(86_400);

    let canonical = [
        format!("main={main_sha};{}", runs.join(",")),
        format!(
            "stages={},{},{};blocked={blocked}",
            stage("spec"),
            stage("tdd"),
            stage("review")
        ),
        format!("control={}", control.join(",")),
        format!("blocked={};closed={}", waits.join(","), closed.join(",")),
        format!("running={}", run_ids.join(",")),
        format!("prs={}", prs.join(",")),
        format!("day={day}"),
    ]
    .join("\n");
    let digest = Sha256::digest(canonical.as_bytes());
    let fp: String = digest.iter().take(8).map(|b| format!("{b:02x}")).collect();

    let newest_control = issues
        .iter()
        .filter(|i| CONTROL_LABELS.iter().any(|l| i.has(l)))
        .map(|i| i.updated_at.as_str())
        .max()
        .unwrap_or("none");
    let short: String = main_sha.chars().take(7).collect();
    let summary = format!(
        "main={}:{} spec={} tdd={} review={} blocked={blocked} control_newest={newest_control} running={} prs={}",
        if short.is_empty() { "none" } else { &short },
        if red { "red" } else { "ok" },
        stage("spec"),
        stage("tdd"),
        stage("review"),
        run_ids.len(),
        prs.len(),
    );
    Snapshot { fp, summary, red }
}

/// Why a run is quick or full.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Reason {
    Same,
    /// The fingerprint is the same, but a workflow of `main` is red.
    Red,
    /// The fingerprint is the same, but no run can claim an issue: its
    /// `blocked` signal has no answer and it has no `blocked` label.
    Unclaimable,
    /// The fingerprint is the same, but an issue has a `Waits for:` line
    /// with no open target, and a stage run cannot read a target
    /// (faberline/aw#804).
    UnreadableWait,
    /// The fingerprint is the same, but the repository pins a `core` release
    /// that is not the newest one, and no open issue names the newest one
    /// (G49).
    CorePin,
    /// The fingerprint is the same, but an open `expedite` issue waits for an
    /// issue that has no `expedite` (G94).
    ExpediteBlocker,
    /// The fingerprint is the same, but the version of `main` is newer than
    /// the newest release tag and nothing names the new tag (G97).
    UntaggedRelease,
    /// The fingerprint is the same, but a new issue that a worker run opened
    /// has no stage label (G99).
    UnlabelledNew,
    /// The fingerprint is the same, but a `blocked` issue waits only for
    /// closed issues, or for one that a split closed (G53).
    StaleBlock,
    NoBoard,
    NoMarker,
    Changed,
    Stale,
}

impl Reason {
    pub fn word(self) -> &'static str {
        match self {
            Reason::Same => "same",
            Reason::Red => "red",
            Reason::Unclaimable => "unclaimable",
            Reason::UnreadableWait => "unreadable-wait",
            Reason::CorePin => "core-pin",
            Reason::ExpediteBlocker => "expedite-blocker",
            Reason::UntaggedRelease => "untagged-release",
            Reason::UnlabelledNew => "unlabelled-new",
            Reason::StaleBlock => "stale-block",
            Reason::NoBoard => "no-board",
            Reason::NoMarker => "no-marker",
            Reason::Changed => "changed",
            Reason::Stale => "stale",
        }
    }
}

/// The work that the fingerprint cannot show: each one that is true keeps a
/// run with the same fingerprint full.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct Waiting {
    /// A workflow of `main` is red.
    pub red: bool,
    /// No run can claim an issue (faberline/aw#801).
    pub unclaimable: bool,
    /// An issue is in the state `unreadable_wait` (faberline/aw#804).
    pub unreadable_wait: bool,
    /// A core pin has no issue for the newest release (G49).
    pub core_pin: bool,
    /// The blocker of an `expedite` issue has no `expedite` (G94).
    pub expedite_blocker: bool,
    /// A release waits for its tag and nothing names it (G97).
    pub untagged: bool,
    /// A new issue of a worker run has no stage label (G99).
    pub unlabelled_new: bool,
    /// A `blocked` issue waits only for closed issues or for a split (G53).
    pub stale_block: bool,
}

impl Waiting {
    /// The reason of the first thing that is true, in the order of the fields.
    fn reason(self) -> Option<Reason> {
        [
            (self.red, Reason::Red),
            (self.unclaimable, Reason::Unclaimable),
            (self.unreadable_wait, Reason::UnreadableWait),
            (self.core_pin, Reason::CorePin),
            (self.expedite_blocker, Reason::ExpediteBlocker),
            (self.untagged, Reason::UntaggedRelease),
            (self.unlabelled_new, Reason::UnlabelledNew),
            (self.stale_block, Reason::StaleBlock),
        ]
        .into_iter()
        .find_map(|(on, reason)| on.then_some(reason))
    }
}

/// The stale blocks of `facts`, one `g53:` line each: `waits-for-done` and
/// `waits-for-split` of the desk patrol (G53).
pub fn stale_blocks(facts: &RepoFacts) -> Vec<String> {
    let mut items = Vec::new();
    crate::domain::desk::checks::waits_for_done(facts, &mut items);
    items
        .iter()
        .map(|i| {
            let number = i.what.split_whitespace().next().unwrap_or_default();
            let why = i.why.strip_suffix(", still blocked").unwrap_or(&i.why);
            format!("g53: {number} {why}")
        })
        .collect()
}

/// Quick exit (`true`) or a full run, with the age of the last full run in
/// minutes. A marker with a time that cannot be read is stale. A red `main`
/// (`red`) is never a quick exit: `Reason::Red` takes the place of
/// `Reason::Same`. An issue that no run can claim (`unclaimable`) is never a
/// quick exit too: `Reason::Unclaimable` takes the place of `Reason::Same`
/// when `main` is not red.
pub fn decide(
    fp: &str,
    board: Option<&str>,
    now: i64,
    red: bool,
    unclaimable: bool,
) -> (bool, Reason, Option<i64>) {
    let waiting = Waiting {
        red,
        unclaimable,
        ..Waiting::default()
    };
    decide_all(fp, board, now, waiting)
}

/// `decide` with every kind of waiting work. With the same fingerprint and a
/// fresh full run, the first true field of `Waiting` gives the reason.
pub fn decide_all(
    fp: &str,
    board: Option<&str>,
    now: i64,
    waiting: Waiting,
) -> (bool, Reason, Option<i64>) {
    let Some(body) = board else {
        return (false, Reason::NoBoard, None);
    };
    let Some(marker) = Marker::parse(body) else {
        return (false, Reason::NoMarker, None);
    };
    let age = epoch(&marker.full).map(|t| (now - t).div_euclid(60));
    if marker.fp != fp {
        return (false, Reason::Changed, age);
    }
    match age {
        Some(minutes) if (0..BACKSTOP_HOURS * 60).contains(&minutes) => match waiting.reason() {
            Some(reason) => (false, reason, age),
            None => (true, Reason::Same, age),
        },
        _ => (false, Reason::Stale, age),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::desk::facts::{IssueFact, PrFact, RunFact};

    fn issue(n: u64, labels: &[&str], at: &str) -> IssueFact {
        IssueFact {
            number: n,
            labels: labels.iter().map(|l| l.to_string()).collect(),
            updated_at: at.into(),
            ..IssueFact::default()
        }
    }

    fn base() -> RepoFacts {
        RepoFacts {
            repo: "o/r".into(),
            issues: vec![issue(1, &["stage:spec"], "2026-11-22T01:00:00Z")],
            main_runs: vec![RunFact {
                workflow: "ci.yml".into(),
                created_at: "2026-11-22T00:00:00Z".into(),
                sha: "abcdef123456".into(),
                conclusion: "success".into(),
                ..RunFact::default()
            }],
            ..RepoFacts::default()
        }
    }

    const NOON: i64 = 1_795_000_000;

    fn fp(f: &RepoFacts) -> String {
        snapshot(f, &[], NOON).fp
    }

    #[test]
    fn the_same_facts_give_the_same_fingerprint() {
        assert_eq!(fp(&base()), fp(&base()));
        assert_eq!(fp(&base()).len(), 16);
    }

    #[test]
    fn each_thing_the_supervisor_acts_on_changes_it() {
        let start = fp(&base());
        let mut red = base();
        red.main_runs[0].conclusion = "failure".into();
        assert_ne!(fp(&red), start, "red main");
        let mut moved = base();
        moved.main_runs[0].sha = "999".into();
        assert_ne!(fp(&moved), start, "new main commit");
        let mut stage = base();
        stage.issues[0].labels = vec!["stage:tdd".into()];
        assert_ne!(fp(&stage), start, "stage count");
        let mut decision = base();
        decision.issues.push(issue(2, &["decision"], "t1"));
        let with = fp(&decision);
        assert_ne!(with, start, "new decision");
        decision.issues[1].updated_at = "t2".into();
        assert_ne!(fp(&decision), with, "decision answered");
        let mut blocked = base();
        blocked.issues.push(issue(3, &["blocked"], "t"));
        let wait = fp(&blocked);
        blocked.closed_refs.push("#9".into());
        assert_ne!(fp(&blocked), wait, "blocker closed");
        blocked.split_refs.push("#8".into());
        assert_ne!(fp(&blocked), wait, "blocker split");
        let mut pr = base();
        pr.prs.push(PrFact {
            number: 5,
            updated_at: "t".into(),
            merge_state: "clean".into(),
            ..PrFact::default()
        });
        let open = fp(&pr);
        assert_ne!(open, start, "open pr");
        pr.prs[0].failed_checks = true;
        assert_ne!(fp(&pr), open, "pr check red");
        assert_ne!(
            snapshot(&base(), &["7".into()], NOON).fp,
            start,
            "running run"
        );
    }

    #[test]
    fn the_status_board_and_its_order_do_not_matter() {
        let start = fp(&base());
        let mut board = base();
        board.issues.push(issue(50, &["status"], "t"));
        assert_eq!(fp(&board), start);
        let mut a = base();
        a.issues.push(issue(2, &["decision"], "t"));
        a.issues.push(issue(3, &["pipeline"], "t"));
        let mut b = a.clone();
        b.issues.swap(1, 2);
        assert_eq!(fp(&a), fp(&b));
        assert_eq!(
            snapshot(&a, &["1".into(), "2".into()], NOON).fp,
            snapshot(&a, &["2".into(), "1".into()], NOON).fp
        );
    }

    #[test]
    fn the_day_changes_at_the_daily_hour() {
        let day = 1_794_960_000; // a UTC midnight
        let before = snapshot(&base(), &[], day + 4 * 3600 - 1).fp;
        let after = snapshot(&base(), &[], day + 4 * 3600).fp;
        assert_ne!(before, after);
        assert_eq!(after, snapshot(&base(), &[], day + 23 * 3600).fp);
    }

    #[test]
    fn the_summary_says_main_and_counts() {
        let mut f = base();
        f.main_runs[0].conclusion = "timed_out".into();
        f.issues
            .push(issue(2, &["decision"], "2026-11-22T02:00:00Z"));
        let s = snapshot(&f, &["1".into()], NOON).summary;
        assert_eq!(
            s,
            "main=abcdef1:red spec=1 tdd=0 review=0 blocked=0 control_newest=2026-11-22T02:00:00Z running=1 prs=0"
        );
        let empty = snapshot(&RepoFacts::default(), &[], NOON).summary;
        assert!(empty.starts_with("main=none:ok "), "{empty}");
        assert!(empty.contains("control_newest=none"));
    }

    #[test]
    fn the_marker_round_trips_and_is_found_in_a_body() {
        let m = Marker {
            fp: "0123456789abcdef".into(),
            full: "2026-11-22T01:00:00Z".into(),
        };
        let body = format!("更新：x\n{}\n## CI", m.render());
        assert_eq!(Marker::parse(&body), Some(m));
        assert_eq!(Marker::parse("no marker"), None);
        assert_eq!(Marker::parse("<!-- aw:supervise fp=a -->"), None);
        assert_eq!(Marker::parse("<!-- aw:supervise fp=a full=b"), None);
    }

    #[test]
    fn a_red_main_is_never_a_quick_exit() {
        // faberline/aw#793: the fingerprint of a red main stays the same, so
        // the rerun of G15 waited for the backstop.
        let full = "2026-11-22T00:00:00Z";
        let t0 = epoch(full).unwrap();
        let mut red = base();
        red.main_runs[0].conclusion = "failure".into();
        let snap = snapshot(&red, &[], t0);
        assert!(snap.red);
        assert!(!snapshot(&base(), &[], t0).red);
        let b = Marker {
            fp: snap.fp.clone(),
            full: full.into(),
        }
        .render();
        assert_eq!(
            decide(&snap.fp, Some(&b), t0 + 3600, snap.red, false),
            (false, Reason::Red, Some(60))
        );
        // The other reasons keep their word when main is red.
        assert_eq!(
            decide("other", Some(&b), t0 + 3600, true, false),
            (false, Reason::Changed, Some(60))
        );
        assert_eq!(
            decide(&snap.fp, Some(&b), t0 + 6 * 3600, true, false),
            (false, Reason::Stale, Some(360))
        );
        assert_eq!(
            decide(&snap.fp, None, t0, true, false),
            (false, Reason::NoBoard, None)
        );
        assert_eq!(Reason::Red.word(), "red");
        // A green main with the same fingerprint still skips.
        assert_eq!(
            decide(&snap.fp, Some(&b), t0 + 3600, false, false),
            (true, Reason::Same, Some(60))
        );
    }

    #[test]
    fn a_run_is_quick_only_for_the_same_fingerprint_and_a_fresh_full_run() {
        let full = "2026-11-22T00:00:00Z";
        let t0 = epoch(full).unwrap();
        let board = |fp: &str, at: &str| {
            Marker {
                fp: fp.into(),
                full: at.into(),
            }
            .render()
        };
        let b = board("aa", full);
        assert_eq!(
            decide("aa", Some(&b), t0 + 3600, false, false),
            (true, Reason::Same, Some(60))
        );
        assert_eq!(
            decide("bb", Some(&b), t0 + 3600, false, false),
            (false, Reason::Changed, Some(60))
        );
        assert_eq!(
            decide("aa", Some(&b), t0 + 6 * 3600, false, false),
            (false, Reason::Stale, Some(360))
        );
        assert_eq!(
            decide("aa", Some(&board("aa", "junk")), t0, false, false),
            (false, Reason::Stale, None)
        );
        assert_eq!(
            decide("aa", Some(&b), t0 - 600, false, false),
            (false, Reason::Stale, Some(-10))
        );
        assert_eq!(
            decide("aa", None, t0, false, false),
            (false, Reason::NoBoard, None)
        );
        assert_eq!(
            decide("aa", Some("x"), t0, false, false),
            (false, Reason::NoMarker, None)
        );
        for r in [
            Reason::Red,
            Reason::Same,
            Reason::NoBoard,
            Reason::NoMarker,
            Reason::Changed,
            Reason::Stale,
        ] {
            assert!(!r.word().is_empty());
        }
    }

    #[test]
    fn an_unclaimable_issue_is_never_a_quick_exit() {
        // faberline/aw#801: the fingerprint is the same while nobody acts.
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        assert_eq!(
            decide("aa", Some(&b), t0 + 3600, false, true),
            (false, Reason::Unclaimable, Some(60))
        );
        assert_eq!(Reason::Unclaimable.word(), "unclaimable");
        // A red main keeps its own reason, and the other reasons do not change.
        assert_eq!(
            decide("aa", Some(&b), t0 + 3600, true, true),
            (false, Reason::Red, Some(60))
        );
        assert_eq!(
            decide("bb", Some(&b), t0 + 3600, false, true),
            (false, Reason::Changed, Some(60))
        );
    }

    fn waiting(red: bool, unclaimable: bool, unreadable_wait: bool, core_pin: bool) -> Waiting {
        Waiting {
            red,
            unclaimable,
            unreadable_wait,
            core_pin,
            ..Waiting::default()
        }
    }

    fn blocked_waiting(n: u64, waits: &str) -> IssueFact {
        IssueFact {
            body: format!("Waits for: {waits}"),
            ..issue(n, &["blocked", "stage:tdd"], "t")
        }
    }

    #[test]
    fn stale_blocks_lists_done_and_split_waits() {
        let mut f = base();
        f.issues.push(blocked_waiting(343, "#342"));
        f.issues.push(blocked_waiting(684, "#683"));
        f.issues.push(blocked_waiting(700, "#701"));
        f.closed_refs.push("#342".into());
        f.split_refs.push("#683".into());
        assert_eq!(
            stale_blocks(&f),
            vec![
                "g53: #343 waits for #342, all closed".to_string(),
                "g53: #684 waits for #683, closed as not planned (split); name the children"
                    .to_string(),
            ]
        );
    }

    #[test]
    fn stale_blocks_is_empty_when_a_blocker_is_open() {
        let mut f = base();
        f.issues.push(blocked_waiting(5, "#6"));
        assert!(stale_blocks(&f).is_empty());
    }

    #[test]
    fn a_stale_block_is_never_a_quick_exit() {
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        let only = Waiting {
            stale_block: true,
            ..Waiting::default()
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, only),
            (false, Reason::StaleBlock, Some(60))
        );
        assert_eq!(Reason::StaleBlock.word(), "stale-block");
        let both = Waiting {
            unlabelled_new: true,
            ..only
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, both).1,
            Reason::UnlabelledNew
        );
    }

    #[test]
    fn an_untagged_release_is_never_a_quick_exit() {
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        let only = Waiting {
            untagged: true,
            ..Waiting::default()
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, only),
            (false, Reason::UntaggedRelease, Some(60))
        );
        assert_eq!(Reason::UntaggedRelease.word(), "untagged-release");
        // Each other reason keeps its place before it.
        let both = Waiting {
            expedite_blocker: true,
            ..only
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, both).1,
            Reason::ExpediteBlocker
        );
    }

    #[test]
    fn an_unreadable_wait_is_never_a_quick_exit() {
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        let with = |w| decide_all("aa", Some(&b), t0 + 3600, w);
        assert_eq!(
            with(waiting(false, false, true, false)),
            (false, Reason::UnreadableWait, Some(60))
        );
        assert_eq!(
            with(waiting(false, true, true, false)).1,
            Reason::Unclaimable
        );
        assert_eq!(with(waiting(true, false, true, false)).1, Reason::Red);
        assert_eq!(Reason::UnreadableWait.word(), "unreadable-wait");
    }

    #[test]
    fn an_old_core_pin_is_never_a_quick_exit() {
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        let with = |fp, red, stuck, wait| {
            decide_all(fp, Some(&b), t0 + 3600, waiting(red, stuck, wait, true)).1
        };
        let pin = waiting(false, false, false, true);
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, pin),
            (false, Reason::CorePin, Some(60))
        );
        assert_eq!(Reason::CorePin.word(), "core-pin");
        // Each older reason keeps its place.
        assert_eq!(with("aa", true, false, false), Reason::Red);
        assert_eq!(with("aa", false, true, false), Reason::Unclaimable);
        assert_eq!(with("aa", false, false, true), Reason::UnreadableWait);
        assert_eq!(with("bb", false, false, false), Reason::Changed);
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 7 * 3600, pin).1,
            Reason::Stale
        );
        assert_eq!(decide_all("aa", None, t0, pin).1, Reason::NoBoard);
    }

    #[test]
    fn an_expedite_blocker_is_never_a_quick_exit() {
        let t0 = epoch("2026-11-22T12:00:00Z").unwrap();
        let b = Marker {
            fp: "aa".into(),
            full: "2026-11-22T12:00:00Z".into(),
        }
        .render();
        let only = Waiting {
            expedite_blocker: true,
            ..Waiting::default()
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, only),
            (false, Reason::ExpediteBlocker, Some(60))
        );
        assert_eq!(Reason::ExpediteBlocker.word(), "expedite-blocker");
        // The core pin keeps its place before it.
        let both = Waiting {
            core_pin: true,
            ..only
        };
        assert_eq!(
            decide_all("aa", Some(&b), t0 + 3600, both).1,
            Reason::CorePin
        );
        assert_eq!(
            decide_all("bb", Some(&b), t0 + 3600, only).1,
            Reason::Changed
        );
    }

    #[test]
    fn a_stale_other_repo_wait_is_an_unreadable_wait() {
        let mut stale = issue(215, &["stage:review"], "t");
        stale.body = "Waits for: faberline/core#705, #7".into();
        let closed = |_: &str, _: u64| Ok(false);
        let denied = |_: &str, _: u64| Err("HTTP 403".into());
        assert!(names_other_repo_wait(&stale, "faberline/tape"));
        assert!(unreadable_wait(&stale, "faberline/tape", closed));
        assert!(unreadable_wait(&stale, "faberline/tape", denied));
        // One open target is a real wait.
        let open_core = |r: &str, _: u64| Ok(r == "faberline/core");
        assert!(!unreadable_wait(&stale, "faberline/tape", open_core));
        // Only the same repository, a blocked issue, or no stage: not listed.
        let mut same = stale.clone();
        same.body = "Waits for: #7".into();
        assert!(!unreadable_wait(&same, "faberline/tape", closed));
        let mut blocked = stale.clone();
        blocked.labels.push("blocked".into());
        assert!(!unreadable_wait(&blocked, "faberline/tape", closed));
        let mut none = stale;
        none.body = "Waits for: none".into();
        assert!(!unreadable_wait(&none, "faberline/tape", closed));
    }

    #[test]
    fn an_unblocked_issue_with_an_unanswered_blocked_signal_is_unclaimable() {
        let signal = CommentFact {
            body: "<!-- aw:signal stage=tdd agent=claude outcome=blocked -->\nwaits".into(),
            created_at: "2026-11-30T13:39:00Z".into(),
        };
        let answer = CommentFact {
            body: "desk: the blockers are closed.".into(),
            created_at: "2026-12-01T14:00:00Z".into(),
        };
        let open = issue(397, &["stage:tdd", "agent:claude", "p1"], "t");
        assert!(may_be_unclaimable(&open));
        assert!(unclaimable(&open, std::slice::from_ref(&signal)));
        assert!(!unclaimable(&open, &[signal.clone(), answer]));
        assert!(!unclaimable(&open, &[]));
        let blocked = issue(398, &["stage:tdd", "agent:claude", "blocked"], "t");
        assert!(!may_be_unclaimable(&blocked));
        assert!(!unclaimable(&blocked, std::slice::from_ref(&signal)));
        assert!(!may_be_unclaimable(&issue(1, &["decision"], "t")));
        assert!(!may_be_unclaimable(&issue(2, &["stage:done"], "t")));
        assert!(!may_be_unclaimable(&issue(
            3,
            &["stage:spec", "status"],
            "t"
        )));
    }
}
