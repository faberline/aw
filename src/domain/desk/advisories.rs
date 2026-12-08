//! `aw desk advisories`: which repositories hold a crate version that a failed
//! dependency audit names. The log of the failed job gives the advisory id, the
//! crate and the fixed versions; the lock files of each repository give the
//! versions it holds. These functions only read text.

use regex::Regex;
use serde::Serialize;
use std::sync::OnceLock;

use super::ports::ReadError;

/// One advisory of a failed audit log.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Advisory {
    /// For example `RUSTSEC-2026-0649`.
    pub id: String,
    pub krate: String,
    /// The version that the audited lock file holds.
    pub found: String,
    pub title: String,
    /// The version requirements that fix it (`>=1.0.157`). Empty: no fixed
    /// version exists, so every version is affected.
    pub patched: Vec<String>,
}

/// One failed job and its log.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct FailedJob {
    pub run: u64,
    pub job: u64,
    pub name: String,
    pub log: String,
}

/// The newest run of each workflow on the default branch. The repositories
/// give the audit different job names, so every failed job is read: a log
/// with an advisory block is a failed dependency audit.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct AuditRead {
    /// How many workflows have a push or schedule run.
    pub workflows: usize,
    pub failed: Vec<FailedJob>,
}

/// One `Cargo.lock` of a repository.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct LockFile {
    pub path: String,
    pub text: String,
}

/// One open issue (not a pull request).
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct OpenIssue {
    pub number: u64,
    pub title: String,
    pub body: String,
}

/// What a repository holds: its lock files and its open issues.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Holdings {
    pub locks: Vec<LockFile>,
    pub issues: Vec<OpenIssue>,
}

