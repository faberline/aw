//! The core pin of a repository against the newest `core` release
//! (supervisor rule G49, CR3 of `docs/standards/core-reuse.md`).
//!
//! `aw supervise --check` reads the release tags of `core` and the tags that
//! the root `Cargo.toml` of the repository pins. A pin that is not the newest
//! release is work for the supervisor: it opens the re-pin issue. When an
//! open issue already names the newest release, the work is done and the
//! check keeps its result.

use crate::domain::desk::facts::IssueFact;
use crate::domain::desk::time::epoch;
use crate::domain::standards::core_reuse::{GRACE_DAYS, release_version};

/// The tags of `core` that the root manifest of a repository pins.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Pins {
    /// The tags that count.
    pub tags: Vec<String>,
    /// The tags of the dependencies that `intentional_old_pins` of `aw.toml`
    /// names (faberline/aw#825).
    pub ignored: Vec<String>,
}

/// The core pin of one repository.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum CorePin {
    /// No pin, no `core` release, or the pin is the newest release.
    Current,
    /// The pin is `back` releases before `newest`. One release back has the
    /// 7 days of CR3; two or more have no grace.
    Behind {
        pin: String,
        newest: String,
        back: usize,
    },
    /// The release tags or the manifest could not be read.
    Unread,
}

impl CorePin {
    /// The value of `core_pin=` in the check line.
    pub fn word(&self) -> String {
        match self {
            CorePin::Current => "none".into(),
            CorePin::Behind { pin, newest, .. } => format!("{pin}..{newest}"),
            CorePin::Unread => "unread".into(),
        }
    }

    /// The value of `core_back=` in the check line.
    pub fn back(&self) -> usize {
        match self {
            CorePin::Behind { back, .. } => *back,
            _ => 0,
        }
    }

    /// The newest release, when the pin is behind it.
    pub fn newest(&self) -> Option<&str> {
        match self {
            CorePin::Behind { newest, .. } => Some(newest),
            _ => None,
        }
    }
}

/// The whole hours from `now` to the CR3 deadline of a pin that is one
/// release back: `GRACE_DAYS` after `released`, the commit date of the newest
/// release tag. Negative when the deadline is past. `None` for a date that
/// cannot be read.
pub fn cr3_hours_left(released: &str, now: i64) -> Option<i64> {
    epoch(released).map(|at| (at + GRACE_DAYS * 86_400 - now).div_euclid(3600))
}

/// The value of `core_cr3_h=` in the check line.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Cr3 {
    /// The pin is not behind: CR3 has no deadline.
    None,
    /// The hours left. `0` for a pin two or more releases back: no grace.
    Hours(i64),
    /// The pin or the date of the release could not be read.
    Unread,
}

impl Cr3 {
    pub fn word(self) -> String {
        match self {
            Cr3::None => "none".into(),
            Cr3::Hours(h) => h.to_string(),
            Cr3::Unread => "unread".into(),
        }
    }
}

/// The place of a tag in the release order. A release candidate of `vX.Y.Z`
/// is just below `vX.Y.Z`. `None` for a tag that is not a version.
fn order(tag: &str) -> Option<((u64, u64, u64), bool)> {
    if let Some(v) = release_version(tag) {
        return Some((v, true));
    }
    let (base, _) = tag.split_once('-')?;
    release_version(base).map(|v| (v, false))
}

/// Compare the pinned tags of a repository (`pins`) with the tags of `core`
/// (`tags`). With more than one pin (a CR2 finding), the oldest one counts.
/// A pin that is not a version is a CR1 finding: this check passes over it.
pub fn core_pin(pins: &[String], tags: &[String]) -> CorePin {
    let mut releases: Vec<((u64, u64, u64), &str)> = tags
        .iter()
        .filter_map(|t| release_version(t).map(|v| (v, t.as_str())))
        .collect();
    releases.sort();
    let Some((_, newest)) = releases.last() else {
        return CorePin::Current;
    };
    let oldest = pins
        .iter()
        .filter_map(|p| order(p).map(|o| (o, p)))
        .min_by_key(|(o, _)| *o);
    let Some((at, pin)) = oldest else {
        return CorePin::Current;
    };
    let back = releases.iter().filter(|(v, _)| (*v, true) > at).count();
    if back == 0 {
        return CorePin::Current;
    }
    CorePin::Behind {
        pin: pin.clone(),
        newest: (*newest).to_string(),
        back,
    }
}

