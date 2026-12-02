//! `aw release-receipt` (backend `gke-acceptance`): the port of
//! `make-gke-release-receipt.py` of defer. Each negative control of the
//! Python `--self-test` is a Rust test here, and no row is missing.
//!
//! Python control -> Rust test (31 negative controls, 1 positive)
//!
//!   positive: receipt, run id, backend, evidence keys, no kubeconfig bytes,
//!             sidecar text                  -> a_good_run_makes_the_receipt,
//!                                              the_receipt_keeps_no_kubeconfig,
//!                                              the_sidecar_hashes_the_receipt
//!   wrong backend for defer                 -> wrong_backend
//!   wrong output name                       -> wrong_output_name
//!   run conclusion failure                  -> gh_run_conclusion_failure
//!   run not completed                       -> gh_run_not_completed
//!   headSha mismatch                        -> gh_head_sha_mismatch
//!   displayTitle without image              -> gh_title_without_image
//!   displayTitle other app                  -> gh_title_other_app
//!   other workflow                          -> gh_other_workflow
//!   push event                              -> gh_push_event
//!   foreign url                             -> gh_foreign_url
//!   build job ran                           -> gh_build_job_ran
//!                                              (the test client image job
//!                                              `build-client` may run, see
//!                                              the `gh_*client*` tests)
//!   park step failed                        -> gh_park_step_failed
//!   verify image step skipped               -> gh_verify_image_step_skipped
//!   harness step absent                     -> gh_harness_step_absent
//!   acceptance job failed                   -> gh_acceptance_job_failed
//!   two acceptance jobs                     -> gh_two_acceptance_jobs
//!   verdict FAIL                            -> evidence_verdict_fail
//!   results FAIL                            -> evidence_results_fail
//!   results extra app                       -> evidence_results_extra_app
//!   manifests other image                   -> evidence_manifests_other_image
//!   teardown missing                        -> evidence_teardown_missing
//!   verdict missing                         -> evidence_verdict_missing
//!   candidate job failed                    -> candidate_job_failed
//!   candidate job missing                   -> candidate_job_missing
//!   root equals amd64                       -> candidate_root_equals_amd64
//!   foreign image repository                -> candidate_foreign_image_repository
//!   tag mismatch                            -> candidate_tag_mismatch
//!   built from a branch                     -> candidate_built_from_a_branch
//!   candidate tag not run scoped            -> candidate_tag_not_run_scoped
//!   extra target                            -> candidate_extra_target
//!   unknown app                             -> unknown_app
//!
//! Controls that the Python script did not have are listed after the table
//! in this file: a symbolic link, bad JSON, a missing field, a run that is
//! not a number, and the same app facts from `aw.toml`.

use std::cell::RefCell;
use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};
use std::process::Command;

use aw::domain::release::facts::AppFacts;
use aw::domain::release::receipt::{self, GcpPaths, Inputs, ReceiptFiles};
use serde_json::{Value, json};
use sha2::{Digest, Sha256};

const COMMIT: &str = "0123456789abcdef0123456789abcdef01234567";
const ACCEPTANCE_JOB: &str = "deploy + verify on GKE";
const VERIFY: &str = "Verify prebuilt image input";
const HARNESS: &str = "Run acceptance harness";
const PARK: &str = "Park node pool (belt and suspenders)";

fn sha256(raw: &[u8]) -> String {
    Sha256::digest(raw)
        .iter()
        .map(|b| format!("{b:02x}"))
        .collect()
}

fn defer() -> AppFacts {
    let mut app = AppFacts::shared("defer");
    app.targets = vec![
        "x86_64-unknown-linux-musl".into(),
        "aarch64-unknown-linux-musl".into(),
    ];
    app
}

fn digest(seed: &str) -> String {
    format!("sha256:{}", sha256(format!("defer-{seed}").as_bytes()))
}

fn candidate() -> Value {
    json!({
        "schema": "cclab.defer.candidate-manifest.v1",
        "repository": "faberline/defer",
        "workflow_path": ".github/workflows/defer-release-candidate.yml",
        "workflow_id": 42,
        "run_id": "12345",
        "run_attempt": "1",
        "run_url": "https://github.com/faberline/defer/actions/runs/12345/attempts/1",
        "source_ref": "refs/heads/main",
        "workflow_ref": "faberline/defer/.github/workflows/defer-release-candidate.yml@refs/heads/main",
        "commit": COMMIT,
        "version": "0.4.13",
        "tag": "defer@0.4.13",
        "candidate_tag": "release-candidate-12345-1",
        "pr": {"number": 7, "url": "https://github.com/faberline/defer/pull/7"},
        "image": {
            "repository": "ghcr.io/faberline/defer",
            "root_digest": digest("root"),
            "amd64_digest": digest("amd64"),
            "arm64_digest": digest("arm64"),
        },
        "artifacts": [
            {"target": "x86_64-unknown-linux-musl", "archive": "a", "archive_sha256": "0", "sidecar": "b", "sidecar_sha256": "1"},
            {"target": "aarch64-unknown-linux-musl", "archive": "c", "archive_sha256": "0", "sidecar": "d", "sidecar_sha256": "1"},
        ],
        "sboms": {
            "amd64": {"file": "spdx-amd64.json", "sha256": "2"},
            "arm64": {"file": "spdx-arm64.json", "sha256": "3"},
        },
        "jobs": {
            "identity": "success",
            "build": "success",
            "defer-release-gates": "success",
            "ghcr-image-and-attest": "success",
            "manifest": "success",
            "verify-candidate": "success",
            "result": "success",
        },
    })
}

fn image() -> String {
    format!("ghcr.io/faberline/defer@{}", digest("root"))
}

fn step(name: &str) -> Value {
    json!({"name": name, "status": "completed", "conclusion": "success", "number": 1})
}

fn gh_run() -> Value {
    let skipped = |name: &str| json!({"name": name, "status": "completed", "conclusion": "skipped", "steps": []});
    json!({
        "databaseId": 99001,
        "attempt": 1,
        "conclusion": "success",
        "status": "completed",
        "event": "workflow_dispatch",
        "workflowName": "gke-acceptance",
        "url": "https://github.com/faberline/defer/actions/runs/99001",
        "headSha": COMMIT,
        "displayTitle": format!("gke-acceptance defer @ {COMMIT} image={}", image()),
        "jobs": [
            skipped("build-keep"),
            skipped("build-defer"),
            skipped("build-relay"),
            skipped("build-loom"),
            {
                "name": ACCEPTANCE_JOB,
                "status": "completed",
                "conclusion": "success",
                "steps": [
                    step("Set up job"),
                    step(VERIFY),
                    step("Prepare evidence directory"),
                    step(HARNESS),
                    step("Upload evidence bundle"),
                    step(PARK),
                ],
            },
        ],
    })
}

/// The evidence files, relative to the evidence folder `ev`.
fn evidence() -> BTreeMap<String, Vec<u8>> {
    let manifests = format!(
        "apiVersion: apps/v1\nkind: StatefulSet\nspec:\n  template:\n    spec:\n      containers:\n      - name: defer\n        image: {}\n",
        image()
    );
    BTreeMap::from([
        ("results.txt".into(), b"defer PASS\n".to_vec()),
        (
            "defer/verdict.txt".into(),
            b"[defer] PASS: readyz + round-trip + durability\n".to_vec(),
        ),
        ("defer/manifests.yaml".into(), manifests.into_bytes()),
        ("defer/teardown.log".into(), b"namespace deleted\n".to_vec()),
        (
            "kubeconfig".into(),
            b"apiVersion: v1\nkind: Config\nusers: [{name: redacted}]\n".to_vec(),
        ),
    ])
}

/// An in-memory file system.
#[derive(Default)]
struct Mem {
    files: RefCell<BTreeMap<PathBuf, Vec<u8>>>,
    links: BTreeSet<PathBuf>,
    dirs: BTreeSet<PathBuf>,
    reads: RefCell<Vec<PathBuf>>,
}

impl ReceiptFiles for Mem {
    fn regular(&self, path: &Path) -> Result<Vec<u8>, String> {
        self.reads.borrow_mut().push(path.to_path_buf());
        if self.links.contains(path) {
            return Err("link".into());
        }
        self.files
            .borrow()
            .get(path)
            .cloned()
            .ok_or_else(|| "missing".into())
    }
    fn real_dir(&self, path: &Path) -> bool {
        self.dirs.contains(path) && !self.links.contains(path)
    }
    fn is_symlink(&self, path: &Path) -> bool {
        self.links.contains(path)
    }
    fn write(&self, path: &Path, bytes: &[u8]) -> Result<(), String> {
        self.files
            .borrow_mut()
            .insert(path.to_path_buf(), bytes.to_vec());
        Ok(())
    }
}

/// One run of the receipt maker: the candidate, the gh record, the evidence.
struct Case {
    candidate: Value,
    gh: Value,
    evidence: BTreeMap<String, Vec<u8>>,
    output: PathBuf,
    backend: String,
    links: BTreeSet<PathBuf>,
}

impl Case {
    fn good() -> Self {
        Case {
            candidate: candidate(),
            gh: gh_run(),
            evidence: evidence(),
            output: "out/defer-gke-receipt.json".into(),
            backend: "gke-acceptance".into(),
            links: BTreeSet::new(),
        }
    }

    fn mem(&self) -> Mem {
        let mut mem = Mem::default();
        let put = |mem: &Mem, path: &str, value: &Value| {
            mem.files
                .borrow_mut()
                .insert(path.into(), serde_json::to_vec_pretty(value).expect("json"));
        };
        put(&mem, "in/final-candidate-manifest.json", &self.candidate);
        put(&mem, "in/gh-run.json", &self.gh);
        for (name, bytes) in &self.evidence {
            mem.files
                .borrow_mut()
                .insert(Path::new("in/evidence").join(name), bytes.clone());
        }
        mem.dirs.insert("in/evidence".into());
        mem.links = self.links.clone();
        mem
    }

