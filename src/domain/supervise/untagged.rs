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
    /// The version, the tags or the `decision` items could not be read.
    Unread,
}

impl Untagged {
    /// The value of `untagged=` in the check line.
    pub fn word(&self) -> &str {
        match self {
            Untagged::None => "none",
            Untagged::Tag(tag) => tag,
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
    let rest = tag
        .strip_prefix('v')
        .or_else(|| tag.strip_prefix(name).and_then(|r| r.strip_prefix('@')))?;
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
    }
}
