//! The source of `aw supervise --check`: GET calls through `gh api` only.

use base64::Engine;
use serde_json::Value;

use crate::domain::desk::facts::{CommentFact, RepoFacts};
use crate::domain::desk::ports::{DeskSource, ReadError};
use crate::domain::standards::repo::OldPin;
use crate::domain::supervise::SuperviseSource;
use crate::domain::supervise::core_pin::Pins;
use crate::infrastructure::desk::{Api, GhDesk};
use crate::infrastructure::standards::old_pins;

impl<A: Api> SuperviseSource for GhDesk<A> {
    fn facts(&self, repo: &str) -> Result<RepoFacts, ReadError> {
        DeskSource::facts(self, repo)
    }

    fn running(&self, repo: &str) -> Result<Vec<String>, ReadError> {
        let mut ids = Vec::new();
        for status in ["queued", "in_progress"] {
            for run in self.rows(&format!("repos/{repo}/actions/runs?status={status}"))? {
                ids.push(run["id"].as_u64().unwrap_or(0).to_string());
            }
        }
        Ok(ids)
    }

    fn board(&self, board_repo: &str, title: &str) -> Result<Option<String>, ReadError> {
        let rows = self.rows(&format!(
            "repos/{board_repo}/issues?state=open&labels=status"
        ))?;
        Ok(rows
            .iter()
            .find(|r| r["title"].as_str() == Some(title))
            .map(|r| r["body"].as_str().unwrap_or("").to_string()))
    }

    fn comments(&self, repo: &str, number: u64) -> Result<Vec<CommentFact>, ReadError> {
        self.issue_comments(repo, number)
    }

    fn issue_is_open(&self, repo: &str, number: u64) -> Result<bool, ReadError> {
        let issue = self.json(&format!("repos/{repo}/issues/{number}"))?;
        Ok(issue["state"].as_str() == Some("open"))
    }

    fn tags(&self, repo: &str) -> Result<Vec<String>, ReadError> {
        let rows = self.list(&format!("repos/{repo}/tags"))?;
        Ok(rows
            .iter()
            .filter_map(|r| r["name"].as_str().map(str::to_string))
            .collect())
    }

    fn tag_date(&self, repo: &str, tag: &str) -> Result<String, ReadError> {
        let path = format!("repos/{repo}/commits/{tag}");
        self.json(&path)?["commit"]["committer"]["date"]
            .as_str()
            .map(str::to_string)
            .ok_or_else(|| format!("gh api {path}: no committer date"))
    }

    fn newest_issues(&self, repo: &str) -> Result<Vec<(u64, String)>, ReadError> {
        let path =
            format!("repos/{repo}/issues?state=open&sort=created&direction=desc&per_page=100");
        let rows = self.json(&path)?;
        let rows = rows
            .as_array()
            .ok_or_else(|| format!("gh api {path}: not a list"))?;
        Ok(rows
            .iter()
            .filter_map(|r| {
                let at = r["created_at"].as_str()?;
                Some((r["number"].as_u64()?, at.to_string()))
            })
            .collect())
    }

    fn was_unlabeled(&self, repo: &str, number: u64, label: &str) -> Result<bool, ReadError> {
        let rows = self.list(&format!("repos/{repo}/issues/{number}/events"))?;
        Ok(rows.iter().any(|e| {
            e["event"].as_str() == Some("unlabeled") && e["label"]["name"].as_str() == Some(label)
        }))
    }

    fn core_pins(&self, repo: &str, core: &str) -> Result<Pins, ReadError> {
        let manifests = manifests(self, repo)?;
        let read = |on_purpose: &[OldPin]| {
            let mut all = Pins::default();
            for (path, text) in &manifests {
                let pins = manifest_core_pins(text, core, on_purpose)
                    .map_err(|e| format!("gh api {path}: {e}"))?;
                all.tags.extend(pins.tags);
                all.ignored.extend(pins.ignored);
            }
            for list in [&mut all.tags, &mut all.ignored] {
                list.sort();
                list.dedup();
            }
            Ok::<Pins, ReadError>(all)
        };
        let pins = read(&[])?;
        // Only a repository with a pin needs its `aw.toml`.
        if pins.tags.is_empty() {
            return Ok(pins);
        }
        let Some((config, text)) = file(self, repo, "aw.toml")? else {
            return Ok(pins);
        };
        let doc: toml::Table = text
            .parse()
            .map_err(|_| format!("gh api {config}: not TOML"))?;
        read(&old_pins(&doc))
    }

    fn manifest_version(&self, repo: &str) -> Result<Option<String>, ReadError> {
        let Some((path, text)) = file(self, repo, "Cargo.toml")? else {
            return Ok(None);
        };
        root_version(&text).map_err(|e| format!("gh api {path}: {e}"))
    }

    fn untagged_release_on(&self, repo: &str) -> Result<bool, ReadError> {
        let Some((path, text)) = file(self, repo, "aw.toml")? else {
            return Ok(true);
        };
        let doc: toml::Table = text
            .parse()
            .map_err(|_| format!("gh api {path}: not TOML"))?;
        match doc.get("supervise").and_then(|s| s.get("untagged_release")) {
            None => Ok(true),
            Some(value) => value.as_bool().ok_or_else(|| {
                format!("gh api {path}: supervise.untagged_release is not true or false")
            }),
        }
    }