    fn make(&self) -> (Result<receipt::Receipt, receipt::Refusal>, Mem) {
        let mem = self.mem();
        let result = receipt::make(
            &defer(),
            &Inputs {
                backend: &self.backend,
                candidate_manifest: Path::new("in/final-candidate-manifest.json"),
                output: &self.output,
                gh_run: Some(Path::new("in/gh-run.json")),
                evidence_dir: Some(Path::new("in/evidence")),
                gcp: GcpPaths::default(),
            },
            &mem,
        );
        (result, mem)
    }

    fn refused(&self, label: &str) -> String {
        match self.make().0 {
            Ok(_) => panic!("{label}: the negative control was accepted"),
            Err(refusal) => {
                let text = refusal.to_string();
                assert!(text.starts_with("GKE receipt refused: "), "{label}: {text}");
                text
            }
        }
    }
}

fn expect(case: &Case, label: &str, part: &str) {
    let text = case.refused(label);
    assert!(text.contains(part), "{label}: {text}");
}

fn job_mut(gh: &mut Value) -> &mut Value {
    gh["jobs"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|j| j["name"] == ACCEPTANCE_JOB)
        .unwrap()
}

fn step_mut<'a>(gh: &'a mut Value, name: &str) -> &'a mut Value {
    job_mut(gh)["steps"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|s| s["name"] == name)
        .unwrap()
}

// ---- positive ---------------------------------------------------------------

#[test]
fn a_good_run_makes_the_receipt() {
    let (result, _) = Case::good().make();
    let made = result.unwrap();
    let r = &made.value;
    assert_eq!(r["gke"]["run_id"], "gha-99001-1");
    assert_eq!(r["gke"]["backend"], "gke-acceptance");
    assert_eq!(
        r["gke"]["run_url"],
        "https://github.com/faberline/defer/actions/runs/99001"
    );
    assert_eq!(r["gke"]["image"], image());
    assert_eq!(r["schema"], "defer.gke-release-receipt/v1");
    assert_eq!(r["candidate"]["version"], "0.4.13");
    assert_eq!(r["gke"]["functional"]["durability"], "passed");
    let mut keys: Vec<&String> = r["evidence"].as_object().unwrap().keys().collect();
    keys.sort();
    assert_eq!(
        keys,
        [
            "gh_run_sha256",
            "manifests_sha256",
            "results_sha256",
            "verdict_sha256"
        ]
    );
    assert_eq!(r["redaction"]["kubeconfig_retained"], false);
}

