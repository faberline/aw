//! The test environment of a paid workflow against `ci.yml` (supervisor
//! rule G92).
//!
//! A test step of `ci.yml` is a step whose `run:` text calls `cargo test`,
//! `cargo nextest` or `cargo llvm-cov`. A test line is one such call, with
//! its `\` continuation lines joined and its spaces collapsed. The check
//! compares only the test steps of `ci.yml` that have a test line that the
//! paid workflow also runs: the same tests. The environment that such a
//! step needs is:
//!
//! - each env name of the workflow, of its job and of the step itself;
//! - each name that an earlier step of the job writes to `$GITHUB_ENV`;
//! - each `scripts/...` file that an earlier step of the job runs (a setup
//!   or fetch script).
//!
//! The paid workflow provides a name when any of its env maps has it, when
//! any of its steps writes it to `$GITHUB_ENV`, or when any of its `run:`
//! texts assigns it (`NAME=...` or `export NAME=...`). It provides a script
//! when any of its `run:` texts names the same path. The check is a free
//! read of two files: it starts no run.

use std::collections::{BTreeMap, BTreeSet};
use std::sync::LazyLock;

use regex::Regex;
use serde::Serialize;

/// Env names that change only the output of a build, not what a test
/// needs. They are never reported.
pub const COSMETIC: &[&str] = &[
    "CARGO_INCREMENTAL",
    "CARGO_TERM_COLOR",
    "RUST_BACKTRACE",
    "RUST_LOG",
];

/// One step: its own env names and its `run:` text.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct EnvStep {
    pub env: Vec<String>,
    pub run: Option<String>,
}

/// One job: its env names and its steps, in order.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct EnvJob {
    pub env: Vec<String>,
    pub steps: Vec<EnvStep>,
}

/// The parts of one workflow file that the check reads.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct EnvWorkflow {
    pub env: Vec<String>,
    /// Job id to job.
    pub jobs: BTreeMap<String, EnvJob>,
}

/// What a missing item is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Serialize)]
#[serde(rename_all = "lowercase")]
pub enum GapKind {
    /// An env name.
    Env,
    /// A `scripts/...` file that a setup step runs.
    Script,
}

/// One item that a test step of `ci.yml` needs and the paid workflow does
/// not provide.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct Gap {
    pub kind: GapKind,
    pub name: String,
    /// The `ci.yml` jobs whose test steps need it.
    pub ci_jobs: Vec<String>,
}

/// The result of the check.
#[derive(Clone, Debug, PartialEq, Eq, Serialize)]
pub struct PaidEnvReport {
    pub schema: &'static str,
    /// True when no item is missing.
    pub passed: bool,
    /// The test lines of `ci.yml` that the paid workflow also runs. Only
    /// their steps are compared.
    pub matched_tests: Vec<String>,
    /// The test lines of `ci.yml` that the paid workflow does not run. They
    /// are not compared: read them by hand when the paid workflow runs the
    /// same tests in another form.
    pub unmatched_ci_tests: Vec<String>,
    pub missing: Vec<Gap>,
}

static TEST: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"\bcargo\s+(test|nextest|llvm-cov)\b").unwrap());
static GITHUB_ENV: LazyLock<Regex> = LazyLock::new(|| {
    Regex::new(r#"(?m)\b([A-Za-z_][A-Za-z0-9_]*)=[^\n]*>>\s*"?\$\{?GITHUB_ENV\b"#).unwrap()
});
static ASSIGN: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?m)^\s*(?:export\s+)?([A-Za-z_][A-Za-z0-9_]*)=").unwrap());
static SCRIPT: LazyLock<Regex> =
    LazyLock::new(|| Regex::new(r"(?:^|[\s;&|(=])(?:\./)?(scripts/[A-Za-z0-9_./-]+)").unwrap());

/// True when the `run:` text calls the test runner.
pub fn is_test(run: &str) -> bool {
    TEST.is_match(run)
}

/// The test lines of a `run:` text: each line that calls the test runner,
/// with its `\` continuation lines joined and its spaces collapsed.
pub fn test_lines(run: &str) -> Vec<String> {
    let joined = run.replace("\\\r\n", " ").replace("\\\n", " ");
    joined
        .lines()
        .filter(|line| is_test(line))
        .map(|line| line.split_whitespace().collect::<Vec<_>>().join(" "))
        .collect()
}