    fn newest_ci_green(&self, repo: &str) -> Result<bool, ReadError> {
        let path = format!("repos/{repo}/commits?per_page=1");
        let commits = self.json(&path)?;
        let sha = commits[0]["sha"]
            .as_str()
            .ok_or_else(|| format!("gh api {path}: no commit"))?;
        let path = format!("repos/{repo}/actions/workflows/ci.yml/runs?head_sha={sha}&per_page=1");
        let runs = match self.json(&path) {
            Ok(runs) => runs,
            Err(e) if e.contains("HTTP 404") => return Ok(false),
            Err(e) => return Err(e),
        };
        let run = &runs["workflow_runs"][0];
        Ok(run["status"].as_str() == Some("completed")
            && run["conclusion"].as_str() == Some("success"))
    }

    fn decisions(&self, board_repo: &str) -> Result<Vec<(String, String)>, ReadError> {
        let rows = self.rows(&format!(
            "repos/{board_repo}/issues?state=all&labels=decision"
        ))?;
        let text = |r: &Value, key: &str| r[key].as_str().unwrap_or("").to_string();
        Ok(rows
            .iter()
            .map(|r| (text(r, "title"), text(r, "body")))
            .collect())
    }
}

/// The manifests that can pin `core`: the root `Cargo.toml`, or, in a
/// repository with no root manifest, each `Cargo.toml` of the tree of the
/// default branch. A repository with no manifest pins nothing.
fn manifests<A: Api>(desk: &GhDesk<A>, repo: &str) -> Result<Vec<(String, String)>, ReadError> {
    if let Some(root) = file(desk, repo, "Cargo.toml")? {
        return Ok(vec![root]);
    }
    let path = format!("repos/{repo}/git/trees/HEAD?recursive=1");
    let tree = match desk.json(&path) {
        Ok(tree) => tree,
        Err(e) if e.contains("HTTP 404") => return Ok(Vec::new()),
        Err(e) => return Err(e),
    };
    // A cut list can hide a manifest: the pin is then not known.
    if tree["truncated"].as_bool() == Some(true) {
        return Err(format!("gh api {path}: the tree is truncated"));
    }
    let mut found = Vec::new();
    for entry in tree["tree"].as_array().into_iter().flatten() {
        let name = entry["path"].as_str().unwrap_or("");
        if entry["type"].as_str() == Some("blob") && name.ends_with("/Cargo.toml") {
            found.extend(file(desk, repo, name)?);
        }
    }
    Ok(found)
}

/// A file of the default branch of `repo`: the API path and the
/// text. `None` when there is no such file.
fn file<A: Api>(
    desk: &GhDesk<A>,
    repo: &str,
    name: &str,
) -> Result<Option<(String, String)>, ReadError> {
    let path = format!("repos/{repo}/contents/{name}");
    let file = match desk.json(&path) {
        Ok(file) => file,
        Err(e) if e.contains("HTTP 404") => return Ok(None),
        Err(e) => return Err(e),
    };
    let packed: String = file["content"]
        .as_str()
        .unwrap_or("")
        .split_whitespace()
        .collect();
    let bytes = base64::engine::general_purpose::STANDARD
        .decode(packed)
        .map_err(|_| format!("gh api {path}: content is not base64"))?;
    let text =
        String::from_utf8(bytes).map_err(|_| format!("gh api {path}: content is not UTF-8"))?;
    Ok(Some((path, text)))
}

/// The version of a root manifest: `[package]`, else `[workspace.package]`.
pub fn root_version(text: &str) -> Result<Option<String>, String> {
    let doc: toml::Table = text.parse().map_err(|_| "not TOML".to_string())?;
    let of = |table: Option<&toml::Value>| {
        table
            .and_then(|t| t.get("version"))
            .and_then(toml::Value::as_str)
            .map(str::to_string)
    };
    let workspace = doc.get("workspace").and_then(|w| w.get("package"));
    Ok(of(doc.get("package")).or_else(|| of(workspace)))
}

/// The repository `owner/name` in `github.com[:/]<owner>/<name>[.git][/]`.
fn github_repo(git: &str) -> Option<&str> {
    let rest = &git[git.find("github.com")? + "github.com".len()..];
    let rest = rest.strip_prefix([':', '/'])?.trim_end_matches('/');
    Some(rest.strip_suffix(".git").unwrap_or(rest))
}

/// Each tag that a manifest pins for a dependency with the git source `core`
/// (`owner/name`), each tag one time, sorted. A dependency of `core` by
/// branch, by rev or with no tag is a CR1 finding and is not listed. The tag
/// of a dependency that a valid entry of `on_purpose` names goes to
/// `Pins::ignored`.
pub fn manifest_core_pins(text: &str, core: &str, on_purpose: &[OldPin]) -> Result<Pins, String> {
    fn walk(name: &str, value: &Value, core: &str, on_purpose: &[OldPin], out: &mut Pins) {
        let Value::Object(table) = value else {
            return;
        };
        let git = table.get("git").and_then(Value::as_str);
        if git.and_then(github_repo) == Some(core) {
            if let Some(tag) = table.get("tag").and_then(Value::as_str) {
                let named = on_purpose.iter().any(|p| p.valid() && p.name == name);
                let list = if named {
                    &mut out.ignored
                } else {
                    &mut out.tags
                };
                list.push(tag.to_string());
            }
            return;
        }
        for (key, child) in table {
            walk(key, child, core, on_purpose, out);
        }
    }
    let doc: toml::Table = text.parse().map_err(|_| "not TOML".to_string())?;
    let doc = serde_json::to_value(doc).map_err(|_| "not TOML".to_string())?;
    let mut out = Pins::default();
    walk("", &doc, core, on_purpose, &mut out);
    for list in [&mut out.tags, &mut out.ignored] {
        list.sort();
        list.dedup();
    }
    Ok(out)
}
