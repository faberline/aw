//! `aw supervise --check`: one line that says whether the supervisor has
//! anything new to decide. It reads and writes nothing else.

use std::fmt;

use crate::domain::desk::facts::RepoFacts;
use crate::domain::desk::ports::ReadError;
use crate::domain::standards::core_reuse::release_version;
use crate::domain::supervise::core_pin::{
    CorePin, Cr3, core_pin, covers, cr3_hours_left, is_repin_issue, names_tag,
};
use crate::domain::supervise::untagged::{self, Untagged};
use crate::domain::supervise::{
    Reason, SuperviseSource, Waiting, decide_all, expedite, may_be_unclaimable,
    names_other_repo_wait, snapshot, stale_blocks, unclaimable, unlabelled, unreadable_wait,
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
    /// The hours left to the CR3 deadline of the pin (G49).
    pub core_cr3: Cr3,
    /// The blockers of `expedite` issues that need the label, at most
    /// `expedite::LIMIT` (G94).
    pub expedite_blockers: Vec<u64>,
    /// Why the events for `expedite_blockers` could not be read. The list is
    /// then empty, the line says `expedite_blockers=unread`, and the check
    /// keeps the result that it has without it.
    pub expedite_note: Option<String>,
    /// The number of `core` tags that `intentional_old_pins` of `aw.toml`
    /// takes out of the pin (faberline/aw#825).
    pub core_ignored: usize,
    /// The release that waits for its tag (G97).
    pub untagged: Untagged,
    /// Why `untagged` is `Unread`. The check keeps the result that it has
    /// without it.
    pub untagged_note: Option<String>,
    /// The new issues of worker runs with no stage label, at most
    /// `unlabelled::LIMIT` (G99).
    pub unlabelled_new: Vec<u64>,
    /// Why the creation times for `unlabelled_new` could not be read. The
    /// list is then empty, the line says `unlabelled_new=unread`, and the
    /// check keeps the result that it has without it.
    pub unlabelled_note: Option<String>,
    /// One `g53:` line for each blocked issue that waits only for closed
    /// issues, or for one that a split closed (faberline/aw#896).
    pub stale_blocks: Vec<String>,
}

/// Issue numbers as the value of a field of the line: `7,9` or `none`.
fn numbers(list: &[u64]) -> String {
    if list.is_empty() {
        return "none".to_string();
    }
    let words: Vec<String> = list.iter().map(u64::to_string).collect();
    words.join(",")
}

