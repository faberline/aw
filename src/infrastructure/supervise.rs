//! The source of `aw supervise --check`: GET calls through `gh api` only.

use base64::Engine;
use serde_json::Value;

use crate::domain::desk::facts::{CommentFact, RepoFacts};
use crate::domain::desk::ports::{DeskSource, ReadError};
use crate::domain::supervise::SuperviseSource;
use crate::infrastructure::desk::{Api, GhDesk};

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

    fn was_unlabeled(&self, repo: &str, number: u64, label: &str) -> Result<bool, ReadError> {
        let rows = self.list(&format!("repos/{repo}/issues/{number}/events"))?;
        Ok(rows.iter().any(|e| {
            e["event"].as_str() == Some("unlabeled") && e["label"]["name"].as_str() == Some(label)
        }))
    }

    fn core_pins(&self, repo: &str, core: &str) -> Result<Vec<String>, ReadError> {
        let path = format!("repos/{repo}/contents/Cargo.toml");
        let file = match self.json(&path) {
            Ok(file) => file,
            // A repository with no root manifest pins nothing.
            Err(e) if e.contains("HTTP 404") => return Ok(Vec::new()),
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
        manifest_core_pins(&text, core).map_err(|e| format!("gh api {path}: {e}"))
    }
}

/// The repository `owner/name` in `github.com[:/]<owner>/<name>[.git][/]`.
fn github_repo(git: &str) -> Option<&str> {
    let rest = &git[git.find("github.com")? + "github.com".len()..];
    let rest = rest.strip_prefix([':', '/'])?.trim_end_matches('/');
    Some(rest.strip_suffix(".git").unwrap_or(rest))
}

/// Each tag that a manifest pins for a dependency with the git source `core`
/// (`owner/name`), each tag one time, sorted. A dependency of `core` by
/// branch, by rev or with no tag is a CR1 finding and is not listed.
pub fn manifest_core_pins(text: &str, core: &str) -> Result<Vec<String>, String> {
    fn walk(value: &Value, core: &str, out: &mut Vec<String>) {
        let Value::Object(table) = value else {
            return;
        };
        let git = table.get("git").and_then(Value::as_str);
        if git.and_then(github_repo) == Some(core) {
            if let Some(tag) = table.get("tag").and_then(Value::as_str) {
                out.push(tag.to_string());
            }
            return;
        }
        for child in table.values() {
            walk(child, core, out);
        }
    }
    let doc: toml::Table = text.parse().map_err(|_| "not TOML".to_string())?;
    let doc = serde_json::to_value(doc).map_err(|_| "not TOML".to_string())?;
    let mut out = Vec::new();
    walk(&doc, core, &mut out);
    out.sort();
    out.dedup();
    Ok(out)
}