fn github_env_names(run: &str) -> impl Iterator<Item = String> + '_ {
    GITHUB_ENV.captures_iter(run).map(|c| c[1].to_string())
}

fn scripts(run: &str) -> impl Iterator<Item = String> + '_ {
    SCRIPT
        .captures_iter(run)
        .map(|c| c[1].trim_end_matches('.').to_string())
}

/// Compare the test steps of `ci` with everything that `paid` provides.
pub fn compare(ci: &EnvWorkflow, paid: &EnvWorkflow) -> PaidEnvReport {
    let mut env: BTreeSet<String> = paid.env.iter().cloned().collect();
    let mut runs: Vec<&str> = Vec::new();
    for job in paid.jobs.values() {
        env.extend(job.env.iter().cloned());
        for step in &job.steps {
            env.extend(step.env.iter().cloned());
            if let Some(run) = step.run.as_deref() {
                env.extend(github_env_names(run));
                env.extend(ASSIGN.captures_iter(run).map(|c| c[1].to_string()));
                runs.push(run);
            }
        }
    }
    let provided_scripts: BTreeSet<String> = runs.iter().flat_map(|r| scripts(r)).collect();
    let paid_tests: BTreeSet<String> = runs.iter().flat_map(|r| test_lines(r)).collect();

    let mut needed: BTreeMap<(GapKind, String), BTreeSet<String>> = BTreeMap::new();
    let mut matched = BTreeSet::new();
    let mut unmatched = BTreeSet::new();
    for (id, job) in &ci.jobs {
        let mut env_in_effect: BTreeSet<String> = ci.env.iter().chain(&job.env).cloned().collect();
        let mut setup: BTreeSet<String> = BTreeSet::new();
        for step in &job.steps {
            let run = step.run.as_deref().unwrap_or("");
            if !is_test(run) {
                env_in_effect.extend(github_env_names(run));
                setup.extend(scripts(run));
                continue;
            }
            let lines = test_lines(run);
            let same = lines.iter().any(|l| paid_tests.contains(l));
            for line in lines {
                if paid_tests.contains(&line) {
                    matched.insert(line);
                } else {
                    unmatched.insert(line);
                }
            }
            if !same {
                continue;
            }
            for name in env_in_effect.iter().chain(&step.env) {
                needed
                    .entry((GapKind::Env, name.clone()))
                    .or_default()
                    .insert(id.clone());
            }
            for script in &setup {
                needed
                    .entry((GapKind::Script, script.clone()))
                    .or_default()
                    .insert(id.clone());
            }
        }
    }

    let missing: Vec<Gap> = needed
        .into_iter()
        .filter(|((kind, name), _)| match kind {
            GapKind::Env => !COSMETIC.contains(&name.as_str()) && !env.contains(name),
            GapKind::Script => !provided_scripts.contains(name),
        })
        .map(|((kind, name), jobs)| Gap {
            kind,
            name,
            ci_jobs: jobs.into_iter().collect(),
        })
        .collect();
    PaidEnvReport {
        schema: "paid-env-report/1",
        passed: missing.is_empty(),
        matched_tests: matched.into_iter().collect(),
        unmatched_ci_tests: unmatched.into_iter().collect(),
        missing,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn step(env: &[&str], run: &str) -> EnvStep {
        EnvStep {
            env: env.iter().map(|s| s.to_string()).collect(),
            run: (!run.is_empty()).then(|| run.to_string()),
        }
    }

    fn workflow(env: &[&str], jobs: Vec<(&str, Vec<EnvStep>)>) -> EnvWorkflow {
        EnvWorkflow {
            env: env.iter().map(|s| s.to_string()).collect(),
            jobs: jobs
                .into_iter()
                .map(|(id, steps)| {
                    (
                        id.to_string(),
                        EnvJob {
                            env: Vec::new(),
                            steps,
                        },
                    )
                })
                .collect(),
        }
    }

    fn ci() -> EnvWorkflow {
        workflow(
            &["CARGO_TERM_COLOR", "DATABASE_URL"],
            vec![
                (
                    "test",
                    vec![
                        step(&[], ""),
                        step(
                            &[],
                            "scripts/ci/fetch_previous_tape.sh \"$RUNNER_TEMP/p\"\n\
                             echo \"TAPE_PREVIOUS_BIN=$RUNNER_TEMP/p\" >> \"$GITHUB_ENV\"",
                        ),
                        step(&["PROPTEST_CASES"], "cargo test --locked --workspace"),
                    ],
                ),
                ("lint", vec![step(&["LINT_ONLY"], "cargo clippy")]),
                (
                    "late",
                    vec![
                        step(&[], "cargo nextest run"),
                        step(&[], "echo \"AFTER=1\" >> $GITHUB_ENV"),
                    ],
                ),
            ],
        )
    }

    fn names(report: &PaidEnvReport) -> Vec<(GapKind, &str)> {
        report
            .missing
            .iter()
            .map(|g| (g.kind, g.name.as_str()))
            .collect()
    }

    #[test]
    fn a_paid_workflow_without_the_fetch_step_misses_the_name_and_the_script() {
        let paid = workflow(
            &["DATABASE_URL"],
            vec![(
                "verify",
                vec![step(
                    &[],
                    "cargo  test --locked --workspace\ncargo nextest run",
                )],
            )],
        );
        let report = compare(&ci(), &paid);
        assert!(!report.passed);
        assert_eq!(
            report.matched_tests,
            ["cargo nextest run", "cargo test --locked --workspace"]
        );
        assert!(report.unmatched_ci_tests.is_empty());
        assert_eq!(
            names(&report),
            [
                (GapKind::Env, "PROPTEST_CASES"),
                (GapKind::Env, "TAPE_PREVIOUS_BIN"),
                (GapKind::Script, "scripts/ci/fetch_previous_tape.sh"),
            ]
        );
        assert_eq!(report.missing[1].ci_jobs, ["test"]);
    }

    #[test]
    fn a_test_that_the_paid_workflow_does_not_run_is_not_compared() {
        let paid = workflow(
            &["DATABASE_URL"],
            vec![("gke", vec![step(&[], "cargo nextest run")])],
        );
        let report = compare(&ci(), &paid);
        assert!(report.passed, "{:?}", report.missing);
        assert_eq!(report.matched_tests, ["cargo nextest run"]);
        assert_eq!(
            report.unmatched_ci_tests,
            ["cargo test --locked --workspace"]
        );
        let none = compare(&ci(), &EnvWorkflow::default());
        assert!(none.passed && none.matched_tests.is_empty());
    }

    #[test]
    fn every_way_of_providing_a_name_counts() {
        let paid = workflow(
            &[],
            vec![
                (
                    "a",
                    vec![
                        step(&["DATABASE_URL"], "./scripts/ci/fetch_previous_tape.sh out"),
                        step(&[], "echo \"TAPE_PREVIOUS_BIN=x\" >> \"${GITHUB_ENV}\""),
                    ],
                ),
                (
                    "b",
                    vec![step(
                        &[],
                        "export PROPTEST_CASES=8\ncargo test \\\n  --locked --workspace",
                    )],
                ),
            ],
        );
        let report = compare(&ci(), &paid);
        assert!(report.passed, "{:?}", report.missing);
        assert_eq!(report.matched_tests, ["cargo test --locked --workspace"]);
    }

    #[test]
    fn test_runner_forms() {
        assert!(is_test("cargo test -p x"));
        assert!(is_test("cargo  nextest run"));
        assert!(is_test("cargo llvm-cov --workspace"));
        assert!(!is_test("cargo testing"));
        assert!(!is_test("cargo build"));
        assert_eq!(
            test_lines("set -e\r\ncargo test \\\r\n  -p a\necho x"),
            ["cargo test -p a"]
        );
    }

    #[test]
    fn script_paths_drop_a_trailing_dot() {
        let found: Vec<String> = scripts("run scripts/a.sh. then (scripts/b/c.py x)").collect();
        assert_eq!(found, ["scripts/a.sh", "scripts/b/c.py"]);
    }
}