#[test]
fn the_receipt_is_sorted_compact_json_with_a_newline() {
    let made = Case::good().make().0.unwrap();
    let text = String::from_utf8(made.data).unwrap();
    assert!(text.ends_with("}\n"));
    assert!(
        text.starts_with(r#"{"candidate":{"amd64_digest":"sha256:"#),
        "{text}"
    );
    assert!(!text.contains(": ") && !text.contains(", "));
}

#[test]
fn the_receipt_keeps_no_kubeconfig() {
    let case = Case::good();
    let made = case.make().0.unwrap();
    let text = String::from_utf8(made.data).unwrap();
    assert!(!text.contains(&sha256(&case.evidence["kubeconfig"])));
    assert!(!text.contains("apiVersion: v1") && !text.contains("kind: Config"));
    assert!(!text.contains("kubeconfig_sha"));
    let (_, mem) = case.make();
    assert!(
        mem.reads
            .borrow()
            .iter()
            .all(|p| !p.to_string_lossy().contains("kubeconfig")),
        "the kubeconfig was read"
    );
}

#[test]
fn the_sidecar_hashes_the_receipt() {
    let made = Case::good().make().0.unwrap();
    assert_eq!(made.sidecar_name, "defer-gke-receipt.json.sha256");
    assert_eq!(
        made.sidecar,
        format!("{}  defer-gke-receipt.json\n", sha256(&made.data))
    );
}

// ---- the backend and the output ----------------------------------------------

#[test]
fn wrong_backend() {
    let mut case = Case::good();
    case.backend = "gcp".into();
    expect(
        &case,
        "wrong backend",
        "proves GKE acceptance with backend gke-acceptance, not gcp",
    );
}

#[test]
fn an_unknown_backend_is_refused_after_the_facts_agree() {
    let mut app = defer();
    app.gke_backend = "bogus".into();
    let mem = Case::good().mem();
    let err = receipt::make(
        &app,
        &Inputs {
            backend: "bogus",
            candidate_manifest: Path::new("in/final-candidate-manifest.json"),
            output: Path::new("out/defer-gke-receipt.json"),
            gh_run: None,
            evidence_dir: None,
            gcp: GcpPaths::default(),
        },
        &mem,
    )
    .unwrap_err();
    assert!(err.to_string().contains("unknown backend: bogus"), "{err}");
}

#[test]
fn wrong_output_name() {
    let mut case = Case::good();
    case.output = "out/receipt.json".into();
    expect(
        &case,
        "wrong output name",
        "output must be named defer-gke-receipt.json",
    );
}

#[test]
fn an_output_that_is_a_symlink_is_refused() {
    let mut case = Case::good();
    case.links.insert(case.output.clone());
    expect(&case, "output link", "output must not be a symlink");
}

#[test]
fn a_sidecar_that_is_a_symlink_is_refused() {
    let mut case = Case::good();
    case.links
        .insert("out/defer-gke-receipt.json.sha256".into());
    expect(
        &case,
        "sidecar link",
        "sidecar output must not be a symlink",
    );
}

#[test]
fn the_gh_run_and_the_evidence_folder_are_needed() {
    let mem = Case::good().mem();
    let err = receipt::make(
        &defer(),
        &Inputs {
            backend: "gke-acceptance",
            candidate_manifest: Path::new("in/final-candidate-manifest.json"),
            output: Path::new("out/defer-gke-receipt.json"),
            gh_run: None,
            evidence_dir: None,
            gcp: GcpPaths::default(),
        },
        &mem,
    )
    .unwrap_err();
    assert!(
        err.to_string()
            .contains("needs --gh-run and --evidence-dir"),
        "{err}"
    );
}

// ---- the gh run record ---------------------------------------------------------

fn gh_breaks(label: &str, part: &str, change: impl FnOnce(&mut Value)) {
    let mut case = Case::good();
    change(&mut case.gh);
    expect(&case, label, part);
}

#[test]
fn gh_run_conclusion_failure() {
    gh_breaks("conclusion failure", "did not conclude success", |r| {
        r["conclusion"] = json!("failure");
    });
}

#[test]
fn gh_run_not_completed() {
    gh_breaks("not completed", "did not conclude success", |r| {
        r["status"] = json!("in_progress");
    });
}

#[test]
fn gh_head_sha_mismatch() {
    gh_breaks("headSha", "head commit is not the candidate commit", |r| {
        r["headSha"] = json!("f".repeat(40));
    });
}

#[test]
fn gh_title_without_image() {
    gh_breaks(
        "title without image",
        "dispatched for this app with the candidate image",
        |r| {
            r["displayTitle"] = json!(format!("gke-acceptance defer @ {COMMIT}"));
        },
    );
}

#[test]
fn gh_title_other_app() {
    gh_breaks(
        "title other app",
        "dispatched for this app with the candidate image",
        |r| {
            r["displayTitle"] = json!(format!("gke-acceptance relay @ {COMMIT} image={}", image()));
        },
    );
}

#[test]
fn gh_other_workflow() {
    gh_breaks("other workflow", "not a gke-acceptance workflow run", |r| {
        r["workflowName"] = json!("defer-test-image");
    });
}

#[test]
fn gh_push_event() {
    gh_breaks("push event", "not dispatched by hand", |r| {
        r["event"] = json!("push");
    });
}

#[test]
fn gh_foreign_url() {
    gh_breaks("foreign url", "run URL does not belong", |r| {
        r["url"] = json!("https://github.com/someone/else/actions/runs/99001");
    });
}

#[test]
fn gh_build_job_ran() {
    gh_breaks("build job ran", "a build job ran", |r| {
        r["jobs"][0]["conclusion"] = json!("success");
    });
}

// The test client image job, `build-client` (keep#299, keep#301).

const CLIENT_CALLED: &str = "build-client / build + publish ghcr test client image";

fn client_job(name: &str, conclusion: &str) -> Value {
    json!({"name": name, "status": "completed", "conclusion": conclusion, "steps": [step("Build")]})
}

fn with_client(name: &str, conclusion: &str) -> Case {
    let mut case = Case::good();
    let jobs = case.gh["jobs"].as_array_mut().unwrap();
    jobs.insert(0, client_job(name, conclusion));
    case
}

#[test]
fn gh_a_successful_client_image_job_makes_the_receipt() {
    for name in ["build-client", CLIENT_CALLED] {
        let case = with_client(name, "success");
        assert_eq!(case.gh["jobs"][1]["name"], "build-keep");
        assert_eq!(case.gh["jobs"][1]["conclusion"], "skipped");
        let made = case.make().0.unwrap_or_else(|e| panic!("{name}: {e}"));
        assert_eq!(made.value["result"], "passed");
        assert_eq!(made.value["gke"]["image_provenance"], "prebuilt");
    }
}

/// The receipt does not record the client job. Only `gh_run_sha256` differs,
/// because it is the hash of the bytes of the gh run record.
#[test]
fn gh_the_client_image_job_does_not_change_the_receipt() {
    let plain = Case::good().make().0.unwrap();
    let case = with_client(CLIENT_CALLED, "success");
    let (made, mem) = case.make();
    let made = made.unwrap();
    let record = mem.files.borrow()[Path::new("in/gh-run.json")].clone();
    assert_eq!(made.value["evidence"]["gh_run_sha256"], sha256(&record));
    let text = String::from_utf8(made.data.clone()).unwrap();
    assert!(!text.contains("build-client"), "{text}");
    let old = plain.value["evidence"]["gh_run_sha256"].as_str().unwrap();
    let new = made.value["evidence"]["gh_run_sha256"].as_str().unwrap();
    assert_ne!(old, new);
    assert_eq!(text.replace(new, old).into_bytes(), plain.data);
}

#[test]
fn gh_a_client_image_job_that_did_not_succeed_is_refused() {
    for conclusion in ["failure", "cancelled", "timed_out", "neutral"] {
        for name in ["build-client", CLIENT_CALLED] {
            let case = with_client(name, conclusion);
            expect(&case, conclusion, "a build job ran");
        }
    }
    let mut case = with_client(CLIENT_CALLED, "success");
    case.gh["jobs"][0]["conclusion"] = Value::Null;
    expect(&case, "client still running", "a build job ran");
}

#[test]
fn gh_a_product_image_job_that_ran_is_refused_beside_the_client_job() {
    let mut case = with_client(CLIENT_CALLED, "success");
    assert_eq!(case.gh["jobs"][1]["name"], "build-keep");
    case.gh["jobs"][1]["conclusion"] = json!("success");
    expect(&case, "build-keep ran", "a build job ran");
}

#[test]
fn gh_a_job_with_a_name_like_the_client_job_is_refused() {
    for name in [
        "build-client-keep",
        "build-clients",
        "build-client/ x",
        "build-client /x",
        "x / build-client",
        "Build-Client",
        "build-keep / build-client",
        "unit tests",
        "",
    ] {
        let case = with_client(name, "success");
        expect(&case, name, "a build job ran");
    }
    let mut case = with_client("build-client", "success");
    case.gh["jobs"][0].as_object_mut().unwrap().remove("name");
    expect(&case, "no name", "a build job ran");
}

#[test]
fn gh_park_step_failed() {
    gh_breaks(
        "park step failed",
        "acceptance step did not conclude success: Park node pool",
        |r| {
            step_mut(r, PARK)["conclusion"] = json!("failure");
        },
    );
}

#[test]
fn gh_verify_image_step_skipped() {
    gh_breaks(
        "verify image skipped",
        "step did not conclude success: Verify prebuilt image input",
        |r| {
            step_mut(r, VERIFY)["conclusion"] = json!("skipped");
        },
    );
}

#[test]
fn gh_harness_step_absent() {
    gh_breaks(
        "harness step absent",
        "step did not conclude success: Run acceptance harness",
        |r| {
            job_mut(r)["steps"]
                .as_array_mut()
                .unwrap()
                .retain(|s| s["name"] != HARNESS);
        },
    );
}

#[test]
fn gh_acceptance_job_failed() {
    gh_breaks(
        "acceptance job failed",
        "acceptance job did not conclude success",
        |r| {
            job_mut(r)["conclusion"] = json!("failure");
        },
    );
}

#[test]
fn gh_two_acceptance_jobs() {
    gh_breaks("two acceptance jobs", "exactly one acceptance job", |r| {
        let again = job_mut(r).clone();
        r["jobs"].as_array_mut().unwrap().push(again);
    });
}

// Controls the Python script did not have.

#[test]
fn gh_a_missing_field_is_named_with_the_command_to_run() {
    gh_breaks(
        "missing field",
        "gh run record is missing fields; use --json databaseId",
        |r| {
            r.as_object_mut().unwrap().remove("headSha");
        },
    );
}

#[test]
fn gh_a_run_number_that_is_not_a_positive_integer_is_refused() {
    for bad in [json!(0), json!(-3), json!("99001"), json!(true), json!(1.5)] {
        gh_breaks("run number", "gh run identity is invalid", |r| {
            r["databaseId"] = bad.clone();
        });
    }
    gh_breaks("attempt", "gh run identity is invalid", |r| {
        r["attempt"] = json!(0)
    });
}

#[test]
fn gh_an_empty_job_list_is_refused() {
    gh_breaks("no jobs", "run has no job inventory", |r| {
        r["jobs"] = json!([])
    });
    gh_breaks("jobs not a list", "run has no job inventory", |r| {
        r["jobs"] = json!("x")
    });
}

#[test]
fn gh_a_job_that_is_not_an_object_ran() {
    gh_breaks("odd job", "a build job ran", |r| {
        r["jobs"].as_array_mut().unwrap().push(json!(3));
    });
}

#[test]
fn gh_the_record_must_be_valid_json_and_an_object() {
    let case = Case::good();
    for (bytes, part) in [
        (&b"not json"[..], "gh run record is not valid JSON"),
        (&b"[1]"[..], "gh run record must be a JSON object"),
    ] {
        let mem = case.mem();
        mem.files
            .borrow_mut()
            .insert("in/gh-run.json".into(), bytes.to_vec());
        let err = receipt::make(
            &defer(),
            &Inputs {
                backend: "gke-acceptance",
                candidate_manifest: Path::new("in/final-candidate-manifest.json"),
                output: &case.output,
                gh_run: Some(Path::new("in/gh-run.json")),
                evidence_dir: Some(Path::new("in/evidence")),
                gcp: GcpPaths::default(),
            },
            &mem,
        )
        .unwrap_err();
        assert!(err.to_string().contains(part), "{err}");
    }
}

#[test]
fn a_record_that_is_a_symlink_is_refused() {
    let mut case = Case::good();
    case.links.insert("in/gh-run.json".into());
    expect(&case, "record link", "gh run record must be a regular file");
}

// ---- the evidence bundle --------------------------------------------------------

fn evidence_breaks(label: &str, part: &str, change: impl FnOnce(&mut BTreeMap<String, Vec<u8>>)) {
    let mut case = Case::good();
    change(&mut case.evidence);
    expect(&case, label, part);
}

#[test]
fn evidence_verdict_fail() {
    evidence_breaks("verdict FAIL", "verdict is not the exact PASS line", |e| {
        e.insert(
            "defer/verdict.txt".into(),
            b"[defer] FAIL: readyz\n".to_vec(),
        );
    });
}

#[test]
fn evidence_results_fail() {
    evidence_breaks("results FAIL", "exactly one PASS for this app", |e| {
        e.insert("results.txt".into(), b"defer FAIL\n".to_vec());
    });
}

#[test]
fn evidence_results_extra_app() {
    evidence_breaks("results extra app", "exactly one PASS for this app", |e| {
        e.insert("results.txt".into(), b"defer PASS\nrelay PASS\n".to_vec());
    });
}

#[test]
fn evidence_manifests_other_image() {
    evidence_breaks(
        "manifests other image",
        "do not deploy the candidate image",
        |e| {
            e.insert(
                "defer/manifests.yaml".into(),
                b"image: ghcr.io/faberline/defer:latest\n".to_vec(),
            );
        },
    );
}

#[test]
fn evidence_teardown_missing() {
    evidence_breaks(
        "teardown missing",
        "teardown log must be a regular file",
        |e| {
            e.remove("defer/teardown.log");
        },
    );
}

#[test]
fn evidence_verdict_missing() {
    evidence_breaks(
        "verdict missing",
        "harness verdict must be a regular file",
        |e| {
            e.remove("defer/verdict.txt");
        },
    );
}

// Controls the Python script did not have.

#[test]
fn evidence_results_missing() {
    evidence_breaks(
        "results missing",
        "harness results must be a regular file",
        |e| {
            e.remove("results.txt");
        },
    );
}

#[test]
fn evidence_manifests_missing_or_not_utf8() {
    evidence_breaks(
        "manifests missing",
        "rendered manifests must be a regular file",
        |e| {
            e.remove("defer/manifests.yaml");
        },
    );
    evidence_breaks(
        "manifests not utf-8",
        "rendered manifests are not UTF-8",
        |e| {
            e.insert("defer/manifests.yaml".into(), vec![0xff, 0xfe]);
        },
    );
}

#[test]
fn evidence_the_image_line_may_be_indented() {
    let mut case = Case::good();
    case.evidence.insert(
        "defer/manifests.yaml".into(),
        format!("a:\n      image: {}   \n", image()).into_bytes(),
    );
    assert!(case.make().0.is_ok());
}

#[test]
fn evidence_the_folder_must_be_a_real_folder() {
    let mut case = Case::good();
    case.links.insert("in/evidence".into());
    expect(&case, "folder link", "evidence directory is invalid");
}

#[test]
fn evidence_the_hashes_are_of_the_bytes() {
    let case = Case::good();
    let r = case.make().0.unwrap().value;
    assert_eq!(r["evidence"]["results_sha256"], sha256(b"defer PASS\n"));
    assert_eq!(
        r["evidence"]["verdict_sha256"],
        sha256(&case.evidence["defer/verdict.txt"])
    );
    assert_eq!(
        r["evidence"]["manifests_sha256"],
        sha256(&case.evidence["defer/manifests.yaml"])
    );
}

// ---- the candidate manifest -------------------------------------------------------

fn candidate_breaks(label: &str, part: &str, change: impl FnOnce(&mut Value)) {
    let mut case = Case::good();
    change(&mut case.candidate);
    expect(&case, label, part);
}

#[test]
fn candidate_job_failed() {
    candidate_breaks(
        "job failed",
        "does not bind every required successful job",
        |c| {
            c["jobs"]["verify-candidate"] = json!("failure");
        },
    );
}

#[test]
fn candidate_job_missing() {
    candidate_breaks(
        "job missing",
        "does not bind every required successful job",
        |c| {
            c["jobs"]
                .as_object_mut()
                .unwrap()
                .remove("defer-release-gates");
        },
    );
}

#[test]
fn candidate_root_equals_amd64() {
    candidate_breaks(
        "root equals amd64",
        "root and child digests must be distinct",
        |c| {
            c["image"]["root_digest"] = c["image"]["amd64_digest"].clone();
        },
    );
}

#[test]
fn candidate_foreign_image_repository() {
    candidate_breaks(
        "foreign image repository",
        "candidate image repository changed",
        |c| {
            c["image"]["repository"] = json!("ghcr.io/faberline/relay");
        },
    );
}

#[test]
fn candidate_tag_mismatch() {
    candidate_breaks("tag mismatch", "candidate release tag changed", |c| {
        c["tag"] = json!("defer@0.4.14");
    });
}

#[test]
fn candidate_built_from_a_branch() {
    candidate_breaks(
        "built from a branch",
        "candidate was not built from main",
        |c| {
            c["source_ref"] = json!("refs/heads/feature");
        },
    );
}

#[test]
fn candidate_tag_not_run_scoped() {
    candidate_breaks(
        "tag not run scoped",
        "candidate image tag is not run scoped",
        |c| {
            c["candidate_tag"] = json!("release-candidate-1-1");
        },
    );
}

#[test]
fn candidate_extra_target() {
    candidate_breaks("extra target", "candidate artifact targets changed", |c| {
        let first = c["artifacts"][0].clone();
        c["artifacts"].as_array_mut().unwrap().push(first);
    });
}

// Controls the Python script did not have.

#[test]
fn candidate_a_key_added_or_lost() {
    candidate_breaks("extra key", "candidate manifest keys changed", |c| {
        c["extra"] = json!(1);
    });
    candidate_breaks("lost key", "candidate manifest keys changed", |c| {
        c.as_object_mut().unwrap().remove("sboms");
    });
}

#[test]
fn candidate_schema_repository_and_workflow_identity() {
    candidate_breaks("schema", "candidate manifest schema changed", |c| {
        c["schema"] = json!("other/v1");
    });
    candidate_breaks("repository", "candidate repository changed", |c| {
        c["repository"] = json!("faberline/relay");
    });
    candidate_breaks("workflow path", "candidate workflow path changed", |c| {
        c["workflow_path"] = json!(".github/workflows/x.yml");
    });
    candidate_breaks("workflow ref", "candidate workflow identity changed", |c| {
        c["workflow_ref"] =
            json!("faberline/defer/.github/workflows/defer-release-candidate.yml@refs/heads/dev");
    });
}

#[test]
fn candidate_version_commit_and_run_are_shaped() {
    candidate_breaks("version", "candidate version is invalid", |c| {
        c["version"] = json!("0.4");
    });
    candidate_breaks("commit", "candidate commit is invalid", |c| {
        c["commit"] = json!("ABC");
    });
    candidate_breaks("run id", "candidate run ID is invalid", |c| {
        c["run_id"] = json!(12345);
    });
    candidate_breaks("run id empty", "candidate run ID is invalid", |c| {
        c["run_id"] = json!("");
    });
    candidate_breaks("attempt", "candidate run attempt is invalid", |c| {
        c["run_attempt"] = json!("x");
    });
}

#[test]
fn candidate_image_shape_and_digests() {
    candidate_breaks("image shape", "candidate image shape changed", |c| {
        c["image"]["extra"] = json!(1);
    });
    candidate_breaks(
        "image not an object",
        "candidate image shape changed",
        |c| {
            c["image"] = json!("x");
        },
    );
    candidate_breaks(
        "root digest",
        "candidate root digest is not an immutable SHA-256 digest",
        |c| {
            c["image"]["root_digest"] = json!("sha256:abc");
        },
    );
    candidate_breaks(
        "amd64 digest",
        "candidate amd64 digest is not an immutable",
        |c| {
            c["image"]["amd64_digest"] = json!(3);
        },
    );
    candidate_breaks(
        "arm64 digest",
        "candidate arm64 digest is not an immutable",
        |c| {
            c["image"]["arm64_digest"] = json!("sha256:".to_string() + &"A".repeat(64));
        },
    );
    candidate_breaks("arm64 equals amd64", "must be distinct", |c| {
        c["image"]["arm64_digest"] = c["image"]["amd64_digest"].clone();
    });
}

#[test]
fn candidate_artifacts_must_be_a_list_of_the_targets_in_order() {
    candidate_breaks("not a list", "candidate artifact targets changed", |c| {
        c["artifacts"] = json!("x");
    });
    candidate_breaks("order", "candidate artifact targets changed", |c| {
        c["artifacts"].as_array_mut().unwrap().reverse();
    });
    candidate_breaks("not objects", "candidate artifact targets changed", |c| {
        c["artifacts"] = json!([1, 2]);
    });
}

#[test]
fn the_candidate_manifest_bytes_are_bound() {
    let case = Case::good();
    let mem = case.mem();
    let raw = mem
        .files
        .borrow()
        .get(Path::new("in/final-candidate-manifest.json"))
        .cloned()
        .unwrap();
    let r = case.make().0.unwrap().value;
    assert_eq!(r["candidate"]["manifest_sha256"], sha256(&raw));
    assert_eq!(r["candidate"]["root_digest"], digest("root"));
}

// ---- the facts come from aw.toml ----------------------------------------------------

#[test]
fn another_app_with_other_targets_and_jobs_is_checked_by_its_facts() {
    let mut app = defer();
    app.targets = vec!["x86_64-unknown-linux-musl".into()];
    let mem = Case::good().mem();
    let err = receipt::make(
        &app,
        &Inputs {
            backend: "gke-acceptance",
            candidate_manifest: Path::new("in/final-candidate-manifest.json"),
            output: Path::new("out/defer-gke-receipt.json"),
            gh_run: Some(Path::new("in/gh-run.json")),
            evidence_dir: Some(Path::new("in/evidence")),
            gcp: GcpPaths::default(),
        },
        &mem,
    )
    .unwrap_err();
    assert!(
        err.to_string().contains("artifact targets changed"),
        "{err}"
    );
}

// ---- unknown app and the binary -----------------------------------------------------

const TOML: &str = r#"[release.apps.defer]
targets = ["x86_64-unknown-linux-musl", "aarch64-unknown-linux-musl"]
compatibility_line = "- Compatibility: x"
"#;

fn workdir(name: &str, case: &Case) -> PathBuf {
    let dir = std::env::temp_dir().join(format!("aw-it-receipt-{}-{name}", std::process::id()));
    let _ = std::fs::remove_dir_all(&dir);
    std::fs::create_dir_all(dir.join("in/evidence/defer")).unwrap();
    std::fs::write(dir.join("aw.toml"), TOML).unwrap();
    let git = |args: &[&str]| {
        let out = Command::new("git")
            .args(args)
            .current_dir(&dir)
            .output()
            .unwrap();
        assert!(out.status.success(), "git {args:?}");
    };
    git(&["init", "-q"]);
    std::fs::write(
        dir.join("in/final-candidate-manifest.json"),
        serde_json::to_vec_pretty(&case.candidate).unwrap(),
    )
    .unwrap();
    std::fs::write(
        dir.join("in/gh-run.json"),
        serde_json::to_vec_pretty(&case.gh).unwrap(),
    )
    .unwrap();
    for (name, bytes) in &case.evidence {
        std::fs::write(dir.join("in/evidence").join(name), bytes).unwrap();
    }
    dir
}

fn binary(dir: &Path, app: &str, output: &str) -> std::process::Output {
    Command::new(env!("CARGO_BIN_EXE_aw"))
        .current_dir(dir)
        .args([
            "release-receipt",
            "--app",
            app,
            "--backend",
            "gke-acceptance",
        ])
        .args(["--candidate-manifest", "in/final-candidate-manifest.json"])
        .args(["--output", output])
        .args([
            "--gh-run",
            "in/gh-run.json",
            "--evidence-dir",
            "in/evidence",
        ])
        .output()
        .unwrap()
}

#[test]
fn unknown_app() {
    let dir = workdir("unknown", &Case::good());
    let out = binary(&dir, "loom", "out/loom-gke-receipt.json");
    assert_eq!(out.status.code(), Some(1));
    let err = String::from_utf8_lossy(&out.stderr);
    assert!(
        err.contains("GKE receipt refused: unknown shared-script app: loom (known: defer)"),
        "{err}"
    );
    assert!(!dir.join("out").exists());
}

#[test]
fn the_binary_writes_the_receipt_and_the_sidecar() {
    let dir = workdir("write", &Case::good());
    let out = binary(&dir, "defer", "out/defer-gke-receipt.json");
    assert_eq!(
        out.status.code(),
        Some(0),
        "{}",
        String::from_utf8_lossy(&out.stderr)
    );
    assert_eq!(
        String::from_utf8_lossy(&out.stdout).trim(),
        "GKE receipt written: out/defer-gke-receipt.json"
    );
    let data = std::fs::read(dir.join("out/defer-gke-receipt.json")).unwrap();
    let sidecar = std::fs::read_to_string(dir.join("out/defer-gke-receipt.json.sha256")).unwrap();
    assert_eq!(
        sidecar,
        format!("{}  defer-gke-receipt.json\n", sha256(&data))
    );
    let value: Value = serde_json::from_slice(&data).unwrap();
    assert_eq!(value["result"], "passed");
}

#[test]
fn the_binary_refuses_with_exit_1_and_writes_nothing() {
    let mut case = Case::good();
    case.gh["event"] = json!("push");
    let dir = workdir("refuse", &case);
    let out = binary(&dir, "defer", "out/defer-gke-receipt.json");
    assert_eq!(out.status.code(), Some(1));
    assert!(
        String::from_utf8_lossy(&out.stderr)
            .contains("GKE receipt refused: run was not dispatched by hand")
    );
    assert!(!dir.join("out").exists());
}

#[test]
fn the_binary_stops_with_exit_2_outside_a_checkout() {
    let dir = std::env::temp_dir().join(format!("aw-it-receipt-nogit-{}", std::process::id()));
    std::fs::create_dir_all(&dir).unwrap();
    let out = binary(&dir, "defer", "out/defer-gke-receipt.json");
    assert_eq!(out.status.code(), Some(2));
}

#[test]
fn the_binary_needs_its_arguments() {
    let out = Command::new(env!("CARGO_BIN_EXE_aw"))
        .args(["release-receipt", "--app", "defer"])
        .output()
        .unwrap();
    assert_eq!(out.status.code(), Some(1));
    assert!(String::from_utf8_lossy(&out.stderr).contains("required arguments"));
}

// ---- backend gcp ------------------------------------------------------------
//
// Python control (sift `--self-test`, gcp backend) -> Rust test
//
//   positive: receipt, run id, backend, evidence keys -> gcp_good_run_makes_the_receipt
//   run schema changed                    -> gcp_run_schema_changed
//   project id invalid                    -> gcp_project_invalid
//   region invalid                        -> gcp_region_invalid
//   zone outside region                   -> gcp_zone_outside_region
//   git sha not the candidate             -> gcp_git_sha_mismatch
//   dirty tree                            -> gcp_git_dirty
//   rebuilt image                         -> gcp_image_rebuilt
//   run id invalid                        -> gcp_run_id_invalid
//   image set wrong                       -> gcp_image_set_wrong
//   image not root digest                 -> gcp_image_not_root_digest
//   image tag, not a digest               -> gcp_image_tag_not_digest
//   companion image empty                 -> gcp_companion_image_empty
//   acceptance schema changed             -> gcp_acceptance_schema_changed
//   acceptance other run                  -> gcp_acceptance_other_run
//   acceptance other project              -> gcp_acceptance_other_project
//   acceptance set wrong                  -> gcp_acceptance_set_wrong
//   app block keys wrong                  -> gcp_block_keys_wrong
//   block schema changed                  -> gcp_block_schema_changed
//   a functional field not passed         -> gcp_functional_not_passed
//   gcs object absent                     -> gcp_gcs_object_absent
//   gcs object empty                      -> gcp_gcs_object_empty
//   topology claimed                      -> gcp_topology_claimed
//   cleanup schema changed                -> gcp_cleanup_schema_changed
//   cleanup not clean                     -> gcp_cleanup_not_clean
//   cleanup other zone                    -> gcp_cleanup_other_zone
//   cleanup preserved wrong               -> gcp_cleanup_preserved_wrong
//   missing flags                         -> gcp_needs_all_four_files

fn sift() -> AppFacts {
    let mut app = AppFacts::shared("sift");
    app.gke_backend = "gcp".into();
    app.targets = vec![
        "x86_64-unknown-linux-musl".into(),
        "aarch64-unknown-linux-musl".into(),
    ];
    app.functional = [
        "operator_reconcile_1x1",
        "standard_gke_cri_collector",
        "lumen_structured_stdout_materialized",
        "scheduled_backup",
        "gcs_backup",
    ]
    .map(String::from)
    .to_vec();
    app.acceptance_schema = "axiom.gcp.sift.acceptance.v1".into();
    app.image_companions = vec!["lumen".into()];
    app.acceptance_companions = vec!["lumen".into(), "auth".into()];
    app.acceptance_extra_keys = [
        "schema",
        "gcs_object",
        "gcs_object_bytes",
        "topology_beyond_1x1",
    ]
    .map(String::from)
    .to_vec();
    app
}

fn sift_candidate() -> Value {
    let mut c = candidate();
    c["repository"] = json!("faberline/sift");
    c["workflow_path"] = json!(".github/workflows/sift-release-candidate.yml");
    c["workflow_ref"] =
        json!("faberline/sift/.github/workflows/sift-release-candidate.yml@refs/heads/main");
    c["tag"] = json!("sift@0.1.2");
    c["version"] = json!("0.1.2");
    c["schema"] = json!("cclab.sift.candidate-manifest.v1");
    c["image"]["repository"] = json!("ghcr.io/faberline/sift");
    c["run_url"] = json!("https://github.com/faberline/sift/actions/runs/12345/attempts/1");
    c["pr"]["url"] = json!("https://github.com/faberline/sift/pull/7");
    c["jobs"] = json!({
        "identity": "success", "build": "success", "sift-release-gates": "success",
        "ghcr-image-and-attest": "success", "manifest": "success",
        "verify-candidate": "success", "result": "success",
    });
    c
}

struct Gcp {
    candidate: Value,
    run: Value,
    images: Value,
    acceptance: Value,
    cleanup: Value,
}

impl Gcp {
    fn good() -> Self {
        let functional = [
            "operator_reconcile_1x1",
            "standard_gke_cri_collector",
            "lumen_structured_stdout_materialized",
            "scheduled_backup",
            "gcs_backup",
        ];
        let mut block = json!({
            "schema": "axiom.gcp.sift.acceptance.v1",
            "gcs_object": "gs://bucket/object",
            "gcs_object_bytes": 10,
            "topology_beyond_1x1": "not_claimed",
        });
        for f in functional {
            block[f] = json!("passed");
        }
        Gcp {
            candidate: sift_candidate(),
            run: json!({
                "schema": "axiom.gcp.operator.run.v1",
                "project_id": "axiom-accept-1",
                "region": "asia-east1",
                "gke_zone": "asia-east1-a",
                "git_sha": &COMMIT[..12],
                "git_dirty": false,
                "image_provenance": "prebuilt",
                "run_id": "rc-99001-1",
            }),
            images: json!({
                "sift": format!("ghcr.io/faberline/sift@{}", digest("root")),
                "lumen": "ghcr.io/faberline/lumen@sha256:abc",
            }),
            acceptance: json!({
                "schema": "axiom.gcp.operator.acceptance.v1",
                "run_id": "rc-99001-1",
                "project_id": "axiom-accept-1",
                "region": "asia-east1",
                "acceptance": {"sift": block, "lumen": {}, "auth": {}},
            }),
            cleanup: json!({
                "schema": "axiom.gcp.operator.cleanup.v1",
                "run_id": "rc-99001-1",
                "status": "clean",
                "project_id": "axiom-accept-1",
                "region": "asia-east1",
                "gke_zone": "asia-east1-a",
                "preserved": {"artifact_registry": true, "preexisting_apis": true},
            }),
        }
    }

    fn mem(&self) -> Mem {
        let mem = Mem::default();
        for (name, value) in [
            ("cand.json", &self.candidate),
            ("run.json", &self.run),
            ("images.json", &self.images),
            ("acceptance.json", &self.acceptance),
            ("cleanup.json", &self.cleanup),
        ] {
            mem.files.borrow_mut().insert(
                Path::new("in").join(name),
                serde_json::to_vec_pretty(value).expect("json"),
            );
        }
        mem
    }

    fn make(&self) -> Result<receipt::Receipt, receipt::Refusal> {
        let mem = self.mem();
        receipt::make(
            &sift(),
            &Inputs {
                backend: "gcp",
                candidate_manifest: Path::new("in/cand.json"),
                output: Path::new("out/sift-gke-receipt.json"),
                gh_run: None,
                evidence_dir: None,
                gcp: GcpPaths {
                    run: Some(Path::new("in/run.json")),
                    images: Some(Path::new("in/images.json")),
                    acceptance: Some(Path::new("in/acceptance.json")),
                    cleanup: Some(Path::new("in/cleanup.json")),
                    production: None,
                },
            },
            &mem,
        )
    }

    fn block(&mut self) -> &mut Value {
        &mut self.acceptance["acceptance"]["sift"]
    }
}

fn gcp_expect(g: &Gcp, label: &str, part: &str) {
    match g.make() {
        Ok(_) => panic!("{label}: the negative control was accepted"),
        Err(r) => {
            let text = r.to_string();
            assert!(text.starts_with("GKE receipt refused: "), "{label}: {text}");
            assert!(text.contains(part), "{label}: {text}");
        }
    }
}

#[test]
fn gcp_good_run_makes_the_receipt() {
    let made = Gcp::good().make().unwrap();
    let r = &made.value;
    assert_eq!(r["gke"]["backend"], "gcp");
    assert_eq!(r["gke"]["run_id"], "rc-99001-1");
    assert_eq!(r["gke"]["image_provenance"], "prebuilt");
    assert_eq!(r["gke"]["cleanup"]["status"], "clean");
    assert_eq!(r["gke"]["functional"]["gcs_backup"], "passed");
    let ev = r["evidence"].as_object().unwrap();
    let mut names: Vec<&str> = ev.keys().map(String::as_str).collect();
    names.sort_unstable();
    assert_eq!(
        names,
        [
            "acceptance_sha256",
            "cleanup_sha256",
            "images_sha256",
            "run_sha256"
        ]
    );
}

#[test]
fn gcp_needs_all_four_files() {
    let mem = Gcp::good().mem();
    let err = receipt::make(
        &sift(),
        &Inputs {
            backend: "gcp",
            candidate_manifest: Path::new("in/cand.json"),
            output: Path::new("out/sift-gke-receipt.json"),
            gh_run: None,
            evidence_dir: None,
            gcp: GcpPaths::default(),
        },
        &mem,
    )
    .unwrap_err();
    assert!(err.to_string().contains("--run, --images"), "{err}");
}

#[test]
fn gcp_run_schema_changed() {
    let mut g = Gcp::good();
    g.run["schema"] = json!("x");
    gcp_expect(&g, "run schema", "run schema changed");
}

#[test]
fn gcp_project_invalid() {
    let mut g = Gcp::good();
    g.run["project_id"] = json!("A");
    gcp_expect(&g, "project", "project identity");
}

#[test]
fn gcp_region_invalid() {
    let mut g = Gcp::good();
    g.run["region"] = json!("mars");
    gcp_expect(&g, "region", "region");
}

#[test]
fn gcp_zone_outside_region() {
    let mut g = Gcp::good();
    g.run["gke_zone"] = json!("us-central1-a");
    gcp_expect(&g, "zone", "zone");
}

#[test]
fn gcp_git_sha_mismatch() {
    let mut g = Gcp::good();
    g.run["git_sha"] = json!("ffffffffffff");
    gcp_expect(&g, "sha", "clean candidate commit");
}

#[test]
fn gcp_git_dirty() {
    let mut g = Gcp::good();
    g.run["git_dirty"] = json!(true);
    gcp_expect(&g, "dirty", "clean candidate commit");
}

#[test]
fn gcp_image_rebuilt() {
    let mut g = Gcp::good();
    g.run["image_provenance"] = json!("built");
    gcp_expect(&g, "rebuilt", "rebuilt");
}

#[test]
fn gcp_run_id_invalid() {
    let mut g = Gcp::good();
    g.run["run_id"] = json!("-bad");
    gcp_expect(&g, "run id", "run ID");
}

#[test]
fn gcp_image_set_wrong() {
    let mut g = Gcp::good();
    g.images = json!({"sift": format!("ghcr.io/faberline/sift@{}", digest("root"))});
    gcp_expect(&g, "image set", "image set");
}

#[test]
fn gcp_image_not_root_digest() {
    let mut g = Gcp::good();
    g.images["sift"] = json!("ghcr.io/faberline/sift@sha256:other");
    gcp_expect(&g, "root digest", "root digest");
}

#[test]
fn gcp_image_tag_not_digest() {
    let mut g = Gcp::good();
    g.images["sift"] = json!("ghcr.io/faberline/sift:0.1.2");
    gcp_expect(&g, "tag", "root digest");
}

#[test]
fn gcp_companion_image_empty() {
    let mut g = Gcp::good();
    g.images["lumen"] = json!("");
    gcp_expect(&g, "companion", "companion image lumen");
}

#[test]
fn gcp_acceptance_schema_changed() {
    let mut g = Gcp::good();
    g.acceptance["schema"] = json!("x");
    gcp_expect(&g, "acceptance schema", "functional receipt schema");
}

#[test]
fn gcp_acceptance_other_run() {
    let mut g = Gcp::good();
    g.acceptance["run_id"] = json!("other");
    gcp_expect(&g, "acceptance run", "different run");
}

#[test]
fn gcp_acceptance_other_project() {
    let mut g = Gcp::good();
    g.acceptance["project_id"] = json!("other-project");
    gcp_expect(&g, "acceptance project", "identity changed");
}

#[test]
fn gcp_acceptance_set_wrong() {
    let mut g = Gcp::good();
    g.acceptance["acceptance"]
        .as_object_mut()
        .unwrap()
        .remove("auth");
    gcp_expect(&g, "acceptance set", "expected acceptance set");
}

#[test]
fn gcp_block_keys_wrong() {
    let mut g = Gcp::good();
    g.block()
        .as_object_mut()
        .unwrap()
        .remove("scheduled_backup");
    gcp_expect(&g, "block keys", "incomplete");
}

#[test]
fn gcp_block_schema_changed() {
    let mut g = Gcp::good();
    g.block()["schema"] = json!("x");
    gcp_expect(&g, "block schema", "acceptance schema changed");
}

#[test]
fn gcp_functional_not_passed() {
    let mut g = Gcp::good();
    g.block()["gcs_backup"] = json!("failed");
    gcp_expect(&g, "functional", "not fully passed");
}

#[test]
fn gcp_gcs_object_absent() {
    let mut g = Gcp::good();
    g.block()["gcs_object"] = json!("");
    gcp_expect(&g, "gcs object", "object evidence is absent");
}

#[test]
fn gcp_gcs_object_empty() {
    let mut g = Gcp::good();
    g.block()["gcs_object_bytes"] = json!(0);
    gcp_expect(&g, "gcs bytes", "object is empty");
}

#[test]
fn gcp_topology_claimed() {
    let mut g = Gcp::good();
    g.block()["topology_beyond_1x1"] = json!("proved");
    gcp_expect(&g, "topology", "topology");
}

#[test]
fn gcp_cleanup_schema_changed() {
    let mut g = Gcp::good();
    g.cleanup["schema"] = json!("x");
    gcp_expect(&g, "cleanup schema", "cleanup schema");
}

#[test]
fn gcp_cleanup_not_clean() {
    let mut g = Gcp::good();
    g.cleanup["status"] = json!("dirty");
    gcp_expect(&g, "cleanup status", "not clean");
}

#[test]
fn gcp_cleanup_other_zone() {
    let mut g = Gcp::good();
    g.cleanup["gke_zone"] = json!("asia-east1-b");
    gcp_expect(&g, "cleanup zone", "gke_zone");
}

#[test]
fn gcp_cleanup_preserved_wrong() {
    let mut g = Gcp::good();
    g.cleanup["preserved"]["artifact_registry"] = json!(false);
    gcp_expect(&g, "preserved", "preserve");
}

// ---- production acceptance (sift 0.2.0) ---------------------------------------
//
// Python control (`production_receipt.py` `self_test`) -> Rust test
//
//   positive: synthetic proof validates; migration proof validates; the
//             generator makes the v2 receipt      -> prod_good_run_makes_the_receipt,
//                                                    prod_migration_reference_is_accepted
//   gate omitted (x12)                    -> prod_each_gate_is_required
//   gate image differs (x12)              -> prod_each_gate_must_bind_the_image
//   load_24h events 863999999             -> prod_load_24h_events_short
//   gcs outage acknowledged after RPO     -> prod_gcs_outage_acknowledged_after_rpo
//   all-disk restore lost 901 seconds     -> prod_all_disk_restore_lost_901_seconds
//   delivery unknown recovery             -> prod_delivery_unknown_recovery
//   source duration 1799                  -> prod_source_duration_1799
//   source reference origin unknown       -> prod_source_origin_unknown
//   source not complete                   -> prod_source_not_complete
//   source differences 1                  -> prod_source_differences
//   source records zero                   -> prod_source_records_zero
//   source records are booleans           -> prod_source_records_booleans
//   source records only logs              -> prod_source_records_only_logs
//   source signals missing alerts         -> prod_source_signals_missing_alerts
//   rollback set on a generated origin    -> prod_rollback_on_generated_origin
//   migration without rollback            -> prod_migration_without_rollback
//   schema v1 reinterpreted               -> prod_schema_v1
//   bool as float latency                 -> prod_bool_as_float
//   NaN cost                              -> prod_nan_cost
//   bool as int                           -> prod_bool_as_int
//   extra key bearer_token                -> prod_extra_key_bearer_token
//   legacy evidence without the proof     -> prod_the_proof_is_required
//   changed evidence bytes                -> prod_changed_evidence_bytes
//   missing raw evidence                  -> prod_missing_raw_evidence
//
// Not ported: `validate_release_receipt` and its three controls (release
// schema v1, complete 1, result failed). It is the verifier of a finished
// receipt (`verify-production-receipt.py`), not the maker.

const PROD_GATES: [&str; 12] = [
    "functional",
    "promql_oracle",
    "control_failover",
    "load_30m",
    "load_24h",
    "node_failure",
    "pvc_restore",
    "gcs_outage",
    "all_disk_restore",
    "source_fidelity",
    "capacity",
    "delivery",
];

fn sift_production() -> AppFacts {
    let mut app = sift();
    app.production_since = "0.2.0".into();
    app
}

fn production_candidate() -> Value {
    let mut c = sift_candidate();
    c["version"] = json!("0.2.0");
    c["tag"] = json!("sift@0.2.0");
    c
}

fn merge(target: &mut Value, extra: Value) {
    for (k, v) in extra.as_object().unwrap() {
        target[k] = v.clone();
    }
}

struct Prod {
    candidate: Value,
    proof: Value,
    evidence: BTreeMap<String, Vec<u8>>,
    raw_proof: Option<Vec<u8>>,
}

impl Prod {
    fn image() -> String {
        format!("ghcr.io/faberline/sift@{}", digest("root"))
    }

    fn base() -> Value {
        let image = Self::image();
        let cluster = "c".repeat(64);
        let mut proof = json!({
            "schema": "sift.production-acceptance/v2",
            "source_commit": COMMIT,
            "image": image,
            "cluster_identity_sha256": cluster,
            "topology": {"gke_mode": "standard", "store_voters": 3, "control_voters": 3},
            "cleanup": {"status": "clean"},
            "gates": {},
        });
        for name in PROD_GATES {
            proof["gates"][name] = json!({
                "result": "passed",
                "source_commit": COMMIT,
                "image": image,
                "cluster_identity_sha256": cluster,
                "evidence_sha256": "d".repeat(64),
            });
        }
        let g = &mut proof["gates"];
        for (name, seconds) in [("load_30m", 1800_i64), ("load_24h", 86_400)] {
            merge(
                &mut g[name],
                json!({
                    "duration_seconds": seconds,
                    "acknowledged_events": seconds * 10_000,
                    "offered_events_per_second": 10_000,
                    "concurrent_queries": true,
                    "concurrent_alerts": true,
                    "log_query_p95_seconds": 1,
                    "metric_query_p95_seconds": 1,
                    "trace_read_p95_seconds": 0.5,
                    "content_differences": 0,
                    "identity_differences": 0,
                    "incomplete_queries": 0,
                }),
            );
        }
        for name in ["node_failure", "pvc_restore"] {
            g[name]["lost_acknowledged_events"] = json!(0);
        }
        for name in ["control_failover", "pvc_restore", "all_disk_restore"] {
            g[name]["control_state_differences"] = json!(0);
        }
        g["control_failover"]["leader_changes"] = json!(1);
        merge(
            &mut g["gcs_outage"],
            json!({"duration_seconds": 1000, "acknowledged_after_rpo_limit": 0,
                   "collector_pending_preserved": true, "resumed": true}),
        );
        merge(
            &mut g["all_disk_restore"],
            json!({"lost_recent_seconds": 900, "identity_differences": 0}),
        );
        merge(
            &mut g["source_fidelity"],
            json!({"duration_seconds": 1800, "reference_origin": "generated", "differences": 0,
                   "compared_signals": ["logs", "metrics", "traces", "alerts"],
                   "compared_records": {"logs": 100, "metrics": 100, "traces": 100, "alerts": 100},
                   "complete": true, "gcp_rollback_configured": false}),
        );
        merge(
            &mut g["capacity"],
            json!({"measured_samples": 100, "sample_mean_bytes": 1000, "cost_cap_usd": 100,
                   "actual_cost_usd": 90, "capacity_exceeded": false, "pvc_sized_from_samples": true}),
        );
        merge(
            &mut g["delivery"],
            json!({"webhook_p95_seconds": 30, "retry_notification_ids_unchanged": true,
                   "unknown_recovery_notifications": 0, "mute_verified": true, "hold_verified": true}),
        );
        merge(
            &mut g["promql_oracle"],
            json!({"prometheus_version": "3.5.0", "expressions_compared": 22}),
        );
        proof
    }

    /// Change the proof, then write the evidence file of each gate for it.
    fn with(change: impl FnOnce(&mut Value)) -> Self {
        let mut proof = Self::base();
        change(&mut proof);
        let mut evidence = BTreeMap::new();
        if let Some(gates) = proof["gates"].as_object_mut() {
            for (name, gate) in gates.iter_mut() {
                let Some(map) = gate.as_object_mut() else {
                    continue;
                };
                map.remove("evidence_sha256");
                let bytes = serde_json::to_vec(&Value::Object(map.clone())).unwrap();
                map.insert("evidence_sha256".into(), json!(sha256(&bytes)));
                evidence.insert(format!("{name}.json"), bytes);
            }
        }
        Prod {
            candidate: production_candidate(),
            proof,
            evidence,
            raw_proof: None,
        }
    }

    fn good() -> Self {
        Self::with(|_| {})
    }

    fn mem(&self) -> Mem {
        let mem = Mem::default();
        let put = |path: &str, bytes: Vec<u8>| {
            mem.files.borrow_mut().insert(path.into(), bytes);
        };
        put(
            "in/cand.json",
            serde_json::to_vec_pretty(&self.candidate).unwrap(),
        );
        put(
            "in/prod/acceptance.json",
            self.raw_proof
                .clone()
                .unwrap_or_else(|| serde_json::to_vec(&self.proof).unwrap()),
        );
        for (name, bytes) in &self.evidence {
            put(&format!("in/prod/evidence/{name}"), bytes.clone());
        }
        mem
    }

    fn run(&self, mem: &Mem, with_proof: bool) -> Result<receipt::Receipt, receipt::Refusal> {
        receipt::make(
            &sift_production(),
            &Inputs {
                backend: "gcp",
                candidate_manifest: Path::new("in/cand.json"),
                output: Path::new("out/sift-gke-receipt.json"),
                gh_run: None,
                evidence_dir: None,
                gcp: GcpPaths {
                    production: with_proof.then(|| Path::new("in/prod/acceptance.json")),
                    ..GcpPaths::default()
                },
            },
            mem,
        )
    }

    fn make(&self) -> Result<receipt::Receipt, receipt::Refusal> {
        self.run(&self.mem(), true)
    }
}

fn prod_expect(p: &Prod, label: &str, part: &str) {
    match p.make() {
        Ok(_) => panic!("{label}: the negative control was accepted"),
        Err(r) => {
            let text = r.to_string();
            assert!(
                text.starts_with("GKE receipt refused: production receipt refused: "),
                "{label}: {text}"
            );
            assert!(text.contains(part), "{label}: {text}");
        }
    }
}

fn prod_gate(name: &str, field: &str, value: Value, part: &str) {
    let p = Prod::with(|p| p["gates"][name][field] = value);
    prod_expect(&p, &format!("{name}.{field}"), part);
}

#[test]
fn prod_good_run_makes_the_receipt() {
    let made = Prod::good().make().unwrap();
    let r = &made.value;
    assert_eq!(r["schema"], "sift.gke-release-receipt/v2");
    assert_eq!(r["gke"]["backend"], "gcp");
    let run_id = r["gke"]["run_id"].as_str().unwrap();
    assert!(
        run_id.starts_with(&format!("prod-{}-", &COMMIT[..12])),
        "{run_id}"
    );
    assert_eq!(r["gke"]["cleanup"], json!({"status": "clean"}));
    assert_eq!(r["gke"]["functional"].as_object().unwrap().len(), 12);
    assert_eq!(r["production"], Prod::good().proof);
    let ev = r["evidence"].as_object().unwrap();
    assert_eq!(ev.len(), 1);
    assert!(ev["production_acceptance_sha256"].as_str().unwrap().len() == 64);
}

#[test]
fn prod_a_version_before_the_start_needs_no_proof() {
    // 0.1.2 stays on the four gcp files: the production path is not taken.
    let g = Gcp::good();
    let mem = g.mem();
    let mut app = sift();
    app.production_since = "0.2.0".into();
    let made = receipt::make(
        &app,
        &Inputs {
            backend: "gcp",
            candidate_manifest: Path::new("in/cand.json"),
            output: Path::new("out/sift-gke-receipt.json"),
            gh_run: None,
            evidence_dir: None,
            gcp: GcpPaths {
                run: Some(Path::new("in/run.json")),
                images: Some(Path::new("in/images.json")),
                acceptance: Some(Path::new("in/acceptance.json")),
                cleanup: Some(Path::new("in/cleanup.json")),
                production: None,
            },
        },
        &mem,
    )
    .unwrap();
    assert_eq!(made.value["schema"], "sift.gke-release-receipt/v1");
    assert!(made.value.get("production").is_none());
}

#[test]
fn prod_migration_reference_is_accepted() {
    let p = Prod::with(|p| {
        merge(
            &mut p["gates"]["source_fidelity"],
            json!({"reference_origin": "gcp", "gcp_rollback_configured": true}),
        );
    });
    assert!(p.make().is_ok());
}

#[test]
fn prod_each_gate_is_required() {
    for name in PROD_GATES {
        let p = Prod::with(|p| {
            p["gates"].as_object_mut().unwrap().remove(name);
        });
        prod_expect(&p, name, "every production gate is required");
    }
}

#[test]
fn prod_each_gate_must_bind_the_image() {
    for name in PROD_GATES {
        let p = Prod::with(|p| {
            let image = format!("{}bad", Prod::image());
            p["gates"][name]["image"] = json!(image);
        });
        prod_expect(&p, name, "candidate differs");
    }
}

#[test]
fn prod_load_24h_events_short() {
    prod_gate(
        "load_24h",
        "acknowledged_events",
        json!(863_999_999),
        "duration or count",
    );
}

#[test]
fn prod_gcs_outage_acknowledged_after_rpo() {
    prod_gate(
        "gcs_outage",
        "acknowledged_after_rpo_limit",
        json!(1),
        "stop acknowledgements",
    );
}

#[test]
fn prod_all_disk_restore_lost_901_seconds() {
    prod_gate(
        "all_disk_restore",
        "lost_recent_seconds",
        json!(901),
        "all-disk restore",
    );
}

#[test]
fn prod_delivery_unknown_recovery() {
    prod_gate(
        "delivery",
        "unknown_recovery_notifications",
        json!(1),
        "state semantics",
    );
}

#[test]
fn prod_source_duration_1799() {
    prod_gate(
        "source_fidelity",
        "duration_seconds",
        json!(1799),
        "30-minute",
    );
}

#[test]
fn prod_source_origin_unknown() {
    prod_gate(
        "source_fidelity",
        "reference_origin",
        json!("unknown"),
        "reference origin",
    );
}

#[test]
fn prod_source_not_complete() {
    prod_gate(
        "source_fidelity",
        "complete",
        json!(false),
        "source coverage",
    );
}

#[test]
fn prod_source_differences() {
    prod_gate("source_fidelity", "differences", json!(1), "30-minute");
}

#[test]
fn prod_source_records_zero() {
    let zero = json!({"logs": 0, "metrics": 0, "traces": 0, "alerts": 0});
    prod_gate(
        "source_fidelity",
        "compared_records",
        zero,
        "compared records",
    );
}

#[test]
fn prod_source_records_booleans() {
    let flags = json!({"logs": true, "metrics": true, "traces": true, "alerts": true});
    prod_gate(
        "source_fidelity",
        "compared_records",
        flags,
        "compared records",
    );
}

#[test]
fn prod_source_records_only_logs() {
    prod_gate(
        "source_fidelity",
        "compared_records",
        json!({"logs": 100}),
        "compared source counts",
    );
}

#[test]
fn prod_source_signals_missing_alerts() {
    prod_gate(
        "source_fidelity",
        "compared_signals",
        json!(["logs", "metrics", "traces"]),
        "source coverage",
    );
}

#[test]
fn prod_rollback_on_generated_origin() {
    prod_gate(
        "source_fidelity",
        "gcp_rollback_configured",
        json!(true),
        "rollback",
    );
}

#[test]
fn prod_migration_without_rollback() {
    let p = Prod::with(|p| {
        p["gates"]["source_fidelity"]["reference_origin"] = json!("gcp");
    });
    prod_expect(&p, "migration", "rollback");
}

#[test]
fn prod_schema_v1() {
    let p = Prod::with(|p| p["schema"] = json!("sift.production-acceptance/v1"));
    prod_expect(&p, "schema", "acceptance schema");
}

#[test]
fn prod_bool_as_float() {
    prod_gate(
        "load_30m",
        "log_query_p95_seconds",
        json!(true),
        "finite numeric",
    );
}

#[test]
fn prod_nan_cost() {
    let mut p = Prod::good();
    let text = serde_json::to_string(&p.proof).unwrap();
    let text = text.replace("\"actual_cost_usd\":90", "\"actual_cost_usd\":NaN");
    assert!(text.contains("NaN"));
    p.raw_proof = Some(text.into_bytes());
    prod_expect(&p, "nan", "not valid JSON");
}

#[test]
fn prod_bool_as_int() {
    prod_gate(
        "node_failure",
        "lost_acknowledged_events",
        json!(false),
        "wrong type",
    );
}

#[test]
fn prod_extra_key_bearer_token() {
    prod_gate(
        "functional",
        "bearer_token",
        json!("must-not-be-published"),
        "fields differ",
    );
}

#[test]
fn prod_the_proof_is_required() {
    let p = Prod::good();
    let err = p.run(&p.mem(), false).unwrap_err().to_string();
    assert!(err.contains("--production-acceptance is required"), "{err}");
}

#[test]
fn prod_changed_evidence_bytes() {
    let p = Prod::good();
    let mem = p.mem();
    let path = Path::new("in/prod/evidence/load_24h.json");
    let mut bytes = mem.files.borrow()[path].clone();
    bytes.push(b' ');
    mem.files.borrow_mut().insert(path.into(), bytes);
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("load_24h evidence bytes differ"), "{err}");
}

