//! Adapters for the core-reuse check: tracked files and tags of local
//! checkouts.

use std::collections::BTreeSet;
use std::io::ErrorKind;
use std::path::{Path, PathBuf};

use toml::{Table, Value};

use crate::domain::standards::core_reuse::{CoreRelease, release_version};
use crate::domain::standards::ports::{CoreSource, RepoFiles};
use crate::domain::standards::repo::{BuildScript, Dep, Exception, Manifest, OldPin, Workspace};
use crate::domain::work::ports::{PortError, PortResult};
use crate::infrastructure::work::process::run;

/// Folders whose files the check never reads.
const SKIP_PARTS: [&str; 4] = ["vendor", "fixtures", "testdata", "target"];
const DEP_TABLES: [&str; 3] = ["dependencies", "dev-dependencies", "build-dependencies"];

/// A git checkout on this machine.
pub struct LocalRepo {
    dir: PathBuf,
}

impl LocalRepo {
    pub fn new(dir: impl Into<PathBuf>) -> Self {
        LocalRepo { dir: dir.into() }
    }

    /// Tracked files named exactly `name`, outside the skipped folders.
    fn tracked(&self, name: &str) -> PortResult<Vec<String>> {
        let dir = self.dir.to_string_lossy();
        let out = run("git", &["-C", &dir, "ls-files", "-z"], None)?;
        let mut paths: Vec<String> = out
            .split('\0')
            .filter(|p| !p.is_empty())
            .filter(|p| p.rsplit('/').next() == Some(name))
            .filter(|p| !p.split('/').any(|part| SKIP_PARTS.contains(&part)))
            .filter(|p| self.dir.join(p).is_file())
            .map(str::to_string)
            .collect();
        paths.sort();
        Ok(paths)
    }

    fn read(&self, rel: &str) -> PortResult<String> {
        let full = self.dir.join(rel);
        std::fs::read_to_string(&full)
            .map_err(|e| PortError(format!("could not read {}: {e}", full.display())))
    }

    /// `aw.toml`; an empty table when there is no file.
    fn config(&self) -> PortResult<Table> {
        match std::fs::read_to_string(self.dir.join("aw.toml")) {
            Ok(text) => parse("aw.toml", &text),
            Err(e) if e.kind() == ErrorKind::NotFound => Ok(Table::new()),
            Err(e) => Err(PortError(format!("could not read aw.toml: {e}"))),
        }
    }
}

/// `[standards.core_reuse] intentional_old_pins` of a parsed `aw.toml`. A
/// field that is missing is empty, so CR0 can name the entry.
pub fn old_pins(doc: &Table) -> Vec<OldPin> {
    let entries = doc
        .get("standards")
        .and_then(|s| s.get("core_reuse"))
        .and_then(|c| c.get("intentional_old_pins"))
        .and_then(Value::as_array);
    entries
        .into_iter()
        .flatten()
        .map(|e| {
            let field = |key: &str| e.get(key).and_then(Value::as_str).unwrap_or("").to_string();
            OldPin {
                name: field("name"),
                reason: field("reason"),
            }
        })
        .collect()
}

fn parse(rel: &str, text: &str) -> PortResult<Table> {
    text.parse::<Table>()
        .map_err(|e| PortError(format!("could not parse {rel}: {e}")))
}

fn strings(value: Option<&Value>) -> Vec<String> {
    value
        .and_then(Value::as_array)
        .into_iter()
        .flatten()
        .filter_map(|v| v.as_str().map(str::to_string))
        .collect()
}

fn deps_of(manifest: &str, table_name: &str, entries: Option<&Value>, out: &mut Vec<Dep>) {
    for (name, spec) in entries.and_then(Value::as_table).into_iter().flatten() {
        let field = |key: &str| spec.get(key).and_then(Value::as_str).map(str::to_string);
        out.push(Dep {
            manifest: manifest.into(),
            table: table_name.into(),
            name: name.clone(),
            package: field("package").unwrap_or_else(|| name.clone()),
            git: field("git"),
            tag: field("tag"),
            branch: spec.get("branch").is_some(),
            rev: spec.get("rev").is_some(),
            path: field("path"),
            workspace: spec.get("workspace").and_then(Value::as_bool) == Some(true),
        });
    }
}

/// Every dependency table of a manifest, including `target.*` ones and
/// `[workspace.dependencies]`.
fn deps(rel: &str, doc: &Table) -> Vec<Dep> {
    let mut out = Vec::new();
    for name in DEP_TABLES {
        deps_of(rel, name, doc.get(name), &mut out);
    }
    for (target, body) in doc
        .get("target")
        .and_then(Value::as_table)
        .into_iter()
        .flatten()
    {
        for name in DEP_TABLES {
            deps_of(
                rel,
                &format!("target.{target}.{name}"),
                body.get(name),
                &mut out,
            );
        }
    }
    let workspace = doc.get("workspace");
    deps_of(
        rel,
        "workspace.dependencies",
        workspace.and_then(|w| w.get("dependencies")),
        &mut out,
    );
    out
}

