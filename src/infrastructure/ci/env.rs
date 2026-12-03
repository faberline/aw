//! Parse the env names, steps and `run:` texts of a workflow file for the
//! paid environment check (supervisor rule G92).

use std::collections::BTreeMap;

use serde::Deserialize;
use serde_norway::Value;

use crate::domain::ci::paid_env::{EnvJob, EnvStep, EnvWorkflow};
use crate::domain::work::ports::{PortError, PortResult};

#[derive(Deserialize)]
struct RawWorkflow {
    env: Option<Value>,
    #[serde(default)]
    jobs: BTreeMap<String, RawJob>,
}

#[derive(Deserialize)]
struct RawJob {
    env: Option<Value>,
    #[serde(default)]
    steps: Vec<RawStep>,
}

#[derive(Deserialize)]
struct RawStep {
    env: Option<Value>,
    run: Option<String>,
}

/// The keys of an `env:` map. An `env:` that is one expression gives no
/// names.
fn names(env: Option<Value>) -> Vec<String> {
    match env {
        Some(Value::Mapping(map)) => map
            .into_iter()
            .filter_map(|(k, _)| match k {
                Value::String(name) => Some(name),
                _ => None,
            })
            .collect(),
        _ => Vec::new(),
    }
}

/// Parse the text of the workflow file `label`.
pub fn env_workflow(text: &str, label: &str) -> PortResult<EnvWorkflow> {
    let raw: RawWorkflow = serde_norway::from_str(text)
        .map_err(|e| PortError(format!("could not parse {label}: {e}")))?;
    let jobs = raw
        .jobs
        .into_iter()
        .map(|(id, job)| {
            let steps = job
                .steps
                .into_iter()
                .map(|s| EnvStep {
                    env: names(s.env),
                    run: s.run,
                })
                .collect();
            (
                id,
                EnvJob {
                    env: names(job.env),
                    steps,
                },
            )
        })
        .collect();
    Ok(EnvWorkflow {
        env: names(raw.env),
        jobs,
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn env_maps_of_every_level_and_runs_are_read() {
        let text = r#"
env:
  CARGO_TERM_COLOR: always
jobs:
  test:
    env:
      A: "1"
    steps:
      - uses: actions/checkout@v4
      - env:
          B: x
        run: cargo test
  expr:
    env: ${{ fromJSON(inputs.env) }}
    steps: []
"#;
        let parsed = env_workflow(text, "ci.yml").unwrap();
        assert_eq!(parsed.env, ["CARGO_TERM_COLOR"]);
        let test = &parsed.jobs["test"];
        assert_eq!(test.env, ["A"]);
        assert_eq!(test.steps.len(), 2);
        assert_eq!(test.steps[0], EnvStep::default());
        assert_eq!(test.steps[1].env, ["B"]);
        assert_eq!(test.steps[1].run.as_deref(), Some("cargo test"));
        assert!(parsed.jobs["expr"].env.is_empty());
    }

    #[test]
    fn bad_yaml_names_the_file() {
        let err = env_workflow("jobs: [", "paid.yml").unwrap_err();
        assert!(err.0.contains("paid.yml"), "{err}");
    }
}
