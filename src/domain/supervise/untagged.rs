//! A merged release preparation with no tag (supervisor rule G97).
//!
//! The version of the root `Cargo.toml` on `main` is newer than the newest
//! release tag. When no open issue and no `decision` item of the repository
//! names the new tag, nobody asks the owner for the tag: that is work for the
//! supervisor.

use crate::domain::desk::facts::RepoFacts;
use crate::domain::standards::core_reuse::release_version;
use crate::domain::supervise::core_pin::names_tag;

/// The release that waits for its tag.
#[derive(Clone, Debug, PartialEq, Eq)]
pub enum Untagged {
    /// No release waits, or something already names it.
    None,
    /// The tag that the version of `main` gives.
    Tag(String),
    /// `[supervise] untagged_release = false` of `aw.toml` turns the check
    /// off: a repository that moves its version in a normal pull request.
    Off,
    /// The version, the tags, `aw.toml`, the `decision` items or the `ci` run
    /// could not be read.
    Unread,
}

impl Untagged {
    /// The value of `untagged=` in the check line.
    pub fn word(&self) -> &str {
        match self {
            Untagged::None => "none",
            Untagged::Tag(tag) => tag,
            Untagged::Off => "off",
            Untagged::Unread => "unread",
        }
    }
}

type Version = (u64, u64, u64);

fn version_of(text: &str) -> Option<Version> {
    release_version(&format!("v{text}"))
}

/// The version of a release tag of `repo` (`owner/name`), with the text before
/// the version: `v` or `<name>@`.
fn release_tag<'a>(name: &str, tag: &'a str) -> Option<(&'a str, Version)> {
    // The name comes first: a repository name can start with `v`.
    let rest = tag
        .strip_prefix(name)
        .and_then(|r| r.strip_prefix('@'))
        .or_else(|| tag.strip_prefix('v'))?;
    Some((&tag[..tag.len() - rest.len()], version_of(rest)?))
}

/// The tag that `version` of `main` waits for: `version` is `X.Y.Z` and newer
/// than the newest release tag. The new tag has the form of the newest one. A
/// repository with no release tag gives `None`: its first release is not a
/// preparation that someone forgot.
pub fn candidate(repo: &str, version: &str, tags: &[String]) -> Option<String> {
    let name = repo.rsplit('/').next().unwrap_or(repo);
    let (prefix, newest) = tags
        .iter()
        .filter_map(|t| release_tag(name, t))
        .max_by_key(|(_, v)| *v)?;
    (version_of(version)? > newest).then(|| format!("{prefix}{version}"))
}

/// An open issue of the repository, not the status board, names `tag`.
pub fn named_by_issue(facts: &RepoFacts, tag: &str) -> bool {
    facts
        .issues
        .iter()
        .filter(|i| !i.has("status"))
        .any(|i| names_tag(&i.title, tag) || names_tag(&i.body, tag))
}

/// The board holds `<!-- aw:untagged tag=<tag> issue=#<n> -->` and the issue
/// `<n>` of the repository is open: the supervisor found that the release
/// waits for that issue first, and the issue need not name the tag (G97).
pub fn held_by_board(board: Option<&str>, facts: &RepoFacts, tag: &str) -> bool {
    const START: &str = "<!-- aw:untagged ";
    let Some(board) = board else {
        return false;
    };
    board.match_indices(START).any(|(at, _)| {
        let rest = &board[at + START.len()..];
        let Some(end) = rest.find("-->") else {
            return false;
        };
        let value = |key: &str| {
            rest[..end]
                .split_whitespace()
                .find_map(|w| w.strip_prefix(key))
        };
        let issue = value("issue=#").and_then(|n| n.parse::<u64>().ok());
        value("tag=") == Some(tag) && facts.issues.iter().any(|i| Some(i.number) == issue)
    })
}