impl RepoFiles for LocalRepo {
    fn manifests(&self) -> PortResult<Vec<Manifest>> {
        self.tracked("Cargo.toml")?
            .into_iter()
            .map(|rel| {
                let doc = parse(&rel, &self.read(&rel)?)?;
                let folder = rel.rsplit_once('/').map_or("", |(dir, _)| dir);
                Ok(Manifest {
                    package: doc.contains_key("package"),
                    bin: doc
                        .get("bin")
                        .is_some_and(|b| b.as_array().is_some_and(|a| !a.is_empty())),
                    main_rs: self.dir.join(folder).join("src/main.rs").is_file(),
                    workspace: doc.get("workspace").map(|w| Workspace {
                        members: strings(w.get("members")),
                        exclude: strings(w.get("exclude")),
                    }),
                    deps: deps(&rel, &doc),
                    path: rel,
                })
            })
            .collect()
    }

    fn build_scripts(&self) -> PortResult<Vec<BuildScript>> {
        Ok(self
            .tracked("build.rs")?
            .into_iter()
            .map(|path| {
                let text = std::fs::read(self.dir.join(&path)).unwrap_or_default();
                let text = String::from_utf8_lossy(&text);
                BuildScript {
                    stamps_git_sha: stamps_git_sha(&text),
                    path,
                }
            })
            .collect())
    }

    fn exceptions(&self) -> PortResult<Vec<Exception>> {
        let doc = self.config()?;
        let entries = doc
            .get("standards")
            .and_then(|s| s.get("core_reuse"))
            .and_then(|c| c.get("exception"))
            .and_then(Value::as_array);
        Ok(entries
            .into_iter()
            .flatten()
            .map(|e| {
                let field = |key: &str| e.get(key).and_then(Value::as_str).map(str::to_string);
                Exception {
                    check: field("check").unwrap_or_default(),
                    reason: field("reason").unwrap_or_default(),
                    path: field("path"),
                }
            })
            .collect())
    }

    fn old_pins(&self) -> PortResult<Vec<OldPin>> {
        Ok(old_pins(&self.config()?))
    }
}

/// True when the script prints `cargo:rustc-env=<NAME>GIT_SHA`, where the
/// name is capital letters, digits and underscores.
fn stamps_git_sha(text: &str) -> bool {
    text.match_indices("cargo:rustc-env=").any(|(at, key)| {
        let rest = &text[at + key.len()..];
        let name: &str = rest
            .split(|c: char| !(c.is_ascii_uppercase() || c.is_ascii_digit() || c == '_'))
            .next()
            .unwrap_or_default();
        name.ends_with("GIT_SHA")
    })
}

/// A local `faberline/core` checkout.
pub struct LocalCore {
    dir: PathBuf,
}

impl LocalCore {
    pub fn new(dir: impl Into<PathBuf>) -> Self {
        LocalCore { dir: dir.into() }
    }
}

impl LocalCore {
    /// The package names under `crates/` at `tag`, read from the git tree.
    /// A clone made with `--no-checkout` has no working tree (aw#590: the
    /// check printed `0 crates`); its trees and commits are still there.
    fn crates_at(&self, dir: &str, tag: &str) -> BTreeSet<String> {
        let args = ["-C", dir, "ls-tree", "-r", "--name-only", tag, "crates"];
        let files = run("git", &args, None).unwrap_or_default();
        let manifests = files.lines().filter(|p| p.matches('/').count() == 2);
        manifests
            .filter(|p| p.ends_with("/Cargo.toml"))
            .filter_map(|p| {
                let text = run("git", &["-C", dir, "show", &format!("{tag}:{p}")], None).ok()?;
                let doc = parse(p, &text).ok()?;
                let name = doc.get("package")?.get("name")?.as_str()?;
                Some(name.to_string())
            })
            .collect()
    }
}

impl CoreSource for LocalCore {
    fn release(&self) -> PortResult<CoreRelease> {
        let dir = self.dir.to_string_lossy();
        let tags = run("git", &["-C", &dir, "tag", "--list", "v*"], None)?;
        // A release candidate (`-rc.N`) is not a `vX.Y.Z` tag: `version` skips it.
        let mut found: Vec<((u64, u64, u64), &str)> = tags
            .split_whitespace()
            .filter_map(|t| release_version(t).map(|v| (v, t)))
            .collect();
        found.sort();
        let tag = found
            .last()
            .map(|(_, t)| t.to_string())
            .ok_or_else(|| PortError(format!("{}: no vX.Y.Z tag", self.dir.display())))?;
        let previous = found.len().checked_sub(2).map(|i| found[i].1.to_string());
        let released_at = run(
            "git",
            &[
                "-C",
                &dir,
                "log",
                "-1",
                "--format=%ct",
                &format!("{tag}^{{commit}}"),
            ],
            None,
        )
        .ok()
        .and_then(|out| out.trim().parse().ok());
        let read_at = std::time::SystemTime::now()
            .duration_since(std::time::UNIX_EPOCH)
            .map_or(0, |d| d.as_secs() as i64);
        let crates = self.crates_at(&dir, &tag);
        Ok(CoreRelease {
            tag,
            previous,
            released_at,
            read_at,
            crates,
        })
    }
}

/// True when `dir` is a git checkout (has `.git`).
pub fn is_checkout(dir: &Path) -> bool {
    dir.join(".git").exists()
}