fn pattern(cell: &'static OnceLock<Regex>, text: &str) -> &'static Regex {
    cell.get_or_init(|| Regex::new(text).expect("the pattern is valid"))
}

/// One log line without the timestamp of GitHub and without colour codes.
fn clean(line: &str) -> String {
    static ANSI: OnceLock<Regex> = OnceLock::new();
    static STAMP: OnceLock<Regex> = OnceLock::new();
    let line = pattern(&ANSI, "\u{1b}\\[[0-9;]*[A-Za-z]").replace_all(line, "");
    pattern(&STAMP, r"^\u{feff}?\d{4}-\d{2}-\d{2}T[0-9:.]+Z ?")
        .replace(&line, "")
        .into_owned()
}

/// The advisories of a `cargo deny` or `cargo audit` log, in the order of the
/// log. A block with no `ID:` line (a yanked crate) is not an advisory.
pub fn parse_log(log: &str) -> Vec<Advisory> {
    static HEAD: OnceLock<Regex> = OnceLock::new();
    static CRATE: OnceLock<Regex> = OnceLock::new();
    static ID: OnceLock<Regex> = OnceLock::new();
    static SOLUTION: OnceLock<Regex> = OnceLock::new();
    let head = pattern(&HEAD, r"^(?:error|warning)\[[a-z-]+\]: (.*)$");
    let krate = pattern(&CRATE, r"│\s+([A-Za-z0-9_-]+) (\d[^\s]*)(?:\s|$)");
    let id = pattern(&ID, r"^\s*(?:[├└]\s*)?ID:\s+(\S+)");
    let solution = pattern(&SOLUTION, r"^\s*(?:[├└]\s*)?Solution:\s+(.*)$");
    // `cargo audit` gives one `Name: value` line for each field.
    static AUDIT_CRATE: OnceLock<Regex> = OnceLock::new();
    static AUDIT_FIELD: OnceLock<Regex> = OnceLock::new();
    let audit_crate = pattern(&AUDIT_CRATE, r"^Crate:\s+([A-Za-z0-9_-]+)\s*$");
    let audit_field = pattern(&AUDIT_FIELD, r"^(Version|Title):\s+(.*)$");

    let mut out: Vec<Advisory> = Vec::new();
    let mut now: Option<Advisory> = None;
    let push = |a: Option<Advisory>, out: &mut Vec<Advisory>| {
        if let Some(a) = a
            && !a.id.is_empty()
            && !a.krate.is_empty()
            && !out.iter().any(|x| x.id == a.id && x.krate == a.krate)
        {
            out.push(a);
        }
    };
    for raw in log.lines() {
        let line = clean(raw);
        if let Some(c) = head.captures(&line) {
            push(now.take(), &mut out);
            now = Some(Advisory {
                id: String::new(),
                krate: String::new(),
                found: String::new(),
                title: c[1].trim().to_string(),
                patched: Vec::new(),
            });
            continue;
        }
        if let Some(c) = audit_crate.captures(&line) {
            push(now.take(), &mut out);
            now = Some(Advisory {
                id: String::new(),
                krate: c[1].to_string(),
                found: String::new(),
                title: String::new(),
                patched: Vec::new(),
            });
            continue;
        }
        let Some(a) = now.as_mut() else { continue };
        if let Some(c) = audit_field.captures(&line) {
            match &c[1] {
                "Version" => a.found = c[2].trim().to_string(),
                _ => a.title = c[2].trim().to_string(),
            }
        } else if a.krate.is_empty()
            && let Some(c) = krate.captures(&line)
        {
            a.krate = c[1].to_string();
            a.found = c[2].to_string();
        } else if let Some(c) = id.captures(&line) {
            a.id = c[1].to_string();
        } else if let Some(c) = solution.captures(&line) {
            a.patched = patched(&c[1]);
        }
    }
    push(now, &mut out);
    out
}

/// The requirements of a `Solution:` line: `Upgrade to >=1.0.157 (try ...)`
/// or `Upgrade to ^0.9.3 OR >=0.10.2`. Another text gives no requirement.
fn patched(solution: &str) -> Vec<String> {
    let Some(rest) = solution.trim().strip_prefix("Upgrade to ") else {
        return Vec::new();
    };
    let rest = rest.split(" (try").next().unwrap_or(rest);
    rest.split(" OR ")
        .map(|r| r.trim().to_string())
        .filter(|r| !r.is_empty())
        .collect()
}

/// The numbers of a version or of a part of one (`1`, `1.2`, `1.2.3`), and
/// whether it is a release (`1.2.3-rc.1` is not).
fn numbers(text: &str) -> Option<(Vec<u64>, bool)> {
    let text = text.trim().trim_start_matches('v');
    let text = text.split('+').next().unwrap_or(text);
    let (core, release) = match text.split_once('-') {
        Some((core, _)) => (core, false),
        None => (text, true),
    };
    let parts: Option<Vec<u64>> = core
        .split('.')
        .filter(|p| !matches!(*p, "*" | "x" | "X"))
        .map(|p| p.parse::<u64>().ok())
        .collect();
    let parts = parts?;
    if parts.is_empty() || parts.len() > 3 {
        return None;
    }
    Some((parts, release))
}

/// Does `version` meet one comparator (`>=1.0.157`, `^0.9.3`, `~1.2`, `<2`)?
/// `None` when the comparator or the version has another form.
fn meets(version: &str, comparator: &str) -> Option<bool> {
    let comparator = comparator.trim();
    let (op, rest) = ["<=", ">=", "<", ">", "=", "^", "~"]
        .iter()
        .find_map(|op| comparator.strip_prefix(op).map(|rest| (*op, rest)))
        .unwrap_or(("^", comparator));
    let (want, want_release) = numbers(rest)?;
    let (have, have_release) = numbers(version)?;
    if have.len() != 3 {
        return None;
    }
    // A pre-release is lower than its release: the fourth number says so.
    let rank = |parts: &[u64], release: bool| {
        let mut full = parts.to_vec();
        full.resize(3, 0);
        full.push(u64::from(release));
        full
    };
    let have_full = rank(&have, have_release);
    let want_full = rank(&want, want_release);
    // A part version (`1.2`) compares with the same number of parts.
    let n = want.len();
    let (left, right) = if n == 3 {
        (have_full.clone(), want_full.clone())
    } else {
        (have[..n].to_vec(), want.clone())
    };
    Some(match op {
        "<=" => left <= right,
        ">=" => left >= right,
        "<" => left < right,
        ">" => left > right,
        "=" => left == right,
        "~" => {
            let same = if n == 1 { 1 } else { 2 };
            have[..same] == want_full[..same] && have_full >= want_full
        }
        _ => {
            // Caret: the first number that is not 0 stays the same.
            let same = match want.iter().position(|p| *p != 0) {
                Some(at) => at + 1,
                None => n,
            };
            have[..same] == want_full[..same] && have_full >= want_full
        }
    })
}

/// Is `version` fixed? `patched` holds the requirements of the advisory; one
/// requirement is a list of comparators with commas. `None` when a
/// requirement cannot be read: a person must check.
pub fn fixed(version: &str, patched: &[String]) -> Option<bool> {
    let mut unread = false;
    for requirement in patched {
        let all: Option<Vec<bool>> = requirement.split(',').map(|c| meets(version, c)).collect();
        match all {
            Some(all) if all.iter().all(|ok| *ok) => return Some(true),
            Some(_) => {}
            None => unread = true,
        }
    }
    if unread { None } else { Some(false) }
}

/// Every version of `krate` in a `Cargo.lock`. `Err` when the text is not a
/// lock file.
pub fn lock_versions(lock: &str, krate: &str) -> Result<Vec<String>, String> {
    let table: toml::Table = lock.parse().map_err(|_| "not valid TOML".to_string())?;
    let packages = table
        .get("package")
        .and_then(|p| p.as_array())
        .map(Vec::as_slice)
        .unwrap_or_default();
    Ok(packages
        .iter()
        .filter(|p| p.get("name").and_then(|n| n.as_str()) == Some(krate))
        .filter_map(|p| p.get("version").and_then(|v| v.as_str()))
        .map(str::to_string)
        .collect())
}

/// One version of the crate in one lock file.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Hold {
    pub lock: String,
    pub version: String,
    /// `true` affected, `false` fixed, `None` the fixed range was not read.
    pub affected: Option<bool>,
}