/// A `decision(<name>)` item, open or closed, names `tag`. A closed item is an
/// answer of the owner, so it is not asked again. `decisions` is title and
/// body.
pub fn named_by_decision(repo: &str, decisions: &[(String, String)], tag: &str) -> bool {
    let name = repo.rsplit('/').next().unwrap_or(repo);
    let start = format!("decision({name})");
    decisions
        .iter()
        .filter(|(title, _)| title.starts_with(&start))
        .any(|(title, body)| names_tag(title, tag) || names_tag(body, tag))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::desk::facts::IssueFact;

    fn tags(list: &[&str]) -> Vec<String> {
        list.iter().map(|t| t.to_string()).collect()
    }

    #[test]
    fn a_newer_version_than_the_newest_tag_waits_for_its_tag() {
        let core = tags(&["v0.6.1", "v0.5.0", "v0.6.2-rc.1", "nightly"]);
        assert_eq!(candidate("o/core", "0.6.2", &core), Some("v0.6.2".into()));
        for old in ["0.6.1", "0.6.0", "0.6.2-rc.2", "soon"] {
            assert_eq!(candidate("o/core", old, &core), None, "{old}");
        }
        assert_eq!(candidate("o/core", "0.1.0", &[]), None);
        assert_eq!(candidate("o/core", "0.1.0", &tags(&["other@0.0.1"])), None);
        // A repository name that starts with `v`.
        assert_eq!(
            candidate("o/vat", "0.2.0", &tags(&["vat@0.1.0"])),
            Some("vat@0.2.0".into())
        );
        // The new tag has the form of the newest one.
        let app = tags(&["tape@0.5.0", "v0.1.0"]);
        assert_eq!(
            candidate("o/tape", "0.6.0", &app),
            Some("tape@0.6.0".into())
        );
    }

    #[test]
    fn an_issue_or_a_decision_that_names_the_tag_covers_it() {
        let issue = |label: &str, body: &str| IssueFact {
            labels: vec![label.into()],
            body: body.into(),
            ..IssueFact::default()
        };
        let mut facts = RepoFacts {
            issues: vec![issue("status", "v0.6.2"), issue("p1", "after v0.6.20")],
            ..RepoFacts::default()
        };
        assert!(!named_by_issue(&facts, "v0.6.2"));
        facts.issues.push(issue("p1", "Waits for the tag v0.6.2."));
        assert!(named_by_issue(&facts, "v0.6.2"));
        let decision = |title: &str| vec![(title.to_string(), String::new())];
        let mine = decision("decision(core): push v0.6.2");
        assert!(named_by_decision("o/core", &mine, "v0.6.2"));
        assert!(!named_by_decision("o/tape", &mine, "v0.6.2"));
        assert!(!named_by_decision("o/core", &mine, "v0.6.3"));
        assert_eq!(Untagged::Tag("v1.0.0".into()).word(), "v1.0.0");
        assert_eq!(Untagged::None.word(), "none");
        assert_eq!(Untagged::Unread.word(), "unread");
        assert_eq!(Untagged::Off.word(), "off");
    }

    #[test]
    fn a_board_marker_holds_the_tag_while_its_issue_is_open() {
        let facts = RepoFacts {
            issues: vec![IssueFact {
                number: 12,
                ..IssueFact::default()
            }],
            ..RepoFacts::default()
        };
        let held = |board: &str| held_by_board(Some(board), &facts, "v0.6.2");
        assert!(held("x\n<!-- aw:untagged tag=v0.6.2 issue=#12 -->\n"));
        for board in [
            // The issue is closed, the tag is another one, or the marker is
            // not complete.
            "<!-- aw:untagged tag=v0.6.2 issue=#13 -->",
            "<!-- aw:untagged tag=v0.6.20 issue=#12 -->",
            "<!-- aw:untagged tag=v0.6.2 -->",
            "<!-- aw:untagged tag=v0.6.2 issue=#12",
            "v0.6.2 waits for #12",
        ] {
            assert!(!held(board), "{board}");
        }
        assert!(!held_by_board(None, &facts, "v0.6.2"));
    }
}