/// `text` names the tag as a whole word: `v0.6.1` is not in `v0.6.10`, in
/// `v0.6.1-rc.1` or in `v0.6.1.2`.
pub fn names_tag(text: &str, tag: &str) -> bool {
    if tag.is_empty() {
        return false;
    }
    text.match_indices(tag).any(|(at, _)| {
        let before = text[..at].chars().next_back();
        let mut after = text[at + tag.len()..].chars();
        let next = after.next();
        let then = after.next();
        let joined = match next {
            Some(c) if c.is_ascii_alphanumeric() || c == '-' => true,
            Some('.') => then.is_some_and(|c| c.is_ascii_digit()),
            _ => false,
        };
        !before.is_some_and(|c| c.is_ascii_alphanumeric()) && !joined
    })
}

/// The issue can be the one that moves the core pin: its title has the word
/// `core`, and it is not a status board.
pub fn may_cover(issue: &IssueFact) -> bool {
    !issue.has("status") && issue.title.to_ascii_lowercase().contains("core")
}

/// The title or the body of the issue names the release.
pub fn covers(issue: &IssueFact, newest: &str) -> bool {
    may_cover(issue) && (names_tag(&issue.title, newest) || names_tag(&issue.body, newest))
}

/// The issue has the fixed title of G49, `re-pin core to <tag>`. A comment on
/// such an issue that names a newer release counts too, so a new release
/// needs no second issue.
pub fn is_repin_issue(issue: &IssueFact) -> bool {
    may_cover(issue) && issue.title.to_ascii_lowercase().contains("re-pin core")
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tags() -> Vec<String> {
        [
            "v0.5.4",
            "v0.6.1-rc.1",
            "v0.6.1",
            "v0.5.5",
            "v0.6.0",
            "v0.6.0-rc.1",
            "nightly",
        ]
        .iter()
        .map(|t| t.to_string())
        .collect()
    }

    fn pin(pins: &[&str]) -> CorePin {
        let pins: Vec<String> = pins.iter().map(|p| p.to_string()).collect();
        core_pin(&pins, &tags())
    }

    fn behind(pin: &str, back: usize) -> CorePin {
        CorePin::Behind {
            pin: pin.into(),
            newest: "v0.6.1".into(),
            back,
        }
    }

    #[test]
    fn the_newest_pin_and_no_pin_are_current() {
        assert_eq!(pin(&["v0.6.1"]), CorePin::Current);
        assert_eq!(pin(&[]), CorePin::Current);
        assert_eq!(CorePin::Current.word(), "none");
        assert_eq!(CorePin::Current.back(), 0);
        assert_eq!(CorePin::Current.newest(), None);
        // A pin above every release tag that was read, and a pin that is not
        // a version (CR1), are not behind.
        assert_eq!(pin(&["v0.7.0"]), CorePin::Current);
        assert_eq!(pin(&["main-snapshot"]), CorePin::Current);
        // A core with no release has nothing to pin.
        assert_eq!(
            core_pin(&["v0.1.0".into()], &["v0.2.0-rc.1".into()]),
            CorePin::Current
        );
    }

    #[test]
    fn one_release_back_and_two_or_more_back_are_behind() {
        // A release candidate of core is not a release: it adds no step.
        assert_eq!(pin(&["v0.6.0"]), behind("v0.6.0", 1));
        // faberline/keep pinned v0.5.5 while v0.6.1 was the newest release.
        let keep = pin(&["v0.5.5"]);
        assert_eq!(keep, behind("v0.5.5", 2));
        assert_eq!(keep.word(), "v0.5.5..v0.6.1");
        assert_eq!(keep.back(), 2);
        assert_eq!(keep.newest(), Some("v0.6.1"));
        assert_eq!(pin(&["v0.5.4"]), behind("v0.5.4", 3));
        // A release older than every tag that was read.
        assert_eq!(pin(&["v0.1.0"]), behind("v0.1.0", 4));
    }

    #[test]
    fn the_oldest_of_two_pins_counts_and_a_candidate_pin_is_behind_its_release() {
        assert_eq!(pin(&["v0.6.1", "v0.5.5"]), behind("v0.5.5", 2));
        assert_eq!(pin(&["v0.6.1-rc.1"]), behind("v0.6.1-rc.1", 1));
        assert_eq!(pin(&["v0.6.0-rc.1"]), behind("v0.6.0-rc.1", 2));
        assert_eq!(CorePin::Unread.word(), "unread");
        assert_eq!(CorePin::Unread.back(), 0);
    }

    #[test]
    fn the_cr3_deadline_is_seven_days_after_the_newest_release() {
        let at = |text| epoch(text).unwrap();
        let released = "2026-11-30T11:24:00Z";
        assert_eq!(cr3_hours_left(released, at(released)), Some(168));
        assert_eq!(
            cr3_hours_left(released, at("2026-12-04T16:25:00Z")),
            Some(66)
        );
        assert_eq!(
            cr3_hours_left(released, at("2026-12-07T11:24:00Z")),
            Some(0)
        );
        assert_eq!(
            cr3_hours_left(released, at("2026-12-07T11:24:01Z")),
            Some(-1)
        );
        assert_eq!(cr3_hours_left("soon", 0), None);
        assert_eq!(Cr3::None.word(), "none");
        assert_eq!(Cr3::Hours(-3).word(), "-3");
        assert_eq!(Cr3::Unread.word(), "unread");
    }

    #[test]
    fn a_tag_is_named_only_as_a_whole_word() {
        assert!(names_tag("re-pin core to v0.6.1", "v0.6.1"));
        assert!(names_tag("move to v0.6.1.", "v0.6.1"));
        assert!(names_tag("(v0.6.1) now", "v0.6.1"));
        assert!(names_tag("old v0.6.10, new v0.6.1", "v0.6.1"));
        assert!(!names_tag("re-pin core to v0.6.10", "v0.6.1"));
        assert!(!names_tag("try v0.6.1-rc.1", "v0.6.1"));
        assert!(!names_tag("try v0.6.1.2", "v0.6.1"));
        assert!(!names_tag("xv0.6.1", "v0.6.1"));
        assert!(!names_tag("re-pin core to v0.6.0", "v0.6.1"));
        assert!(!names_tag("anything", ""));
    }

    #[test]
    fn an_issue_covers_the_release_when_its_title_has_core_and_it_names_the_tag() {
        let issue = |title: &str, body: &str, labels: &[&str]| IssueFact {
            title: title.into(),
            body: body.into(),
            labels: labels.iter().map(|l| l.to_string()).collect(),
            ..IssueFact::default()
        };
        let named = issue("re-pin core to v0.6.1", "", &["stage:spec"]);
        assert!(covers(&named, "v0.6.1"));
        assert!(is_repin_issue(&named));
        let body = issue("Bump the Core pin", "pins v0.5.5; current is v0.6.1", &[]);
        assert!(covers(&body, "v0.6.1"));
        assert!(!is_repin_issue(&body));
        // The issue for the release before: only a comment can cover it.
        let old = issue("re-pin core to v0.6.0 (CR3 fails from 2026-12-07)", "", &[]);
        assert!(!covers(&old, "v0.6.1"));
        assert!(is_repin_issue(&old));
        // No word `core` in the title, or a status board: not the issue.
        assert!(!covers(&issue("upgrade tokio", "v0.6.1", &[]), "v0.6.1"));
        let board = issue("status(core)", "re-pin core to v0.6.1", &["status"]);
        assert!(!covers(&board, "v0.6.1"));
        assert!(!is_repin_issue(&board));
    }
}