/// One repository under one advisory.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct RepoLine {
    pub repo: String,
    /// `affected`, `check` (a range or a lock file was not read),
    /// `not-affected` or `unknown` (the repository was not read).
    pub state: String,
    pub holds: Vec<Hold>,
    /// The open issues that name the advisory id.
    pub issues: Vec<u64>,
    /// How many lock files were read.
    pub locks: usize,
    /// The call that failed, or the lock file that is not a lock file.
    pub unknown: Option<String>,
}

/// Where an audit failed on the advisory.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Seen {
    pub repo: String,
    pub run: u64,
    pub job: u64,
    pub version: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Section {
    pub id: String,
    pub krate: String,
    pub title: String,
    pub patched: Vec<String>,
    pub seen: Vec<Seen>,
    pub repos: Vec<RepoLine>,
}

/// The audit state of one repository.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct AuditLine {
    pub repo: String,
    /// `advisory` (a failed job names an advisory), `red` (failed jobs with
    /// no advisory), `clean`, `no-run` or `unknown`.
    pub state: String,
    pub detail: String,
}

#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Report {
    pub summary: String,
    pub advisories: Vec<Section>,
    pub audits: Vec<AuditLine>,
}

/// The audit line of each repository and the advisories of the failed logs,
/// each with the places it was seen.
pub fn sections(
    audits: &[(String, Result<AuditRead, ReadError>)],
) -> (Vec<AuditLine>, Vec<Section>) {
    let mut lines = Vec::new();
    let mut found: Vec<Section> = Vec::new();
    for (repo, read) in audits {
        let read = match read {
            Ok(read) => read,
            Err(call) => {
                lines.push(AuditLine {
                    repo: repo.clone(),
                    state: "unknown".to_string(),
                    detail: format!("cannot read {call}"),
                });
                continue;
            }
        };
        let mut named: Vec<String> = Vec::new();
        for failed in &read.failed {
            let advisories = parse_log(&failed.log);
            for a in &advisories {
                let seen = Seen {
                    repo: repo.clone(),
                    run: failed.run,
                    job: failed.job,
                    version: a.found.clone(),
                };
                match found
                    .iter_mut()
                    .find(|s| s.id == a.id && s.krate == a.krate)
                {
                    // Two jobs of one repository can name one advisory.
                    Some(s) if s.seen.iter().any(|x| x.repo == *repo) => {}
                    Some(s) => s.seen.push(seen),
                    None => found.push(Section {
                        id: a.id.clone(),
                        krate: a.krate.clone(),
                        title: a.title.clone(),
                        patched: a.patched.clone(),
                        seen: vec![seen],
                        repos: Vec::new(),
                    }),
                }
            }
            if !advisories.is_empty() {
                let ids: Vec<&str> = advisories.iter().map(|a| a.id.as_str()).collect();
                named.push(format!(
                    "run {}, job {} `{}`: {}",
                    failed.run,
                    failed.job,
                    failed.name,
                    ids.join(", ")
                ));
            }
        }
        let (state, detail) = if !named.is_empty() {
            ("advisory", named.join("; "))
        } else if !read.failed.is_empty() {
            (
                "red",
                format!(
                    "{} failed job(s), no advisory id in the logs",
                    read.failed.len()
                ),
            )
        } else if read.workflows == 0 {
            (
                "no-run",
                "no push or schedule run on the default branch".to_string(),
            )
        } else {
            (
                "clean",
                format!(
                    "no failed job in the newest run of {} workflow(s)",
                    read.workflows
                ),
            )
        };
        lines.push(AuditLine {
            repo: repo.clone(),
            state: state.to_string(),
            detail,
        });
    }
    (lines, found)
}

