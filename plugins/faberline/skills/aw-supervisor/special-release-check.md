# aw-supervisor: Release checks: G71, G75, G76, G78, G92, G93 and G104

This file is part of the `aw-supervisor` skill. `SKILL.md` says when to read it.
The rules keep their numbers and their text. The Extra rules of `SKILL.md` apply to them.

### An empty queue is not `正常` (G71)

A repository can have no open issue in any stage. The routines then have nothing to do. This does not mean that the product is done (evidence, 2026-11-28: faberline/aw#756).

The queue is empty when no open issue of `<target>` has the label `stage:spec`, `stage:tdd` or `stage:review`. Count the issues with `blocked` too.
When each open stage issue has `blocked`, the queue is not empty: the cause is the block. Follow G10 and G53, and do not use this rule. There is one exception.

The exception: the queue is also empty for this rule when each open stage issue has `blocked` and each of its blocks waits only for one of these:

- a release, a tag or a milestone of `<target>` itself that does not exist yet. Read the tag, the release or the milestone in this pass (G52);
- an owner decision whose answer says that the issue opens again after such a release.

Read the newest `Waits for:` line or `blocked` comment of each issue. When one issue also waits for another thing (an issue, a pull request, a run, a payment, a decision with no such answer, a thing in another repository, or a thing that you cannot read), the exception does not apply: follow G10 and G53. In the exception, change no label of the blocked issues. Name each of them on the board with what it waits for, and do the steps below, with the same 14 day check of step 3.
Evidence, 2026-12-04: faberline/rsqlite had one open stage issue, faberline/rsqlite#33, `blocked` until after the first release, which did not exist. The board said that this rule did not apply. The desk opened faberline/rsqlite#185 (release readiness check) by hand (faberline/aw#824).

Use this rule in each full run. A quick run changes only the `更新：` time, so the line `總結：空佇列` of the last full run stays.

1. Write `總結：空佇列` on the board, never `總結：正常`. A red `main` or an other root cause still makes it `總結：異常`.
2. Write the cause under `## 根因`, with what you read in this pass: the count of open issues and open pull requests, the open milestones with their open counts, the version in `Cargo.toml` on the default branch, and the newest tag or release (`gh api repos/<target>/releases/latest`, `gh api "repos/<target>/tags?per_page=1"`). Say in one line whether finished work on `main` is in a release.
3. Look for a release readiness issue: `gh api "repos/<target>/issues?state=all&per_page=100&sort=updated&direction=desc"`, and keep the issues whose title starts with `release readiness` (any case). Skip pull requests.
   - One is open: link it on the board and open nothing (G15, G32). When it has no stage label, that is a finding for the desk.
   - None is open, and none was closed in the last 14 days (`closed_at`, from `date -u`): do step 4.
   - One was closed in the last 14 days: do step 5.
4. Open one issue in `<target>`. Write the body to a file and post it from that file (G26). The body has:
   - the title `release readiness: check main against the internal-use bar and name the release path`;
   - one first line `supervisor, <date>:` with the facts of step 2;
   - the nine points of the internal-use bar, each to be answered as met or not met, with the evidence (a test name, a workflow job, a file path): 1. it installs, and a test runs the documented install path; 2. it loses no data, and backup and restore have a test; 3. high availability with a fixed 3 replicas, with a failover test; 4. security (auth, TLS, audit); 5. it can be observed (metrics, logs, a health endpoint); 6. it can be upgraded (an upgrade test from the last tag, or a written reason why there is none); 7. a stable API (a compatibility test of the public surface); 8. quality gates (the `gate` job, the coverage ratchet, the dependency audit); 9. it uses the current `core` tag;
   - the work: one new issue for each point that is not met (`stage:spec`, with a priority label), and one comment with the release path: the next version, the workflow that makes the candidate, and each step that costs money, with a number in TWD;
   - the line `Waits for: none`, alone on its line;
   - these acceptance criteria: the spec signal holds the table of nine points with evidence, read on the newest `main`; each point that is not met has an open issue, and the spec reports `split` with their numbers; when all nine are met, the spec says so and names the release path; no test, threshold or timeout is weakened; no paid run; no tag.

   Add the labels `stage:spec`, `agent:claude` and `p2`. Read the issue back (G26). Write one line on the board under `這一輪做了什麼`, with the link.
   Use faberline/keep#278 as the example of the text. Do not copy its facts.
5. The check is done. Read the closed release readiness issue, its signals and its children.
   - A child issue is open, or a point is not met and has no issue: the check has a gap. Write it on the board. For a point with no issue, open one `decision` item of type `中控可決定` that names the point.
   - All nine points are met, or each gap is closed, and only a paid step or a tag is left: first read `main` with G73. When its state is "not known" or red, open nothing in this run. When it is green, do the two free checks of G75 and the three free checks of G92. When one of them fails, open the issue that G75 or G92 names and no `decision` item. When all pass, open one `decision(<repo>)` issue in faberline/aw (search first, G15). Its type is `類型：需要使用者`, with the label `needs-human` (step 8): a paid run, a tag and a release are never a supervisor action (G54, "Never in G54"). The item gives the release path of the readiness issue, each paid step with its number in TWD and the place where that number is written (`shown: <link>`), and the tag. When no number in TWD is written, write `cost: not shown` and name the workflow. Do not estimate a number yourself.
   - Nothing is left (the release exists): write that on the board. This rule opens no other issue.

Never start a paid run, a `workflow_dispatch`, a tag or a release under this rule. Open at most one release readiness issue for `<target>` in 14 days.
To open the issue of step 4 costs nothing and changes no product direction, so it needs no `decision` issue.
The routine prompt must list the G71 issue and its three labels. For the exception above, the G71 sentence of the prompt must also name a queue in which each stage issue waits for a release of `<target>`. Without them, open the issue with no labels and send the label change to the desk as a `中控可決定` item.

### Two free checks before a release decision (G75)

A `decision` item that asks the owner for a paid acceptance run or a release tag says that the release is ready. Two facts that cost nothing to read were false when the owner approved, and each one stopped the release after the approval (evidence, 2026-11-28 and 2026-11-29: faberline/aw#762).

Use this rule after G73 says that `main` is green, and before you open or update a `decision(<repo>)` item for a paid step or a tag of a release (G71 step 5, and each other path to such an item). Read all facts on the newest commit of the default branch, in this pass (G14).

(a) The version has no tag.

1. Read the version in `Cargo.toml` on the default branch (`[workspace.package]` or `[package]`).
2. Read the tags: `gh api "repos/<target>/tags?per_page=100" --jq '.[].name'`.
3. The check fails when a tag is `<version>`, `v<version>` or `<name>@<version>`, for example `defer@0.4.13`.
4. When it fails, open one issue in `<target>`, or reuse the open one (search the open issues for the version first, G43). Its title is `release: move the version in Cargo.toml from <version> to the next version`. Its body has: the version, the tag and its commit; the workflow that refuses the old version, when you read one; `Waits for: none`, alone on its line; and these acceptance criteria: the version in `Cargo.toml` and in `Cargo.lock` has no tag; the release notes or the changelog of the repository name the new version, when the repository has such a file; no tag; no paid run; no test, threshold or timeout changes. Add the labels `stage:spec`, `agent:claude` and `p1`.

(b) The acceptance workflow is ready.

Read the workflow file of each paid step that the release path names, for example `.github/workflows/gke-acceptance.yml`.

1. The aw revision is the same as in `ci.yml`. Collect each aw pin of the paid workflow and of `ci.yml`, as in G67 step 1: a `--rev`, a `uses: faberline/aw/...@<ref>`, an `aw-ref:` input, and the `ref:` of a checkout of `faberline/aw`. The check fails when the paid workflow names a commit that `ci.yml` does not name. This is a G67 finding: write the pins in the one G67 issue of the repository (open it when none is open), and say there that a release step waits for it. Do not open a second issue (G15). That issue lists every aw pin of every workflow file of `<target>`, not only the pins of the paid workflow and of `ci.yml`, in both forms (`uses: faberline/aw/...@<sha>` and `ref: <sha>` in a checkout of `faberline/aw`). Its acceptance criteria say that all of them name one commit after the change. Do not open an issue that moves the pin of one file only (evidence, 2026-11-29: faberline/aw#775).
2. The workflow has a run on record: `gh api "repos/<target>/actions/workflows/<file>/runs?per_page=1" --jq .total_count`. A count of 0 does not fail the check, but the `decision` item must then say `first run of <file>` under the facts, with the count.
3. The receipt command is documented. The receipt is the file that records the result of the paid run for the release workflow. A document or a workflow of `<target>` on the default branch must name the exact command that makes it, with its inputs. Check that the command exists in `aw --help` when it is an `aw` command. The check fails when you find no such text. Then open one issue in `<target>`, or reuse the open one (G43): title `release: document the receipt command of <file>`, the facts, `Waits for: none`, and the acceptance that one named document gives the command and each input. Add the labels `stage:spec`, `agent:claude` and `p1`.

When a check fails, do not open the `decision` item in this run. Write one board line for each failed check, with the link of its issue, under `這一輪做了什麼`. Do both checks again in the run after each of these issues is closed.
When both checks pass, write them under the facts of the `decision` item: the version, the newest tag, the aw revision of the paid workflow and of `ci.yml`, the run count, and the place of the receipt command.
A documented receipt command does not show that the receipt can be made. Before the item says that the release or the receipt is ready or costs nothing, list each input file of the command and the artifact that holds it (G104, below).
When the `decision` item is already open and a check fails, do not close it. Open the issue, and post one comment on the decision with the failed check and the issue link. This is not a new question for the owner (G74).
Never dispatch a workflow, start a paid run or make a tag under this rule.
The routine prompt must list the G75 issue and its three labels. Without them, open the issue with no labels and send the label change to the desk as a `中控可決定` item.

### `p1` and `expedite` for an issue that an approved release step waits for (G76)

The owner can approve a paid run or a release, and one free issue can still stand before it. That issue then has a normal priority, and a stage in backpressure (G40) does not take it. The supervisor may not change a priority label (G36), so the desk set the labels by hand (evidence, 2026-11-28 and 2026-11-29: faberline/aw#767, faberline/defer#321 and faberline/keep#285. The desk set `p1` and `expedite` on each one).

You set the labels yourself when all of these are true. Read each one in this pass (G19, G24):

1. A `decision(<repo>)` issue in faberline/aw is open, its item asks for a paid run or a tag of a release of `<target>`, and the read of G74 gives a time for `answered_at`.
2. The desk comment with the answer says that the step is approved. An answer that refuses the step, or that picks "do not release", does not count.
3. The body of the decision, or a comment on it that starts with `desk`, names the issue with its number, and says that the approved run, the candidate or the tag starts after that issue is merged or closed. An issue that you only think the release needs does not count: open it under G75 or propose it under "A release blocker (expedite by decision)".
4. The issue is open, it is in `<target>`, and it has a `stage:*` label and no `blocked` label.

Then, on that issue only:

- Change `p2` or `p3` to `p1`. Add `p1` when the issue has no priority label. Do not change `p0`.
- Add `expedite`.
- Post one comment: `supervisor <repo>, <date>: p1 and expedite, because the approved release step <decision link> waits for this issue`.
- Read the labels back (G26). Write one line on the board under `這一輪做了什麼`, with both links.

This rule has limits:

- It does not apply before the owner's answer. Before the answer, "A release blocker (expedite by decision)" applies, and the desk adds the label.
- It changes no `stage:*` or `agent:*` label, and it does not remove `blocked`. A blocked issue goes to G10 and G53.
- At most 3 issues for one decision. When the decision names more, set the labels on none of them and send the list to the desk as a `中控可決定` item.
- Do not lower a priority, and do not remove `expedite`, under this rule. After the release, the desk removes them when they are still there.

The routine prompt must list the G76 label writes. Without them, G76 does not run: send the label change to the desk as a `中控可決定` item, with the exact labels.

### A merged fix of a user report that no release holds (G78)

A user who installs a released version reports a defect. The pipeline merges the fix and closes the report. No release holds the fix, and no open issue asks for one, so the reporter still installs the old version (evidence, 2026-11-29: faberline/aw#773).

A user report is an issue of `<target>` whose author is a person from outside: `user.type` is `User`, and `author_association` is not `OWNER`, `MEMBER` or `COLLABORATOR`. Such an issue usually has the label `expedite`, but the label is not necessary.

Use this rule in each full run, not in a quick run. Read each fact in this pass (G14).

1. Read the newest tag and its time: `gh api "repos/<target>/tags?per_page=1"`, then `gh api repos/<target>/commits/<sha> --jq .commit.committer.date`. Read the version in `Cargo.toml` on the default branch. When the repository has no tag, use the time of its first commit.
2. List the closed issues that changed after that time: `gh api "repos/<target>/issues?state=closed&since=<tag time>&per_page=100"`. Skip pull requests. Keep the issues that pass the author test above.
3. For each report, find the fix:
   - `state_reason` is `completed`: the fix is the merged pull request whose body has the line `Closes #<n>`. Find it in `gh api repos/<target>/issues/<n>/timeline` (the `cross-referenced` events whose source is a merged pull request), and read the pull request to check the line and `merged_at`.
   - `state_reason` is `not_planned`: find the children as in G77, steps 2 to 4 (the `Replaced by:` list of the newest split signal, and the `<!-- aw:child parent=<n> -->` line of each child). A child that was split again is replaced by its own children. Find the fix of each closed child in the same way. Keep each child that is open, with its labels.
   - A report that was closed as not planned with no split signal has no fix. Skip it.
4. The rule applies when one fix or more has a `merged_at` time that is later than the tag time. When no fix is later, stop: this rule opens nothing.
5. Search for a release issue: `gh api "repos/<target>/issues?state=all&per_page=100&sort=updated&direction=desc"`, and keep the issues whose title starts with `release: publish` (any case). Skip pull requests.
   - One is open with a `stage:*` label and no `blocked` label: it asks for the release. Link it on the board and open nothing (G15, G32). When a fix of step 4 is not in its body, post one comment there with the new reports and their pull requests.
   - One with the exact title of step 6 is open and has `blocked`: open nothing. Follow G10 and G53 for the block.
   - One with the exact title of step 6 was closed in the last 14 days (`closed_at`, from `date -u`): open nothing. Write one board line with its link and its `state_reason`. When no tag is newer than its close time for a second full run, put the item in a `decision` issue of type `中控可決定`.
   - Otherwise: do step 6. An open `release: publish` issue with an other title and with `blocked` does not stop this rule: name it in the body of the new issue, with its block reason.
6. Open one issue in `<target>`. Write the body to a file and post it from that file (G26). The title is `release: publish the fixes of the user reports`. The body has, in this order:
   - one first line `supervisor <repo>, <date>:` with the newest tag, its time, the version in `Cargo.toml` on the default branch, and the newest commit of the default branch;
   - `## User reports`: one line for each report, with its number, its title, and each fix pull request with its merge date. For a report that was split, one line for each child below it;
   - `## Not merged yet`: each open child of step 3, with its labels. Below each one, on its own line, write `Prerequisites of the child:` and the issues that the `Waits for:` line of its body names, each with its state. Do not copy the words `Waits for:` there: `aw` reads each line of a body that has these words as a prerequisite of the issue itself, and the release issue would then wait for the prerequisites of a child. A blocked child with no such line gets its block reason in one sentence. Write `none` when no child is open;
   - `## Free steps`: the change of the version in `Cargo.toml` and `Cargo.lock` when the version already has a tag (the read of G75, check (a)); the release notes or the changelog, when the repository has such a file; and each release candidate step that costs nothing, with the name of its workflow file;
   - `## Paid steps (each one needs the owner's approval)`: each step that starts a paid run, with the name of its workflow file, and its cost in TWD with the place where that number is written (`shown: <link>`): a cost line of the last run of that workflow, the `status(<repo>)` issue, or a cost table of the repository. When no number in TWD is written, write `cost: not shown`. Do not estimate a number yourself. The tag and the publish step are in this list too, with the words `needs the owner's approval`;
   - the line `Waits for: none`, alone on its line. It is the only line of the body with the words `Waits for:`, and no `#<number>` is on it. The spec run decides whether the release waits for an open child;
   - these acceptance criteria: the spec signal names the version to publish and each report that it holds; an open child of the list is in that version, or the signal says why the release does not wait for it; the free steps are done by pull requests; each paid step and the tag are in one `decision(<repo>)` item for the owner, with the number in TWD, after the checks of G73 and G75 pass; a comment on each report names the release that holds its fix, after that release exists; no test, threshold, coverage line or timeout changes; no paid run and no tag without the owner's approval.

   Add the labels `stage:spec`, `agent:claude` and `p1`. Do not add `expedite`. Read the issue back (G26). Write one line on the board under `這一輪做了什麼`, with the link.

This rule has limits:

- Open at most one such issue for `<target>`. Do not open an issue for the version change alone when this issue names it (G15). The G75 issue is for a `decision` item that is ready except for that fact.
- Never dispatch a workflow, start a paid run, spend money, push a tag or make a release under this rule. Do not open the `decision` item in the same run: the spec run of the new issue names the path first.
- Do not post a comment on a user report under this rule, and do not open a closed report again.
- A report whose fix is in the newest tag is done. Do not list it.

To open this issue costs nothing and changes no product direction, so it needs no `decision` issue.
The routine prompt must list the G78 issue and its three labels. Without them, open the issue with no labels and send the label change to the desk as a `中控可決定` item.

### The paid workflow has the test environment, the render check and the failure log (G92)

A paid run can fail on a gap that a free read finds before the run (evidence, 2026-12-03: two paid runs failed, and the desk found both causes, not the supervisor).

- faberline/tape run 47011532545 (faberline/tape#278, faberline/aw#799): `ci.yml` runs `scripts/ci/fetch_previous_tape.sh` and sets `TAPE_PREVIOUS_BIN` before its test jobs. The job `verify exact Tape release gates` of `tape-release-candidate.yml` runs the same `cargo test` lines without them.
- faberline/sift run 47011824094 (faberline/sift#489): the overlay `k8s/overlays/gke-single-node` sets `spec.logs.agent: disabled`, and single-node renders no metric agent, but phase G1 waits for logs and metrics from the agents. The dry run ran only the cost guard, so no free check rendered the overlay. The reason of the failure was only in the evidence artifact, so the supervisor could not read it.

Use this rule in two cases. Read all facts on the newest commit of the default branch, in this pass (G14):

- After G73 says that `main` is green, and before you open or update a `decision(<repo>)` item for a paid acceptance run, a paid candidate run or a tag of a release. Do it together with the two checks of G75.
- In a full run, when a `decision(<repo>)` issue in faberline/aw is open and asks for a paid run of `<target>`.

Read the workflow file of each paid step that the release path names, and `ci.yml`. Download each one with `gh api "repos/<target>/contents/.github/workflows/<file>" -H 'Accept: application/vnd.github.raw' > <scratch>/<file>`.

(a) The same test environment as `ci.yml`.

1. Run `aw ci paid-env --ci <scratch>/ci.yml --paid <scratch>/<paid file>`. It reads the two files and starts nothing. It compares each test step of `ci.yml` (`cargo test`, `cargo nextest`, `cargo llvm-cov`) whose test line the paid workflow also runs. For each one it lists each env name and each `scripts/...` setup file that the `ci.yml` step has and the paid workflow does not have: from an `env:` map, from a write to `$GITHUB_ENV`, or from an earlier step of the job. Exit 0: nothing is missing. Exit 1: read `missing`.
2. Verify each item of `missing` in both files (G14). An item that the paid workflow gives in another way, for example a script that it calls sets the name, is not a gap: write the line that gives it.
3. Read the lines of `unmatched_ci_tests` too. When the paid workflow runs the same tests in another form (a script, a test binary, a `--no-run` build), compare the setup of those steps by hand, as in step 2.
4. The check fails when one item is still missing.

(b) A free check renders the paid overlay.

This check is for a paid workflow that deploys a rendered configuration (a kustomize overlay, Helm values, a manifest) and then runs phases or tests on it.

1. Find the overlay or the values file that the paid workflow deploys, and the phases or tests that it selects.
2. Find a free check of that render: a job of `ci.yml`, or a step of the dry run of the paid workflow (the run that uses no paid node, for example an input `dry_run`). It must render the same overlay and fail when a selected phase needs a component that the render does not have (for example a log agent or a metric agent).
3. The check passes when that step exists and its newest run on the default branch passed. Name the job, the step and the run.
4. The check fails when no such step exists, or when the dry run only runs a cost guard. Do not start the dry run yourself: a `workflow_dispatch` is never a supervisor action.

(c) The reason of a failure reaches the job log.

1. Read the steps of the paid workflow that run the phases or the tests.
2. The check passes when a failed phase or test prints its reason to the job log: the output goes to the log (or through `tee`), or a step that runs on failure prints the failure file or writes an `::error::` line.
3. The check fails when the reason goes only to a file or to an uploaded artifact. A failed paid run whose job log has no reason is proof: name the run and the artifact.

When a check fails:

- Open one issue in `<target>` for each failed check, or reuse the open one (search first, G15, G43). Titles: `ci: <paid file> lacks the test environment of ci.yml (<names>)`, `ci: a free check renders <overlay> for the phases of <paid file>`, `ci: <paid file> prints the reason of a failed phase to the job log`.
- The body has the facts with the file, the job, the step and the line of each file, the report of `aw ci paid-env` when it ran, `Waits for: none` alone on its line, and these acceptance criteria: the paid workflow gives each item, or a free check renders the overlay and fails on a missing component, or the job log prints the reason of a failed phase or test; the check runs in `ci` or in the dry run, at no cost; no paid run; no test, threshold, coverage line or timeout changes.
- Add the labels `stage:spec`, `agent:claude`, `p1` and `expedite`. The next paid run waits for this issue.
- Do not open the `decision` item in this run. When it is already open, do not close it: post one comment on it with the failed check and the issue link, and say that the next paid run waits for that issue. This is not a new question for the owner (G74).
- Write one board line for each failed check, with the link, under `這一輪做了什麼`. Do the checks again in the run after each issue is closed.

When all checks pass, write them under the facts of the `decision` item, next to the facts of G75: the exit of `aw ci paid-env` and the matched test lines, the free render check with its run, and the step that prints the failure reason.
Never dispatch a workflow, start a paid run, rerun a paid job or change a workflow file under this rule.
The routine prompt must list the G92 issue and its four labels. Without them, open the issue with no labels and send the label change to the desk as a `中控可決定` item.

### The cause of a failed paid release run gets `expedite` (G93)

A failed paid run of a release uses the owner's approval. The next paid ask waits for the issue that fixes the cause. When that issue has only `p1`, a stage in backpressure (G40) takes it late (evidence, 2026-12-03: faberline/aw#817. The supervisor opened faberline/sift#489 for run 47011824094 and faberline/tape#279 for run 47011532545 with `p1` and without `expedite`. G76 did not apply, because the failed run had used the approval. The desk added `expedite`).

Use this rule when all of these are true. Read each one in this pass (G14, G19, G24):

1. A run of a paid release workflow of `<target>` failed: a release candidate workflow or an acceptance workflow (for example `gke-acceptance.yml`, `<repo>-release-candidate.yml`, `<repo>-single-node-acceptance.yml`). Its conclusion is `failure`, and it is the newest run of that workflow.
2. An issue in `<target>` is for the cause of that run: an issue that this run opens for it (G28, G92), or an open issue whose body, an `aw` signal, or a comment that starts with `desk` names the run id or the run link. An issue that you only think is the cause does not count: verify the cause first (G14).
3. The issue is open, and it has a `stage:*` label and no `blocked` label.

Then, on that issue only:

- Add `expedite`.
- Change `p2` or `p3` to `p1`. Add `p1` when the issue has no priority label. Do not change `p0`.
- Post one comment: `supervisor <repo>, <date>: p1 and expedite, because the next paid run of <file> waits for this issue: failed run <link> (G93)`.
- Post one comment on the open `decision(<repo>)` issue in faberline/aw that asks for the paid run, or open no new decision when none is open. The comment names the failed run, the issue, and says that the next paid ask waits for it. When no decision is open, write it on the board only.
- Read the labels back (G26). Write one line on the board under `這一輪做了什麼`, with the links.

This rule has limits:

- At most 3 issues for one failed run. When more issues name the run, set the labels on none of them and send the list to the desk as a `中控可決定` item.
- It changes no `stage:*` or `agent:*` label, and it does not remove `blocked`.
- Do not lower a priority, and do not remove `expedite`, under this rule.
- Do not ask for the next paid run while one of these issues is open. After they are closed, do G73, G75 and G92 again before the `decision` item.
- When the reason of the failure is only in an artifact that you cannot read, write `not read` and name the artifact (G55). The issue that a desk comment or a signal names for the run still counts under item 2. G92 (c) opens the issue for the missing log.

The routine prompt must list the G93 label writes. Without them, G93 does not run: send the label change to the desk as a `中控可決定` item, with the exact labels.

### Each input of a release command has an artifact (G104)

A `decision` item said that the receipt command was in the documents and that the receipt cost nothing. The command needed a file that only a manual paid acceptance makes, and no artifact of the candidate run held it. The owner approved a release that could not be made (evidence, 2026-12-06: faberline/aw#846 and faberline/aw#850. The receipt of faberline/tape needed `acceptance.json`).

Use this rule before you write, in a `decision` item, in a comment or on the board, that a release, a tag or a receipt is ready, that it costs nothing, or that it needs no more paid run (G71, G75, G92, G97 and each other path to such words). Do it after check (b) step 3 of G75 passes. Read each fact in this pass (G14).

1. Read the documented command (G75 (b), step 3). List each input file: each path in its arguments, and each file that the document says the command reads.
2. Name the run whose result the release uses, with its run id. List its artifacts: `gh api "repos/<target>/actions/runs/<run id>/artifacts?per_page=100" --jq '.artifacts[] | "\(.name) expired=\(.expired)"'`.
3. For each input, find the step that uploads it in the workflow file at the commit of the run: an `upload-artifact` step whose `path` holds the file. Then find the artifact of that step in the list of step 2, with `expired=false`.
4. An input that is a file of the repository on the default branch needs no artifact. Write its path and the commit.
5. Do not guess from the name of an artifact. The network rules of a routine can refuse the download of an artifact, so the upload step is the evidence. When you cannot show an upload step and an artifact for an input, that input has no artifact.
6. Under the facts of the item, write the heading `## 指令輸入` and one line for each input: `<file>：run <id> 的 artifact <name>`, `<file>：repo <path>@<commit>`, or `<file>：沒有 artifact`.

When one input has no artifact:

- The item says so. It says what makes the file, as the document or the workflow names it (for example a manual paid acceptance), or `not known`.
- Do not write "ready", "costs nothing", "不花錢" or "不再付費 run" for that option. The cost of the option is the cost of the step that makes the file: a number in TWD, or `cost: not measured` (G9).
- When that step is paid, the item is `類型：需要使用者` for that payment, and it says that the approval covers the paid step and not only the tag.
- When no workflow and no documented step makes the file, open one issue in `<target>`, or reuse the open one (G43): title `release: <command> has no source for the input <file>`, the facts, `Waits for: none`, and the acceptance that a named run uploads the input or that a named document gives the step that makes it. Label it under G85 (`p1`, because it blocks a release). Open no `decision` item for the release in that run.
- When the `decision` item is already open, do not close it. Post one comment on it that names the input with no artifact and says that the approved step cannot be done as the item says.

Never dispatch a workflow, start a paid run or make a tag under this rule.
This rule adds no write, and the routine prompt needs no new sentence for it.
