//! `aw supervise --check`: one line that says whether the supervisor has
//! anything new to decide. It reads and writes nothing else.

use std::fmt;

use crate::domain::desk::facts::RepoFacts;
use crate::domain::desk::ports::ReadError;
use crate::domain::supervise::core_pin::{CorePin, core_pin, covers, is_repin_issue, names_tag};
use crate::domain::supervise::{
    Reason, SuperviseSource, decide_all, may_be_unclaimable, names_other_repo_wait, snapshot,
    unclaimable, unreadable_wait,
};

/// The answer of the check.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Check {
    pub quick: bool,
    pub reason: Reason,
    pub fp: String,
    pub last_fp: Option<String>,
    pub full_age_min: Option<i64>,
    pub summary: String,
    /// The issues that no run can claim: no `blocked` label, and a `blocked`
    /// signal with no answer (faberline/aw#801).
    pub unclaimable: Vec<u64>,
    /// The issues with a stage label, no `blocked` label and a `Waits for:`
    /// line that names another repository, where no target is open: each
    /// target is closed or cannot be read (faberline/aw#804).
    pub unreadable_wait: Vec<u64>,
    /// The core pin against the newest `core` release (G49).
    pub core_pin: CorePin,
    /// Why the core pin could not be read, when `core_pin` is `Unread`. The
    /// check keeps the result that it has without the pin.
    pub core_note: Option<String>,
}

impl fmt::Display for Check {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let age = self
            .full_age_min
            .map_or("none".to_string(), |m| m.to_string());
        let unclaimable = if self.unclaimable.is_empty() {
            "none".to_string()
        } else {
            let numbers: Vec<String> = self.unclaimable.iter().map(u64::to_string).collect();
            numbers.join(",")
        };
        let unreadable = if self.unreadable_wait.is_empty() {
            "none".to_string()
        } else {
            let numbers: Vec<String> = self.unreadable_wait.iter().map(u64::to_string).collect();
            numbers.join(",")
        };
        write!(
            f,
            "{} reason={} fp={} last_fp={} full_age_min={age} {} unclaimable={unclaimable} unreadable_wait={unreadable} core_pin={} core_back={}",
            if self.quick { "quick" } else { "full" },
            self.reason.word(),
            self.fp,
            self.last_fp.as_deref().unwrap_or("none"),
            self.summary,
            self.core_pin.word(),
            self.core_pin.back()
        )
    }
}

/// The repository name for the board title: `status(<name>)`.
pub fn board_title(repo: &str) -> String {
    format!("status({})", repo.rsplit('/').next().unwrap_or(repo))
}

/// The repository that holds the shared crates: `<owner>/core`. `None` for
/// `core` itself and for a name without an owner.
pub fn core_of(repo: &str) -> Option<String> {
    let (owner, name) = repo.split_once('/')?;
    (name != "core").then(|| format!("{owner}/core"))
}

/// The core pin of `repo`. A repository with no pin does not read the tags
/// of `core`.
fn read_core_pin(source: &dyn SuperviseSource, repo: &str) -> Result<CorePin, ReadError> {
    let Some(core) = core_of(repo) else {
        return Ok(CorePin::Current);
    };
    let pins = source.core_pins(repo, &core)?;
    if pins.is_empty() {
        return Ok(CorePin::Current);
    }
    Ok(core_pin(&pins, &source.tags(&core)?))
}

/// An open issue of `repo` names the release `newest`: in its title or body,
/// or in a comment on an issue with the title `re-pin core to <tag>`.
fn core_issue_is_open(
    source: &dyn SuperviseSource,
    repo: &str,
    facts: &RepoFacts,
    newest: &str,
) -> Result<bool, ReadError> {
    if facts.issues.iter().any(|i| covers(i, newest)) {
        return Ok(true);
    }
    for issue in facts.issues.iter().filter(|i| is_repin_issue(i)) {
        let comments = source.comments(repo, issue.number)?;
        if comments.iter().any(|c| names_tag(&c.body, newest)) {
            return Ok(true);
        }
    }
    Ok(false)
}

/// Read `repo` and its board in `board_repo` at the Unix time `now`.
pub fn check(
    source: &dyn SuperviseSource,
    repo: &str,
    board_repo: &str,
    now: i64,
) -> Result<Check, String> {
    let facts = source.facts(repo)?;
    let running = source.running(repo)?;
    let board = source.board(board_repo, &board_title(repo))?;
    let snap = snapshot(&facts, &running, now);
    let mut stuck = Vec::new();
    for issue in facts.issues.iter().filter(|i| may_be_unclaimable(i)) {
        if unclaimable(issue, &source.comments(repo, issue.number)?) {
            stuck.push(issue.number);
        }
    }
    stuck.sort_unstable();
    let mut unreadable = Vec::new();
    for issue in facts
        .issues
        .iter()
        .filter(|i| names_other_repo_wait(i, repo))
    {
        if unreadable_wait(issue, repo, |r, n| source.issue_is_open(r, n)) {
            unreadable.push(issue.number);
        }
    }
    unreadable.sort_unstable();
    // A core pin that cannot be read changes nothing: the check keeps its
    // result, and the line says `core_pin=unread`.
    let (pin, core_note) = match read_core_pin(source, repo) {
        Ok(pin) => (pin, None),
        Err(e) => (CorePin::Unread, Some(e)),
    };
    let needs_issue = match pin.newest() {
        Some(newest) => !core_issue_is_open(source, repo, &facts, newest)?,
        None => false,
    };
    let (quick, reason, full_age_min) = decide_all(
        &snap.fp,
        board.as_deref(),
        now,
        snap.red,
        !stuck.is_empty(),
        !unreadable.is_empty(),
        needs_issue,
    );
    let last_fp = board
        .as_deref()
        .and_then(crate::domain::supervise::Marker::parse)
        .map(|m| m.fp);
    Ok(Check {
        quick,
        reason,
        fp: snap.fp,
        last_fp,
        full_age_min,
        summary: snap.summary,
        unclaimable: stuck,
        unreadable_wait: unreadable,
        core_pin: pin,
        core_note,
    })
}