/// The line of one repository under one advisory.
fn repo_line(section: &Section, repo: &str, read: &Result<Holdings, ReadError>) -> RepoLine {
    let mut line = RepoLine {
        repo: repo.to_string(),
        state: "unknown".to_string(),
        holds: Vec::new(),
        issues: Vec::new(),
        locks: 0,
        unknown: None,
    };
    let holdings = match read {
        Ok(holdings) => holdings,
        Err(call) => {
            line.unknown = Some(format!("cannot read {call}"));
            return line;
        }
    };
    let id = section.id.to_lowercase();
    line.issues = holdings
        .issues
        .iter()
        .filter(|i| i.title.to_lowercase().contains(&id) || i.body.to_lowercase().contains(&id))
        .map(|i| i.number)
        .collect();
    line.locks = holdings.locks.len();
    for lock in &holdings.locks {
        match lock_versions(&lock.text, &section.krate) {
            Ok(versions) => line.holds.extend(versions.into_iter().map(|version| Hold {
                lock: lock.path.clone(),
                affected: fixed(&version, &section.patched).map(|ok| !ok),
                version,
            })),
            Err(why) => line.unknown = Some(format!("{}: {why}", lock.path)),
        }
    }
    line.state = if line.holds.iter().any(|h| h.affected == Some(true)) {
        "affected"
    } else if line.unknown.is_some() || line.holds.iter().any(|h| h.affected.is_none()) {
        "check"
    } else {
        "not-affected"
    }
    .to_string();
    line
}

/// The full report. `holdings` has one entry for each repository, in order.
pub fn report(
    audits: &[(String, Result<AuditRead, ReadError>)],
    holdings: &[(String, Result<Holdings, ReadError>)],
) -> Report {
    let (lines, mut found) = sections(audits);
    for section in &mut found {
        section.repos = holdings
            .iter()
            .map(|(repo, read)| repo_line(section, repo, read))
            .collect();
    }
    let summary = summarize(&lines, &found);
    Report {
        summary,
        advisories: found,
        audits: lines,
    }
}