impl fmt::Display for Check {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        let age = self
            .full_age_min
            .map_or("none".to_string(), |m| m.to_string());
        write!(
            f,
            "{} reason={} fp={} last_fp={} full_age_min={age} {} unclaimable={} unreadable_wait={} core_pin={} core_back={} core_cr3_h={} expedite_blockers={} core_pin_ignored={} untagged={} unlabelled_new={}",
            if self.quick { "quick" } else { "full" },
            self.reason.word(),
            self.fp,
            self.last_fp.as_deref().unwrap_or("none"),
            self.summary,
            numbers(&self.unclaimable),
            numbers(&self.unreadable_wait),
            self.core_pin.word(),
            self.core_pin.back(),
            self.core_cr3.word(),
            match self.expedite_note {
                Some(_) => "unread".to_string(),
                None => numbers(&self.expedite_blockers),
            },
            self.core_ignored,
            self.untagged.word(),
            match self.unlabelled_note {
                Some(_) => "unread".to_string(),
                None => numbers(&self.unlabelled_new),
            }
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

/// The core pin of `repo`, and the number of tags that `aw.toml` takes out of
/// it. A repository with no pin does not read the tags of `core`.
fn read_core_pin(source: &dyn SuperviseSource, repo: &str) -> Result<(CorePin, usize), ReadError> {
    let Some(core) = core_of(repo) else {
        return Ok((CorePin::Current, 0));
    };
    let pins = source.core_pins(repo, &core)?;
    let ignored = pins.ignored.len();
    if pins.tags.is_empty() {
        return Ok((CorePin::Current, ignored));
    }
    Ok((core_pin(&pins.tags, &source.tags(&core)?), ignored))
}

/// The release of `repo` that waits for its tag, and whether it makes the run
/// full: only on a green newest commit (G97 step 2 opens nothing otherwise).
/// The `decision` items of `board_repo` are read only when no open issue of
/// `repo` names the tag and the board does not hold it.
fn read_untagged(
    source: &dyn SuperviseSource,
    repo: &str,
    board_repo: &str,
    board: Option<&str>,
    facts: &RepoFacts,
) -> Result<(Untagged, bool), ReadError> {
    let none = Ok((Untagged::None, false));
    let Some(version) = source.manifest_version(repo)? else {
        return none;
    };
    let Some(tag) = untagged::candidate(repo, &version, &source.tags(repo)?) else {
        return none;
    };
    if !source.untagged_release_on(repo)? {
        return Ok((Untagged::Off, false));
    }
    let named = untagged::named_by_issue(facts, &tag)
        || untagged::held_by_board(board, facts, &tag)
        || untagged::named_by_decision(repo, &source.decisions(board_repo)?, &tag);
    if named {
        return none;
    }
    let green = source.newest_ci_green(repo)?;
    Ok((Untagged::Tag(tag), green))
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

/// The CR3 hours of the pin. Only a pin one release back needs the date of
/// the newest release; a date that cannot be read changes nothing else.
fn read_cr3(source: &dyn SuperviseSource, repo: &str, pin: &CorePin, now: i64) -> Cr3 {
    match pin {
        CorePin::Current => Cr3::None,
        CorePin::Unread => Cr3::Unread,
        // A release candidate is not the release before: CR3 has no grace.
        CorePin::Behind {
            pin,
            newest,
            back: 1,
        } if release_version(pin).is_some() => core_of(repo)
            .and_then(|core| source.tag_date(&core, newest).ok())
            .and_then(|date| cr3_hours_left(&date, now))
            .map_or(Cr3::Unread, Cr3::Hours),
        CorePin::Behind { .. } => Cr3::Hours(0),
    }
}

/// The candidates of G94 whose `expedite` nobody removed, at most
/// `expedite::LIMIT`.
fn read_expedite_blockers(
    source: &dyn SuperviseSource,
    repo: &str,
    facts: &RepoFacts,
) -> Result<Vec<u64>, ReadError> {
    let mut found = Vec::new();
    for number in expedite::candidates(facts) {
        if found.len() == expedite::LIMIT {
            break;
        }
        if !source.was_unlabeled(repo, number, expedite::LABEL)? {
            found.push(number);
        }
    }
    Ok(found)
}

/// The new issues of G99. A repository with no candidate reads nothing.
fn read_unlabelled_new(
    source: &dyn SuperviseSource,
    repo: &str,
    facts: &RepoFacts,
    board: Option<&str>,
    now: i64,
) -> Result<Vec<u64>, ReadError> {
    let candidates = unlabelled::candidates(facts, board);
    if candidates.is_empty() {
        return Ok(Vec::new());
    }
    Ok(unlabelled::new_ones(
        &candidates,
        &source.newest_issues(repo)?,
        now,
    ))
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
    let (pin, core_ignored, core_note) = match read_core_pin(source, repo) {
        Ok((pin, ignored)) => (pin, ignored, None),
        Err(e) => (CorePin::Unread, 0, Some(e)),
    };
    // The same for a release that waits for its tag.
    let (untagged, untagged_waits, untagged_note) =
        match read_untagged(source, repo, board_repo, board.as_deref(), &facts) {
            Ok((untagged, waits)) => (untagged, waits, None),
            Err(e) => (Untagged::Unread, false, Some(e)),
        };
    let needs_issue = match pin.newest() {
        Some(newest) => !core_issue_is_open(source, repo, &facts, newest)?,
        None => false,
    };
    let core_cr3 = read_cr3(source, repo, &pin, now);
    // And for the events of the G94 candidates.
    let (expedite_blockers, expedite_note) = match read_expedite_blockers(source, repo, &facts) {
        Ok(found) => (found, None),
        Err(e) => (Vec::new(), Some(e)),
    };
    // And for the creation times of the G99 candidates.
    let (unlabelled_new, unlabelled_note) =
        match read_unlabelled_new(source, repo, &facts, board.as_deref(), now) {
            Ok(found) => (found, None),
            Err(e) => (Vec::new(), Some(e)),
        };
    let stale = stale_blocks(&facts);
    let waiting = Waiting {
        red: snap.red,
        unclaimable: !stuck.is_empty(),
        unreadable_wait: !unreadable.is_empty(),
        core_pin: needs_issue,
        expedite_blocker: !expedite_blockers.is_empty(),
        untagged: untagged_waits,
        unlabelled_new: !unlabelled_new.is_empty(),
        stale_block: !stale.is_empty(),
    };
    let (quick, reason, full_age_min) = decide_all(&snap.fp, board.as_deref(), now, waiting);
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
        core_cr3,
        expedite_blockers,
        expedite_note,
        core_ignored,
        untagged,
        untagged_note,
        unlabelled_new,
        unlabelled_note,
        stale_blocks: stale,
    })
}