#[test]
fn prod_missing_raw_evidence() {
    let p = Prod::good();
    let mem = p.mem();
    mem.files
        .borrow_mut()
        .remove(Path::new("in/prod/evidence/load_24h.json"));
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("load_24h evidence file is missing"), "{err}");
}

#[test]
fn prod_evidence_data_must_equal_the_gate() {
    // The bytes hash to the proof, but say something else.
    let p = Prod::good();
    let mem = p.mem();
    let path = Path::new("in/prod/evidence/delivery.json");
    let other = serde_json::to_vec(&json!({"result": "passed"})).unwrap();
    let mut changed = p.proof.clone();
    changed["gates"]["delivery"]["evidence_sha256"] = json!(sha256(&other));
    mem.files.borrow_mut().insert(path.into(), other);
    mem.files.borrow_mut().insert(
        "in/prod/acceptance.json".into(),
        serde_json::to_vec(&changed).unwrap(),
    );
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("delivery evidence data differs"), "{err}");
}

#[test]
fn prod_the_acceptance_file_has_limits() {
    let p = Prod::good();
    let mem = p.mem();
    mem.files
        .borrow_mut()
        .insert("in/prod/acceptance.json".into(), vec![b' '; 40_000]);
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("acceptance size"), "{err}");
    mem.files
        .borrow_mut()
        .remove(Path::new("in/prod/acceptance.json"));
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("regular acceptance file"), "{err}");
    mem.files
        .borrow_mut()
        .insert("in/prod/acceptance.json".into(), b"{".to_vec());
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("not valid JSON"), "{err}");
}