fn summarize(audits: &[AuditLine], found: &[Section]) -> String {
    let unknown = audits.iter().filter(|a| a.state == "unknown").count();
    let tail = if unknown > 0 {
        format!(" Audit not read: {unknown}.")
    } else {
        String::new()
    };
    if found.is_empty() {
        return format!("No failed dependency audit names an advisory.{tail}");
    }
    let ids: Vec<&str> = found.iter().map(|s| s.id.as_str()).collect();
    let lines = || found.iter().flat_map(|s| s.repos.iter());
    let open = lines()
        .filter(|l| l.state == "affected" && l.issues.is_empty())
        .count();
    let tracked = lines()
        .filter(|l| l.state == "affected" && !l.issues.is_empty())
        .count();
    let check = lines()
        .filter(|l| matches!(l.state.as_str(), "check" | "unknown"))
        .count();
    format!(
        "Advisories: {} ({}). Affected with no open issue: {open}. Affected with an open issue: {tracked}. To check by hand: {check}.{tail}",
        found.len(),
        ids.join(", ")
    )
}

impl Report {
    /// True when a repository, an audit or a lock file could not be read.
    pub fn has_unknown(&self) -> bool {
        self.audits.iter().any(|a| a.state == "unknown")
            || self
                .advisories
                .iter()
                .flat_map(|s| s.repos.iter())
                .any(|l| l.unknown.is_some())
    }

    pub fn markdown(&self) -> String {
        let mut out = format!("{}\n\n", self.summary);
        for s in &self.advisories {
            let range = if s.patched.is_empty() {
                "no fixed version".to_string()
            } else {
                format!("fixed in {}", s.patched.join(" OR "))
            };
            out.push_str(&format!("## {}: {}, {range}\n\n", s.id, s.krate));
            if !s.title.is_empty() {
                out.push_str(&format!("{}\n", s.title));
            }
            for seen in &s.seen {
                out.push_str(&format!(
                    "Seen in {}: run {}, job {} ({} {})\n",
                    seen.repo, seen.run, seen.job, s.krate, seen.version
                ));
            }
            out.push('\n');
            for line in &s.repos {
                out.push_str(&line_text(s, line));
            }
            out.push('\n');
        }
        out.push_str("## Audits\n\n");
        for a in &self.audits {
            out.push_str(&format!("- {}: {} ({})\n", a.repo, a.state, a.detail));
        }
        out
    }

    pub fn json(&self) -> String {
        serde_json::to_string_pretty(self).expect("a report is valid JSON")
    }
}

/// One Markdown line. A box (`- [ ]`) marks what the desk must act on: an
/// affected repository with no issue, or a thing to check by hand.
fn line_text(section: &Section, line: &RepoLine) -> String {
    let holds = |want: fn(&Hold) -> bool| -> String {
        let mut shown: Vec<String> = Vec::new();
        for h in line.holds.iter().filter(|h| want(h)) {
            let text = format!("{} holds {} {}", h.lock, section.krate, h.version);
            if !shown.contains(&text) {
                shown.push(text);
            }
        }
        shown.join(", ")
    };
    let issue = if line.issues.is_empty() {
        format!("no open issue names {}", section.id)
    } else {
        let numbers: Vec<String> = line.issues.iter().map(|n| format!("#{n}")).collect();
        format!("open issue {}", numbers.join(", "))
    };
    let note = match &line.unknown {
        Some(why) => format!("; {why}"),
        None => String::new(),
    };
    match line.state.as_str() {
        "affected" => {
            let mark = if line.issues.is_empty() { "- [ ]" } else { "-" };
            format!(
                "{mark} {}: affected, {}; {issue}{note}\n",
                line.repo,
                holds(|h| h.affected == Some(true))
            )
        }
        "check" => {
            let unread = holds(|h| h.affected.is_none());
            let what = if unread.is_empty() {
                "a lock file was not read".to_string()
            } else {
                format!("the fixed range was not read, {unread}")
            };
            format!(
                "- [ ] {}: check by hand, {what}; {issue}{note}\n",
                line.repo
            )
        }
        "not-affected" => {
            let what = if line.holds.is_empty() {
                format!("no {} in {} lock file(s)", section.krate, line.locks)
            } else {
                holds(|_| true)
            };
            format!("- {}: not affected, {what}\n", line.repo)
        }
        _ => format!(
            "- [ ] {}: unknown, {}\n",
            line.repo,
            line.unknown.as_deref().unwrap_or("not read")
        ),
    }
}
