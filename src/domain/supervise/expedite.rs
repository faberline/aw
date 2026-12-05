//! The blockers of `expedite` issues (supervisor rule G94).
//!
//! `aw supervise --check` lists them, so the rule does not depend on a pass
//! that remembers to look (faberline/aw#824: a full run did not add the label
//! to faberline/lumen#533).

use crate::domain::desk::facts::RepoFacts;

/// The label the rule gives.
pub const LABEL: &str = "expedite";

/// The most issues the rule changes in one run.
pub const LIMIT: usize = 5;

/// The open issues of the repository that a `Waits for:` line in the body of
/// an open `expedite` issue names, and that have a `stage:*` label and no
/// `expedite`. Sorted, each one time. The `unlabeled` events are not read
/// here: a candidate whose label somebody removed is not one.
pub fn candidates(facts: &RepoFacts) -> Vec<u64> {
    let mut found: Vec<u64> = facts
        .issues
        .iter()
        .filter(|i| i.has(LABEL) && !i.has("status"))
        .flat_map(|waiting| {
            waiting
                .body_waits()
                .into_iter()
                .filter(|p| {
                    p.repo
                        .as_deref()
                        .is_none_or(|r| r.eq_ignore_ascii_case(&facts.repo))
                })
                .map(|p| p.number)
                .filter(|n| *n != waiting.number)
        })
        .filter(|n| {
            facts.issues.iter().any(|i| {
                i.number == *n
                    && !i.has(LABEL)
                    && !i.has("status")
                    && i.labels.iter().any(|l| l.starts_with("stage:"))
            })
        })
        .collect();
    found.sort_unstable();
    found.dedup();
    found
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::desk::facts::{CommentFact, IssueFact};

    fn issue(number: u64, labels: &[&str], body: &str) -> IssueFact {
        IssueFact {
            number,
            labels: labels.iter().map(|l| l.to_string()).collect(),
            body: body.into(),
            ..IssueFact::default()
        }
    }

    fn found(issues: Vec<IssueFact>) -> Vec<u64> {
        candidates(&RepoFacts {
            repo: "faberline/lumen".into(),
            issues,
            ..RepoFacts::default()
        })
    }

    #[test]
    fn the_open_blocker_of_an_expedite_issue_is_a_candidate() {
        // faberline/lumen#538 waited for faberline/lumen#533.
        let waiting = issue(
            538,
            &["expedite", "blocked", "stage:spec"],
            "Waits for: #533",
        );
        let blocker = issue(533, &["stage:spec", "p1"], "");
        assert_eq!(found(vec![waiting.clone(), blocker.clone()]), [533]);
        // Two waiting issues name it one time, and the full name counts.
        let other = issue(539, &["expedite"], "- Waits for: faberline/lumen#533, #540");
        let second = issue(540, &["stage:tdd", "blocked"], "");
        assert_eq!(found(vec![other, second, waiting, blocker]), [533, 540]);
    }

    #[test]
    fn each_condition_of_the_rule_is_needed() {
        let waiting = issue(1, &["expedite"], "Waits for: #2");
        let blocker = issue(2, &["stage:spec"], "");
        let with = |w: IssueFact, b: IssueFact| found(vec![w, b]);
        assert_eq!(with(waiting.clone(), blocker.clone()), [2]);
        // The waiting issue has no `expedite`.
        assert!(with(issue(1, &["p1"], "Waits for: #2"), blocker.clone()).is_empty());
        // The blocker has it already, has no stage, or is a status board.
        for labels in [
            &["stage:spec", "expedite"][..],
            &["p1"],
            &["stage:spec", "status"],
        ] {
            assert!(
                with(waiting.clone(), issue(2, labels, "")).is_empty(),
                "{labels:?}"
            );
        }
        // `none`, another repository, a number in parentheses, or no open
        // issue with that number (closed, or a pull request).
        for body in [
            "Waits for: none. #2 waits for this issue.",
            "Waits for: faberline/core#2",
            "Waits for: nothing (child of #2)",
            "Waits for: #3",
            "It waits for #2",
        ] {
            assert!(
                with(issue(1, &["expedite"], body), blocker.clone()).is_empty(),
                "{body}"
            );
        }
        // A wait in a comment is not the line of the body.
        let mut commented = issue(1, &["expedite"], "");
        commented.comments.push(CommentFact {
            body: "Waits for: #2".into(),
            created_at: "t".into(),
        });
        assert!(with(commented, blocker).is_empty());
        // An issue that names itself is not its own blocker.
        assert!(found(vec![issue(1, &["expedite", "stage:spec"], "Waits for: #1")]).is_empty());
    }
}
