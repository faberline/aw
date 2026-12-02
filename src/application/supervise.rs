//! `aw supervise --check`: one line that says whether the supervisor has
//! anything new to decide. It reads and writes nothing else.

use std::fmt;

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
            "{} reason={} fp={} last_fp={} full_age_min={age} {} unclaimable={unclaimable} unreadable_wait={unreadable}",
            if self.quick { "quick" } else { "full" },
            self.reason.word(),
            self.fp,
            self.last_fp.as_deref().unwrap_or("none"),
            self.summary
        )
    }
}

/// The repository name for the board title: `status(<name>)`.
pub fn board_title(repo: &str) -> String {
    format!("status({})", repo.rsplit('/').next().unwrap_or(repo))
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
    let (quick, reason, full_age_min) = decide_all(
        &snap.fp,
        board.as_deref(),
        now,
        snap.red,
        !stuck.is_empty(),
        !unreadable.is_empty(),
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
    })
}
