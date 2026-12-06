# Test coverage

Standard S8. State: **active since 2026-11-10** in `aw`; the other
repositories adopt it one at a time (see [Rollout](#rollout)). The checker is
the coverage action, `.github/actions/coverage` in `aw`; see the
[definition](README.md#what-a-standard-is).

## Why

Agents write almost all of the code. A test is the only proof that a line
does what the spec says. Coverage shows the lines that no test runs.

- **Target: 100 % line coverage** in every Rust repository.
- **Ratchet now.** No repository reaches 100 % today, so there is no fixed
  threshold. Each repository measures its value once. After that, a change
  cannot lower it, and a change that raises it records the new value.
- **Features first.** Tests for old code come as `p2` issues, one file at a
  time (see [The work](#the-work)). `p0` and `p1` work goes first.

## What is measured

- Line coverage from `cargo llvm-cov` over the workspace tests that
  `cargo test` runs: unit tests and the `tests/` integration tests.
- `cargo llvm-cov` does not count the files under `tests/`, `examples/` and
  `benches/`, or the dependencies.
- e2e suites on GKE do not count yet. A file that only e2e can run is an
  [exclude](#excludes) with that reason.
- The value is the covered lines divided by all lines of the counted files,
  times 100, rounded down to two decimals.
- A line is covered when a test of any test binary runs it. The action
  merges the binaries itself; see [The order of the test
  binaries](#the-order-of-the-test-binaries).

## The baseline

The baseline is in the repository's `aw.toml`:

```toml
[standards.coverage]
line = 81.24   # the measured value when it was last raised
target = 100   # fixed
```

## The CI job

The job is a `test-*` job of the [CI stages](ci.md). It runs the same tests
as a `test-workspace` job, so it can replace that job. It does the
repository's own setup first, as any `test-*` job does.

```yaml
  test-coverage:
    name: "test: workspace, coverage"
    needs: [lint]
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
      - uses: dtolnay/rust-toolchain@4360b52568e2003a75bf9bc1d59f33a8e3fc893c # stable
        with:
          toolchain: 1.99.1
          components: llvm-tools-preview
      - uses: Swatinem/rust-cache@6323deb102c322ba6fcbdcafc7e3dddab59af2b6 # v2.9.2
      - uses: taiki-e/install-action@5488ac5a951645ce95062214902ac4b6bc1a1037 # v2.87.32
        with:
          tool: cargo-llvm-cov@0.9.1
      - run: cargo llvm-cov --workspace --locked --json --summary-only --output-path target/coverage.json
      - uses: faberline/aw/.github/actions/coverage@<aw commit SHA> # S8
        with:
          summary: target/coverage.json
```

- Add `--all-features` or `--features` when the repository's tests need
  them.
- The action needs `bash`, `jq`, `gh` and `python3` 3.11 or later. The
  GitHub Ubuntu runners have them.
- The action reads the profile data and the test binaries that
  `cargo llvm-cov` leaves in `target/llvm-cov-target`, with the `llvm-cov`
  of the toolchain (`llvm-tools-preview`). Run the action in the same job,
  after `cargo llvm-cov`. Set the input `llvm-cov-target` when the directory
  is not in the Cargo target directory.
- On a pull request the action reads `aw.toml` of the base branch with the
  job's token (`contents: read`).
- The action writes a report to the job summary: the checks and the ten
  files with the most uncovered lines. It keeps the data as the artifact
  `coverage` for 30 days: `coverage-summary.json` (the data that the checks
  use), `coverage-summary-cargo.json` (the `cargo llvm-cov` output) and
  `coverage-report.json` (the checks).

## Checks

| ID | Check |
|---|---|
| COV1 | `aw.toml` has `[standards.coverage]` with a number `line` and `target = 100`. When it fails, the detail gives the measured value to write. |
| COV2 | Every `[[standards.coverage.exclude]]` has a `path` and a `reason`. |
| COV3 | The measured value is at least `line` minus 0.1. The 0.1 is for test noise, for example a branch that a thread race runs only sometimes. |
| COV4 | The measured value is at most `line` plus 0.5. It never fails, it only warns, and the detail gives the new `line`. A feature pull request does not edit `line`: parallel pull requests that all raised the same line conflicted with each other (aw#551). A `test(coverage):` issue raises `line`. |
| COV5 | On a pull request, `line` is at least `line` on the base branch. Skipped on a push and when the base branch has no `line`. |
| COV6 | On a pull request, the measured value is at least the measured value of the base commit minus 0.1. Skipped when the base commit has no recorded value. |

The checks compare values in whole hundredths (two decimals). A value that is
equal to the limit passes. A value that is 0.01 below the limit fails.

A failed check fails the job, and `gate` fails with it. A warning does not.

The ratchet stays strict without a number in each pull request. `line` never
goes down (COV5 against the base branch). A pull request cannot measure less
than `line` minus 0.1 (COV3), and cannot measure more than 0.1 less than its
base commit (COV6), so `line` may lag behind `main` without a loophole.
Only the raise moved: from every feature pull request to the one coverage
issue, so there is one writer of the line.

COV6 reads the base value from a check run annotation. Every run writes the
annotation `measured=<value>` with the title `aw-coverage` (a
`::notice` workflow command, last step of the action). A pull request reads
it from the base commit, or from one of its 4 parents, with
`.github/actions/coverage/base-measured.sh`. The check runs and annotations
of a public repository are readable with the job token: the job needs no
`actions: read` and no artifact download. A repository must pin the action
at an `aw` commit with COV6 to get it. Until `main` has run once with it, the
check is skipped.

### The change per file

A cloud run cannot download the `coverage` artifact, so the action also
records the files in check run annotations (`files.sh`):

- `aw-coverage-files`: each counted file with an uncovered line, as
  `<uncovered> <lines> <file>`, in at most 8 parts `part <i>/<n>`. A
  repository with more data records `not recorded` instead.
- `aw-coverage-change`: on a pull request, the files whose number of
  uncovered lines differs from the base commit, the largest rise first, at
  most 20.

The job log and the job summary have the same table with at most 50 files.
There is no change when the base commit has no complete `aw-coverage-files`
data. This is a report only; it fails no check. Read the annotations with
`gh api repos/<owner/name>/check-runs/<id>/annotations`.

### The order of the test binaries

`cargo llvm-cov` gives all the test binaries to one `llvm-cov` call, sorted
by path. A function that is in more than one binary has one record in each
of them, and `llvm-cov` keeps only the record of the first binary. A binary
that links a function and does not call it has a record with no executed
line. So a line that a test runs can count as not covered.

The path of a binary contains a hash. The hash changes with each change of
`Cargo.lock`, of a dependency or of the toolchain. Then the order changes,
and the value changes with it, with no change of a test. In `kit` the same
tests gave 98.37 and 98.26, and COV6 failed a pull request that changed
only `Cargo.lock` (faberline/aw#826). The build cache has no effect.

The action removes this with `.github/actions/coverage/stable.py`, before
the checks:

- It reads each binary alone with `llvm-cov`.
- The records that start at the same place in the same file are one group:
  one function in many binaries, and all the instances of one generic
  function. The covered lines of a group are the largest value in the group.
  This is the rule of `llvm-cov` for the instances of a generic function.
- A file is the sum of its groups. A file keeps the value of
  `cargo llvm-cov` when that value is larger, so the result is never below
  the value of `cargo llvm-cov`, in any order.
- The files and their line counts stay as `cargo llvm-cov` wrote them, so
  the filters of `cargo llvm-cov` and the excludes stay in effect.

The job log has one line with the number of lines that the merge added. If
the script cannot run, for example when the directory does not exist, the
job continues with the value of `cargo llvm-cov` and writes the warning
`aw-coverage-order`. Then the value can change with the order again.

A repository gets the stable value when it pins the action at an `aw`
commit that has `stable.py`. The first run on `main` with that commit can
measure more than before; no run measures less. The baseline, the tolerance
and the excludes do not change.

### On a laptop

The scripts are `.github/actions/coverage/stable.py` and `check.sh`.
`check.sh` prints the report as JSON:

```bash
cargo llvm-cov --workspace --locked --json --summary-only --output-path target/coverage.json
python3 <aw checkout>/.github/actions/coverage/stable.py target/coverage.json target/llvm-cov-target target/coverage-stable.json
bash <aw checkout>/.github/actions/coverage/check.sh target/coverage-stable.json aw.toml
```

Use the Cargo target directory of the run in place of `target`. On macOS the
order had no effect in `kit`; on the Linux runners it has.

## Excludes

An exclude takes files out of the count. It is the exception path of this
standard. The checker reads it and the report shows it.

```toml
[[standards.coverage.exclude]]
path = '^src/main\.rs$'    # a regex on the path from the repository root
reason = "three lines that call app::run; the it tests run the binary"
```

An exclude is allowed only for code that a unit or integration test cannot
run:

- a thin entry point, for example `main.rs`;
- generated code;
- code for another platform than the CI runner;
- code that only an e2e suite can run, until e2e coverage counts.

"Hard to test" is not a reason. Put the hard part behind a port of the
[layers](rust-layout.md) and test it with a fake. The report lists each
exclude that a pull request adds, and review checks its reason.

## The work

The [aw-worker skill](../../plugins/faberline/skills/aw-worker/SKILL.md) does
this in the pipeline:

- **plan.** When the repository has `[standards.coverage]` and no open issue
  whose title starts with `test(coverage):`, the planner opens one. It takes
  the file with the most uncovered lines from the newest `coverage` artifact
  of `main`. Triage gives it `p2`. So each repository has at most one
  coverage issue at a time.
- **tdd.** New and changed code comes with tests that run its lines. A
  coverage issue adds tests only and does not change behavior; a bug that a
  new test finds is a new issue. A feature change does not edit `line` (COV4
  only warns). A coverage issue sets `line` to the value that COV4 names.
- **review.** A lower `line` or an exclude that this page does not allow is
  a finding.

Diff coverage, the coverage of only the changed lines, is not checked now.
It can become a check when the totals are near 100 %.

## Rollout

Each repository adopts S8 in one pull request: the `test-coverage` job,
`[standards.coverage]` with the measured `line`, and any exclude with its
reason.

| Order | Repository | State, 2026-11-10 |
|---|---|---|
| 1 | `aw` | adopted: 81.24 % (macOS measure; CI may differ a little) |
| 2 | `lumen` | next |
| 3 | `core`, `som`, `nlp`, `defer`, `reach`, `tape`, `relay`, `keep`, `sift` | after `lumen` |
| — | `surface` | paused |