#[test]
fn prod_evidence_size_and_json_limits() {
    let p = Prod::good();
    let mem = p.mem();
    let path = Path::new("in/prod/evidence/capacity.json");
    mem.files.borrow_mut().insert(path.into(), Vec::new());
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("capacity evidence size"), "{err}");
    // Bytes that hash right but are not JSON.
    let junk = b"junk".to_vec();
    let mut changed = p.proof.clone();
    changed["gates"]["capacity"]["evidence_sha256"] = json!(sha256(&junk));
    mem.files.borrow_mut().insert(path.into(), junk);
    mem.files.borrow_mut().insert(
        "in/prod/acceptance.json".into(),
        serde_json::to_vec(&changed).unwrap(),
    );
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("capacity evidence is not valid JSON"), "{err}");
}

#[test]
fn prod_the_other_fixed_rules_refuse() {
    // Rules that the Python self-test names through a gate or a field.
    type Change = Box<dyn Fn(&mut Value)>;
    let cases: Vec<(&str, Change, &str)> = vec![
        (
            "source commit",
            Box::new(|p| p["source_commit"] = json!("f".repeat(40))),
            "source commit differs",
        ),
        (
            "image",
            Box::new(|p| p["image"] = json!("x")),
            "candidate image differs",
        ),
        (
            "topology",
            Box::new(|p| p["topology"]["store_voters"] = json!(5)),
            "Standard GKE topology",
        ),
        (
            "mode",
            Box::new(|p| p["topology"]["gke_mode"] = json!("autopilot")),
            "Standard GKE topology",
        ),
        (
            "voters type",
            Box::new(|p| p["topology"]["control_voters"] = json!("3")),
            "control voters",
        ),
        (
            "cluster",
            Box::new(|p| p["cluster_identity_sha256"] = json!("X")),
            "cluster identity",
        ),
        (
            "cleanup",
            Box::new(|p| p["cleanup"]["status"] = json!("leaked")),
            "acceptance cleanup",
        ),
        (
            "cleanup keys",
            Box::new(|p| p["cleanup"]["x"] = json!(1)),
            "cleanup fields differ",
        ),
        (
            "proof keys",
            Box::new(|p| {
                p.as_object_mut().unwrap().remove("topology");
            }),
            "acceptance fields differ",
        ),
        (
            "gate result",
            Box::new(|p| p["gates"]["capacity"]["result"] = json!("failed")),
            "capacity has not passed",
        ),
        (
            "gate cluster",
            Box::new(|p| p["gates"]["capacity"]["cluster_identity_sha256"] = json!("e".repeat(64))),
            "capacity cluster differs",
        ),
        (
            "throughput",
            Box::new(|p| p["gates"]["load_30m"]["offered_events_per_second"] = json!(9_999)),
            "sustained throughput",
        ),
        (
            "concurrent",
            Box::new(|p| p["gates"]["load_30m"]["concurrent_alerts"] = json!(false)),
            "concurrent work",
        ),
        (
            "log latency",
            Box::new(|p| p["gates"]["load_30m"]["log_query_p95_seconds"] = json!(2.5)),
            "log or metric latency",
        ),
        (
            "trace latency",
            Box::new(|p| p["gates"]["load_30m"]["trace_read_p95_seconds"] = json!(1.5)),
            "trace latency",
        ),
        (
            "content",
            Box::new(|p| p["gates"]["load_30m"]["content_differences"] = json!(1)),
            "exact data comparison",
        ),
        (
            "incomplete",
            Box::new(|p| p["gates"]["load_30m"]["incomplete_queries"] = json!(1)),
            "incomplete queries",
        ),
        (
            "node loss",
            Box::new(|p| p["gates"]["node_failure"]["lost_acknowledged_events"] = json!(1)),
            "acknowledged data loss",
        ),
        (
            "control state",
            Box::new(|p| p["gates"]["pvc_restore"]["control_state_differences"] = json!(1)),
            "control mismatch",
        ),
        (
            "leader",
            Box::new(|p| p["gates"]["control_failover"]["leader_changes"] = json!(0)),
            "no control leader change",
        ),
        (
            "outage short",
            Box::new(|p| p["gates"]["gcs_outage"]["duration_seconds"] = json!(900)),
            "stop acknowledgements",
        ),
        (
            "outage pending",
            Box::new(|p| p["gates"]["gcs_outage"]["resumed"] = json!(false)),
            "collection or recovery",
        ),
        (
            "restore negative",
            Box::new(|p| p["gates"]["all_disk_restore"]["lost_recent_seconds"] = json!(-1)),
            "all-disk restore",
        ),
        (
            "samples",
            Box::new(|p| p["gates"]["capacity"]["measured_samples"] = json!(0)),
            "real sample measurement",
        ),
        (
            "cost",
            Box::new(|p| p["gates"]["capacity"]["actual_cost_usd"] = json!(101)),
            "cost cap",
        ),
        (
            "capacity",
            Box::new(|p| p["gates"]["capacity"]["capacity_exceeded"] = json!(true)),
            "PVC sizing",
        ),
        (
            "webhook",
            Box::new(|p| p["gates"]["delivery"]["webhook_p95_seconds"] = json!(61)),
            "notification latency",
        ),
        (
            "prometheus",
            Box::new(|p| p["gates"]["promql_oracle"]["prometheus_version"] = json!("3.4.0")),
            "Prometheus oracle",
        ),
        (
            "expressions",
            Box::new(|p| p["gates"]["promql_oracle"]["expressions_compared"] = json!(21)),
            "Prometheus oracle",
        ),
    ];
    for (label, change, part) in cases {
        let p = Prod::with(|p| change(p));
        prod_expect(&p, label, part);
    }
}

#[test]
fn prod_a_candidate_version_that_is_not_a_number_is_refused() {
    let mut p = Prod::good();
    p.candidate["version"] = json!("0.2.x");
    let err = p.make().unwrap_err().to_string();
    assert!(err.contains("version"), "{err}");
}

#[test]
fn prod_gate_evidence_hash_must_be_a_sha256() {
    let p = Prod::good();
    let mem = p.mem();
    let mut changed = p.proof.clone();
    changed["gates"]["capacity"]["evidence_sha256"] = json!("zz");
    mem.files.borrow_mut().insert(
        "in/prod/acceptance.json".into(),
        serde_json::to_vec(&changed).unwrap(),
    );
    let err = p.run(&mem, true).unwrap_err().to_string();
    assert!(err.contains("capacity evidence hash"), "{err}");
}
