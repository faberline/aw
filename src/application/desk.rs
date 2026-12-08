//! `aw desk patrol`: read every repository and list what the desk must look at.

use crate::domain::desk::advisories::{self, Report as AdvisoryReport};
use crate::domain::desk::checks::{self, Settings};
use crate::domain::desk::ports::{AdvisorySource, DeskSource};
use crate::domain::desk::report::Report;

/// Patrol `repos` (full `owner/name`) and the aw repository `aw_repo`.
pub fn patrol(
    source: &(dyn DeskSource + Sync),
    repos: &[String],
    aw_repo: &str,
    settings: &Settings,
) -> Report {
    // aw is one section, the aw one. A list that names aw does not add a second.
    let others: Vec<&String> = repos.iter().filter(|r| r.as_str() != aw_repo).collect();
    // Each repository is read in its own thread: ten repositories take the
    // time of the slowest one.
    let sections: Vec<_> = std::thread::scope(|scope| {
        let handles: Vec<_> = others
            .iter()
            .map(|repo| {
                scope.spawn(move || match source.facts(repo) {
                    Ok(facts) => checks::repo_section(&facts, settings),
                    Err(call) => checks::unknown_section(repo, &call),
                })
            })
            .collect();
        let aw = scope.spawn(|| match source.facts(aw_repo) {
            Ok(facts) => {
                let mut section = checks::repo_section(&facts, settings);
                section
                    .items
                    .retain(|i| matches!(i.check.as_str(), "main-red" | "pr-stuck"));
                section.items.extend(checks::aw_section(&facts).items);
                section
            }
            Err(call) => checks::unknown_section(aw_repo, &call),
        });
        let mut all: Vec<_> = handles
            .into_iter()
            .zip(others.iter())
            .map(|(h, repo)| {
                h.join()
                    .unwrap_or_else(|_| checks::unknown_section(repo, "the read panicked"))
            })
            .collect();
        all.push(
            aw.join()
                .unwrap_or_else(|_| checks::unknown_section(aw_repo, "the read panicked")),
        );
        all
    });
    Report::new(sections)
}

/// `aw desk advisories`: read the newest dependency audit of each repository;
/// when one names an advisory, read the lock files and the open issues of
/// every repository. A read that panics is a repository that was not read.
pub fn advisories(source: &(dyn AdvisorySource + Sync), repos: &[String]) -> AdvisoryReport {
    let audits = each(repos, |repo| source.audit(repo));
    if advisories::sections(&audits).1.is_empty() {
        return advisories::report(&audits, &[]);
    }
    let holdings = each(repos, |repo| source.holdings(repo));
    advisories::report(&audits, &holdings)
}

/// One read for each repository, each in its own thread, in the given order.
fn each<T: Send>(
    repos: &[String],
    read: impl Fn(&str) -> Result<T, String> + Sync,
) -> Vec<(String, Result<T, String>)> {
    std::thread::scope(|scope| {
        let handles: Vec<_> = repos
            .iter()
            .map(|repo| {
                let read = &read;
                scope.spawn(move || read(repo))
            })
            .collect();
        handles
            .into_iter()
            .zip(repos)
            .map(|(h, repo)| {
                let read = h
                    .join()
                    .unwrap_or_else(|_| Err("the read panicked".to_string()));
                (repo.clone(), read)
            })
            .collect()
    })
}

/// The repositories of `aw desk advisories`: `repos`, then aw when `aw_repo`
/// is given. A repository is named once.
pub fn advisory_repos(repos: &[String], aw_repo: Option<&str>) -> Vec<String> {
    let mut all: Vec<String> = Vec::new();
    for repo in repos.iter().map(String::as_str).chain(aw_repo) {
        if !all.iter().any(|r| r == repo) {
            all.push(repo.to_string());
        }
    }
    all
}

/// The full `owner/name` of each repository to patrol and of aw. A name in
/// `only` replaces the configured list; a name with a slash is kept as is.
pub fn repo_names(
    org: &str,
    configured: &[String],
    aw: &str,
    only: &[String],
) -> (Vec<String>, String) {
    let full = |name: &str| {
        if name.contains('/') {
            name.to_string()
        } else {
            format!("{org}/{name}")
        }
    };
    let list = if only.is_empty() { configured } else { only };
    (list.iter().map(|n| full(n)).collect(), full(aw))
}
