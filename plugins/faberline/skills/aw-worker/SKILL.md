---
name: aw-worker
description: "Run one scheduled issue cycle with the Rust `aw` CLI. One agent, `claude` (Claude Code), plans, writes the spec, does tdd and reviews. Use when an automation or the user asks to run the aw-worker skill."
user-invocable: true
---

# aw-worker

## Quick exit (before you read the rest)

Run `aw claim --check --agent claude --repo <owner>/<name> --stage <stage>`
(`aw` 0.7.79 or newer). It writes nothing, uses the selection and
backpressure rules of `aw claim`, and prints one line. Read only that first
line. Since `aw` 0.7.84 a line `unclaimable #<n> ...` can follow for each
issue without `blocked` whose `blocked` signal has no answer: it is for the
supervisor (G87), and it does not change the exit code. Since `aw` 0.7.85 a
`no-work` line can end with `unreadable_wait=<issue> (<target>)`: that issue
waits for a `Waits for:` target that this run cannot read (another repository,
HTTP 403). It is for the supervisor (G89). Do not edit the issue.

- Exit 2, `no-work ... reason=<empty-queue|backpressure|all-blocked|passed-over>`:
  do not read the rest. Final answer: `no work: <stage> <repo> <reason>`. Stop.
- Exit 0, `work ... reason=<claim|held|plan>`: read the rest and run as usual.
- Exit 1 (error): read the rest and run as usual.
- The spec check covers plan steps 1 to 3, and ignores issues labelled
  `status`, `decision` or `pipeline`. It does not cover step 4 (release) or
  step 5 (coverage issue): at 03:00 UTC a spec run reads the rest on exit 2 too.

One agent does all the work: `claude`. It runs on an hourly schedule.
Each run plans first. Then it takes issues through their stages, one claim
at a time, until it must wait for CI or has finished three stages.
`aw report` moves the `stage:` label, so the next claim can continue at once.

Each kind of work has its own model:

| Work | Model |
|---|---|
| plan, spec, and every `aw` command | the run's own model (Sonnet) |
| tdd implementation | a subagent with `model: "haiku"` |
| review verdict | a subagent with `model: "opus"` |

The run's own model gives the work to the subagent with the Agent tool,
checks the result and runs `aw`. Subagents never run `aw`, commit or push.
When the Agent tool is not available, the run does the work itself.
A small model implements the spec, so a spec must be complete enough for
that model to do the work from the spec alone.

## Stage runs

The automation can run one worker per stage, each on its own schedule
and model. Then the run's prompt names one stage:

| Stage run | Model of the run | Plan (section 2) |
|---|---|---|
| `spec` | Sonnet | yes |
| `tdd` | Haiku | no |
| `review` | Opus | no |

In a stage run:

- Add `--stage <stage>` to every `claim`, `report`, `release` and `status`
  command (it is part of `<who>`). `aw` then takes and holds only claims of
  that stage, so the three runs do not block each other.
- A tdd run (`aw claim --stage tdd`, `aw` 0.7.36 or later) takes an issue that
  review sent back (an open pull request) before new work of the same
  priority, whatever its milestone; the one that has waited longest since its
  review `failed` signal goes first (`aw` 0.7.38). Priority labels still come first.
- Only the spec run plans. The tdd and review runs skip section 2.
- The run's own model does the stage work. Do not give it to a subagent.

Without a stage in the prompt, one run does every stage as described below.

### Backpressure: count downstream before the first claim

When a stage below is stuck, a stage above does no new work. Each stage
looks at all stages below it, not only the next one. The review stage is the
lowest stage; it has no backpressure rule.

The two limits are set here, in one place. The desk chose them; they are not
the user's words. To change a limit, change only its line:

| Name | Value | Used by |
|---|---|---|
| `BACKPRESSURE_REVIEW_LIMIT` | 3 | tdd run, spec run |
| `BACKPRESSURE_TDD_LIMIT` | 5 | spec run |

Per repository, before the first claim, count with REST (one list call for
each label, no polling). Count open issues that do not have the label
`blocked` and are not pull requests:

- `review_waiting`: issues with `stage:review`;
- `tdd_waiting`: issues with `stage:tdd` (the spec run only).

Call: `gh api --paginate "repos/<repo>/issues?state=open&labels=stage:review,agent:claude&per_page=100" --jq '[.[] | select(.pull_request | not) | select(any(.labels[]; .name == "blocked") | not)] | length'`
(use `stage:tdd` for the second count).

- Backpressure stops NEW work only. Work that a later stage sent back is
  still done. Under backpressure, claim with `--rework-only` (`aw` 0.7.37 or
  later) instead of a plain claim. It takes only returned issues and exits
  with the "nothing to claim" code otherwise:
  - tdd run: `aw claim --stage tdd --rework-only` takes a `stage:tdd` issue
    that has an open pull request or whose newest signal is a review
    `failed`. It never takes an issue with no earlier tdd work.
  - spec run: `aw claim --stage spec --rework-only` takes a `stage:spec`
    issue whose newest signal is a tdd `respec`. It never takes an issue that
    never had a spec, and the run does not plan (section 2).
  - Exception: `--rework-only` also takes a new issue with the label
    `expedite` in the spec and tdd stages (`aw` 0.7.39 or later), and takes
    it before other work except `p0`. The label is for a fix of a red `main`
    (the supervisor sets it, G28) and for a release blocker (a person or the
    desk sets it). Backpressure stops new work only; an urgent fix is not
    held behind the queue that it must clear. Do not add the label yourself.
    The run counts and reports an `expedite` claim as `rework claimed #<N>`.
  - A claim that cannot prepare the branch of a returned tdd issue (for
    example a failed `git merge origin/<default>` that is not a conflict)
    posts a `blocked` tdd signal with the git error on that issue and takes
    the next candidate. It does not stop the run. A comment of a person after
    that signal lets a tdd run take the issue again.
- tdd run: when `review_waiting >= BACKPRESSURE_REVIEW_LIMIT`, use the
  rework-only claim above. Final answer: `backpressure: review waiting <n>,
  new tdd skipped, rework claimed #<N>` or `backpressure: review waiting <n>,
  new tdd skipped, no rework waiting`.
- spec run: when `review_waiting >= BACKPRESSURE_REVIEW_LIMIT` or
  `tdd_waiting >= BACKPRESSURE_TDD_LIMIT`, use the rework-only claim above.
  Final answer: `backpressure: tdd waiting <n>, review waiting <m>, new spec
  skipped, rework claimed #<N>` or `..., new spec skipped, no rework waiting`.
- After a rework claim, work the issue as in a normal run (sections 3 and
  following). Then go on with the next repository.
- Work that the run already owns is finished, not dropped: a claim that
  `aw status` shows (section 3, step 2) and a leftover that the skill tells
  the run to resume. Backpressure only stops a new-work `aw claim`.
- A repository with no rework changes no label and writes no issue comment. The run
  goes on with the next repository. It stops when every repository is
  skipped or has nothing to claim.
- A skipped repository reports no stage, so it does not count toward the
  three-stage limit of section 3. An issue that waits for an open
  prerequisite (section 4) still counts in the numbers above; it is a
  waiting issue.

### The review run: count, then one after another

The organization can run only 20 Actions jobs at the same time. Each merge
makes the other open pull requests behind, and each branch update starts CI
again. So a review run works through the waiting pull requests in a line and
brings only one branch up to date at a time. The three-stage limit of section 3
does not apply to a review run; the rules below replace it.

1. Before the first claim, count the pull requests of the repository that wait
   for review. Use REST only (no GraphQL; cloud sessions block it):
   `gh api "repos/<repo>/issues?state=open&labels=stage:review,agent:claude&per_page=100" --jq '[.[] | select(.pull_request == null)] | length'`
   (the label is on the issue, not on the pull request; the filter drops any
   pull request that appears in the list). Write the count and the
   repository in the final answer as `review waiting: <n>`.
2. The count is 0: stop the run. The count is 1 or more: review them one
   after another. `aw claim` gives the order (priority label, then oldest).
   Repeat claim, review and report until `aw claim` exits 2, or until 40
   minutes have passed since the run started. Check the time before each new
   claim. Do not start a claim after 40 minutes; finish the one in hand.
   Reason for 40: the review routine of a repository runs once an hour, so the
   next run starts about 60 minutes later; 40 minutes plus the last review
   (up to about 15 minutes) ends before that start, and two runs of the
   same repository do not overlap.
3. After each merge the other pull requests are behind. `aw report passed`
   updates the branch of the next pull request that is behind, by
   the order of `aw claim` (`p0`, `expedite`, ..., oldest), in the same run
   (`"updated_next": <pr>`). `aw claim` does the same when it finds nothing
   to claim and no review pull request can merge or is in flight. A pull
   request that you report `passed` while it is behind is still updated by
   `aw` (`"updated_branch": true`). Never update all waiting branches.
   Never run `gh` or `git` to update a branch yourself.
4. After `"updated_branch": true` or `"waiting_for"`, claim again with
   `--skip <issue>` for that issue. While the updated pull request waits for
   CI, you may review the next one (read and judge it). If the verdict is
   `passed`, `aw` returns `"waiting_for"` and does not start a second update
   in this repository. Skip that issue too, and go on or stop when only skipped
   issues are left. Never wait in a loop for CI; a later run merges it.
5. A pull request whose required checks are queued, missing, skipped or
   cancelled is not a pass. Do not report `passed` for it and do not bypass
   with admin rights. Release it (`$AW release <who>`), skip it and name it
   and the checks in the final answer. A failed check is `failed` as before.

## Stages

| Labels on the issue | Work |
|---|---|
| no `stage:` label | triage (plan) |
| `stage:spec` | write the spec |
| `stage:tdd` | tests first, then code; `aw` opens the pull request |
| `stage:review` | review a green pull request; `aw` merges it or sends it back to tdd |

Every issue in the flow has the label `agent:claude`.

## 1. Find the repositories, the clone and `aw`

- The repositories are the faberline repositories with the GitHub topic `aw`:
  `gh api --paginate "orgs/faberline/repos?per_page=100" --jq '.[] | select(.archived | not) | select(.topics | index("aw")) | .full_name'`.
  When that call is refused (a cloud session can be limited to its own
  repositories), use the repositories that the session checked out.
  Use them in name order. When the list is empty, stop and report `no aw repository`.
- tdd needs a clone. In a cloud session, use the checkout of the repository
  that the session started with. On a computer, use a Git worktree of the
  repository in `<repo>/.claude/worktrees/<name>` (`<repo>` is the person's
  checkout, `<name>` is a name for this run). When it is missing, create it:
  `git -C <repo> fetch origin`, then
  `git -C <repo> worktree add --detach .claude/worktrees/<name> origin/<default branch>`.
- Never work in a person's checkout itself, such as `~/faberlines/<repo>`.
- On a computer, put transient output below `/tmp`: build output (for Rust,
  `CARGO_TARGET_DIR=/tmp/cargo-target/<repo>-<name>`), coverage reports and
  temporary files. Do not write it in the worktree or in the person's checkout.

Use the Rust `aw`: `AW=~/.local/share/aw-rs/bin/aw`.
`$AW --version` must print `aw 0.7.79` or newer.
When it is older, install the new one with the command below, then check again.
`~/.local/bin/aw` can be an old Python tool with the same name; do not use it.
When no binary passes the check, stop and report it.
Install command: `cargo install --git https://github.com/faberline/aw --root ~/.local/share/aw-rs aw`.

Give every `claim`, `report`, `release` and `status` command the agent and
the repository: `--agent claude --repo <owner>/<name>`, and in a stage run
also `--stage <stage>`. Below, `<who>` means these options.

Use only the GitHub REST API: `gh api <path>`. Claude Code cloud sessions
block GraphQL, and most `gh issue`, `gh pr` and `gh repo` commands use it.
`gh search code` and `gh repo clone` also work. Common calls, where `<repo>`
is `<owner>/<name>`:

- issues with a label: `gh api --paginate "repos/<repo>/issues?state=open&labels=<label>&per_page=100" --jq '.[] | select(.pull_request | not)'`
- one issue: `gh api repos/<repo>/issues/<n>`
- its comments: `gh api --paginate "repos/<repo>/issues/<n>/comments?per_page=100"`
- add labels: `gh api -X POST repos/<repo>/issues/<n>/labels -f 'labels[]=<a>' -f 'labels[]=<b>'`
- remove a label: `gh api -X DELETE repos/<repo>/issues/<n>/labels/<label>` (encode `:` as `%3A`)
- comment: `gh api -X POST repos/<repo>/issues/<n>/comments -F body=@<file>`
- close: `gh api -X PATCH repos/<repo>/issues/<n> -f state=closed -f state_reason=<completed or not_planned>`
- create an issue: `gh api -X POST repos/<repo>/issues -f title=<t> -F body=@<file>`
- sub-issue link: `gh api -X POST repos/<repo>/issues/<parent>/sub_issues -F sub_issue_id=<child issue id>`
- sub-issues: `gh api repos/<repo>/issues/<n>/sub_issues`
- open pull requests: `gh api --paginate "repos/<repo>/pulls?state=open&per_page=100"`
- one pull request: `gh api repos/<repo>/pulls/<pr>`
- its diff: `gh api -H 'Accept: application/vnd.github.diff' repos/<repo>/pulls/<pr>`
- its checks: `gh api "repos/<repo>/commits/<head sha>/check-runs?per_page=100" --jq '.check_runs[] | {name, status, conclusion}'`
- its review comments: `gh api repos/<repo>/pulls/<pr>/comments`

## 2. Plan

Do this in each repository before the first claim, except where backpressure
skips the spec run ("Backpressure" in "Stage runs").

A signal is a comment whose first line is
`<!-- aw:signal stage=<stage> agent=<agent> outcome=<outcome> -->`.
Only `aw` writes signals.
An open issue in the flow keeps exactly one `stage:` label and the label
`agent:claude`.

1. Finish a label move that `aw` did not complete. When the newest signal
   has the same stage as the issue's `stage:` label, move it:

   | Stage label | Newest signal outcome | New stage label |
   |---|---|---|
   | `stage:spec` | `ready` | `stage:tdd` |
   | `stage:tdd` | `ready` | `stage:review` |
   | `stage:tdd` | `respec` | `stage:spec` |
   | `stage:review` | `failed` or `closed` | `stage:tdd` |
   | `stage:review` | `passed` | `stage:done`; close the issue if it is still open |

2. For an issue with the `blocked` label or a newest `blocked` signal, fix
   the cause when planning can fix it. Comment the answer, then remove
   `blocked`. A comment after the `blocked` signal lets the same stage claim
   the issue again:
   - No open pull request closes the issue: `stage:tdd`.
   - The spec is unclear or too large: `stage:spec`. A review `blocked`
     signal that starts with `spec unclear:` is this case; the new spec
     answers each point of it.
   - Otherwise keep `blocked` and comment one question for a person.
3. Triage at most three issues: open, no `stage:` label, no `blocked`
   label and no open sub-issues. Take them in claim order: `p0` first,
   then the label `ci-fix`, then the label `bar`, then `p1` (with or without a milestone), then the
   lowest milestone version (compared as semver), then the `pN` label, then
   the oldest.
   Always add `agent:claude`.
   - Replace a legacy `priority:pN` label with `pN`, or add `p2` when there
     is none. Use only `pN` labels.
     Remove the legacy `doing` and `todo` labels.
   - An open pull request already closes it: `stage:review`.
   - The body already meets every point of the spec checklist (section 4,
     spec), and one pull request is enough: `stage:tdd`.
   - The goal is clear but the body does not meet the spec checklist:
     `stage:spec`.
   - One pull request is not enough: create child issues, one pull request
     each, with acceptance criteria. Link them as sub-issues of the parent
     and leave the parent without a stage. Close the parent when all
     children are closed.
   - A person must decide the product direction: add `blocked` and comment
     one question.
   - Obsolete or duplicate: close it with a one-line reason.
   - An issue without a milestone: leave the milestone empty. A person
     sets it.
4. Check for a release. A release follows the milestones: a milestone is
   ready when all of its issues are closed. Find the open milestone with
   the lowest version in its title (`<repo>@X.Y.Z` or `vX.Y.Z`). It is
   ready when it has 0 open issues and at least 1 closed issue.
   - When the repository has `.github/aw-release.json`, follow it.
   - Otherwise do not release. Name the milestone in the final answer as
     ready for release.
   Do not close a milestone. The release closes it.
5. Open the next coverage issue (standard S8, `docs/standards/coverage.md`
   in aw). Do this only when the default branch's `aw.toml` has
   `[standards.coverage]` and no open issue has a title that starts with
   `test(coverage):`.
   - Find the newest artifact `coverage` of the default branch:
     `gh api "repos/<repo>/actions/artifacts?name=coverage&per_page=30" --jq '[.artifacts[] | select(.workflow_run.head_branch == "<default>" and (.expired | not))][0].id'`.
     No artifact: skip this step.
   - Download it to a temporary directory:
     `gh api repos/<repo>/actions/artifacts/<id>/zip > <dir>/coverage.zip`,
     then `unzip -o <dir>/coverage.zip -d <dir>`. Take the first entry of
     `most_uncovered` in `coverage-report.json`.
   - Create one issue with the title `test(coverage): cover <file>` and a
     body with: the file, its line percent and uncovered lines; the goal,
     tests that run every line of the file; the rules: tests only, no change
     of behavior, a bug that a test finds becomes a new issue, an exclude
     only as S8 allows; set `line` in `aw.toml` to the value that COV4
     names (this is the one change that raises `line`, aw#551). Triage it in the next plan like any issue: `p2`.

`aw claim` takes `p0` first, then the issues with the label `ci-fix`, then
the issues with the label `bar`, then the issues of the lowest milestone
version, so one milestone is cleared before the next one starts. `ci-fix`
marks an issue that repairs a red required check on the default branch:
while that check is red no pull request can merge, so the repair must not
wait behind `bar` issues that cannot pass until it merges. A run does not
add or remove `ci-fix` or `bar`; a person, the service desk or the
supervisor sets them.

Do not edit an issue's title or body. Write specs and notes as comments.
Each shell command writes to at most one issue. Do not use `for` or
`while` loops, and do not name two issue numbers in one write command.
A permission reviewer refuses a command whose effect it cannot see. For
three issues, run three separate commands, one after another.
When a write is refused, run it again once as one command for one issue.
Finish the plan before the first claim. Do not run plan writes and
`aw claim` at the same time.

## 3. Claim

The claim is a comment on the issue that `aw` writes. It starts with
`<!-- aw:claim`. `aw` finds it again from the agent and the repository.

Take the repositories in turns, so that one repository with a long queue
does not use every stage of the run. Start at the repository whose
position in the name-order list (counting from 0) is the current UTC hour
modulo the number of repositories. For each repository:

1. `cd` to the clone (section 1). `aw` needs it for tdd.
2. When `$AW status <who>` exits 0, a past run stopped early and still holds
   the claim. Continue it: read the JSON and go to section 4.
3. When `$AW status <who>` exits 2 (no claim) and `git status --porcelain`
   is not empty, a past run stopped early. Keep its files:
   `git stash push -u -m "aw-worker leftover <UTC time>"`.
4. `$AW claim <who>`, with one `--skip <issue>` for each issue that this
   run released because its checks were still running, or because it waits
   for an open prerequisite (section 4, "Waiting for an open prerequisite").
   On a Mac (`uname` prints `Darwin`), add `--has mac`. Then `aw`
   also offers the issues labeled `needs:mac`. On any other
   machine do not add it; `aw` passes over those issues.
   - Exit 2: nothing to do here. Try the next repository.
   - Exit 1: keep stderr for the report. Try the next repository.
   - Exit 0: read the JSON (`repo`, `issue`, `stage`, `branch`, `pr`).
     Go to section 4.

After each report, go to the next repository in name order, and after the
last one go back to the first. Pass over a repository where `aw claim`
exited 1 or 2 in this run. Stop the run when:

- `aw claim` exits 2 in every repository;
- you released a claim because you could not finish it (a release for a
  skipped issue, as in step 4, is not this case: claim again and go on);
- this run has reported three stages (a review run does not use this limit;
  see "The review run" in "Stage runs").

## 4. Do the stage

First read the issue and all its comments with the REST calls above.
Read the repository rules: `AGENTS.md`, `CLAUDE.md` or `CONTRIBUTING.md`.
Follow them for code and checks. For git and GitHub, `aw` and this skill win.
Put report files in a temporary directory, never in a clone.
Write the report file with the file tool first. When you have no file tool,
write it with one plain command that has a quoted heredoc (`cat > <file>
<<'AW_EOF'`, with the quotes): the shell then changes no character. Never
give the report text as a shell argument (`-m "<text>"`, `echo "<text>"`,
`printf`): a shell can change `!`, `$`, a backquote and `\`.
A posted spec lost the `!` of `vec![` two times, and tdd sent it back each
time (faberline/aw#754). `aw` posts the file as it is, so check the file
before you report: read it back, or run `grep -n 'vec\[' <file>`. A hit
where the code needs `vec![` means that the mark is lost: write the file
again and check again. When the mark is lost again, say so in the first line
of the report (`Note: read vec[ as the vec macro call, the mark is lost in
transport`) and in your final answer, with the tool that wrote the file.
Then run `$AW report` as a plain command. Do not add `trap`, `rm`,
`set -e` or other cleanup to it; some clients block shell forms that they
cannot inspect. Leave the temporary file; the system removes it.

### Waiting for an open prerequisite (spec, tdd and review)

Do this check right after you read the issue and its comments, before any
other work. Take the newest comment from the supervisor, the desk or a
review (not your own `aw:claim` or `aw:signal` comment). When it says that
the issue must wait for another issue or pull request (for example "wait
for PR 140 to merge"), read the state of that issue or pull request with
the REST call (`gh api repos/<owner>/<repo>/issues/<n>`, or `.../pulls/<n>`
for a pull request; a pull request has `merged_at`):

- It is still open: `$AW release <who>`. Remember the issue number and what
  it waits for. Go to section 3, step 4, and claim again with `--skip` for
  this issue. Do not stop the run. One waiting issue must not block the
  rest of the queue.
- It is closed or merged: the wait is over. Do the stage as usual.
- The comment names no issue or pull request, or you cannot read its state:
  do not guess. Do the stage as usual, or report `blocked` with the reason.

Such a release is not "a claim you could not finish". It does not stop the
run, and it does not count as one of the three reported stages. The
skipped issue keeps its stage and its labels. Do not add `blocked` for a wait
that a comment names. A tdd spec with a false precondition is another case:
see "tdd, a false precondition" below. Name each skipped issue and what it waits for in the final answer.

Read code through the GitHub API when you do not need the clone:

- the file list: `gh api "repos/<repo>/git/trees/<ref>?recursive=1" --jq '.tree[].path'`;
- one file: `gh api -H 'Accept: application/vnd.github.raw' "repos/<repo>/contents/<path>?ref=<ref>"`;
- a search: `gh search code '<text>' --repo <repo>`.

`<ref>` is the default branch, or the pull request head branch in a review.

### spec

- Read the code; do not change it. Read every file that the change touches.
- Before the spec says the branch has no earlier work, read what exists. `aw claim`
  prints `aw: earlier work on #N: ...` on stderr when the branch of the tdd run
  (`<agent>/issue-N`) is on origin, or when a pull request of the issue is open.
  Read that branch (`git log origin/<default>..origin/<agent>/issue-N`, `git diff`)
  and that pull request, and write the spec from them. When neither exists, you may say so.
- After 3 tdd `respec` signals with no comment of a person between them, `aw claim`
  does not give the issue to a spec run. It adds `blocked` and a `Decision:` comment,
  and the supervisor opens a desk decision. Do not write a fourth spec by hand.
- A Haiku subagent implements the spec. It knows only the spec and the
  repository. Write the spec so that it can finish without a question.
  Use exact names and paths, not descriptions. The spec checklist:
  1. **Goal**: one or two sentences.
  2. **Files**: each file to change or create, with its path. For each one,
     the functions, types or sections to add or change, by exact name, and
     the signature of each new public item.
  3. **Steps**: the order of the work, one change per step. Name the
     existing code to copy a pattern from (path and item).
  4. **Tests**: each test by file, name and what it asserts, with the input
     and the expected value. One negative test must fail without the change.
  5. **Commands**: the exact commands that must pass, from the repository
     rules (for Rust: `cargo fmt --all -- --check`,
     `cargo clippy --all-targets -- -D warnings`, `cargo test`). Add a
     narrower command for the new tests, for example `cargo test -p <crate> <name>`.
     When the change touches `.github/workflows/ci.yml`, add
     `$AW ci check --dir . --no-ruleset` (standard S7).
  6. **Acceptance criteria**: list every acceptance criterion of the issue
     body, word for word, and mark each one `kept` or `changed: <reason>`.
     Prove each kept criterion by a named test or command. A changed or
     dropped criterion is a decision for the desk: do not report `ready`.
     Report `blocked` with the first line `Decision: change acceptance
     criterion <quote>`, the reason, and the option that keeps the criterion
     as written. A criterion with a desk decision on record (a `desk:` comment
     or a decision issue) is `changed: desk decision <link>` and does not stop
     `ready`. With no such record, do not write `changed: desk decision`,
     also for a criterion that is false on the default branch: report
     `blocked` with the proof, the file and the line (evidence:
     faberline/rsqlite#198, faberline/aw#839; aw-supervisor G100).
     (Evidence for the rule: faberline/core#650. The spec replaced the criterion
     "a free test (kind) fails for the cause before the fix and passes after
     it" with unit tests and did not say so; aw-supervisor G64).
  7. **Out of scope**: what not to change.
  8. **Traps**: repository rules and known failures that apply, for example
     the CI contract note in "Repository notes".
- **A major upgrade of a shared dependency.** When the issue moves a
  dependency across a major version (for a `0.x` version, a change of the
  minor number), list every workspace crate whose `Cargo.toml` names that
  dependency: run `git ls-files '*Cargo.toml'` and read each file, also in
  a subfolder workspace. In the spec, mark each crate `moves` or
  `stays: <reason>`. A crate that stays needs a reason that the code shows,
  for example "no public type of this crate uses it". A test or a command
  of the spec proves that the lock file holds one major version of the
  dependency, or names each crate that keeps the old one. Do not report
  `ready` while a crate of the list has no mark (aw-supervisor G65;
  evidence: faberline/core#648 moved `service-k8s` to schemars 1 and left
  `service-backup` on schemars 0.8, and the tag `v0.5.3` broke its
  consumers, faberline/core#656).
- **A precondition on another open issue.** When the spec needs a file or
  an interface that another open issue supplies, write one line that starts
  with `Waits for: #<number>`, with the issue number. A title is not enough:
  the supervisor, `aw claim` and the tdd run read the number. Write one such
  line for each issue. A `Waits for:` line with no issue number is a spec
  gap: `aw claim` does not skip that issue and the supervisor reports it.
  `Waits for:` is alone on its line: nothing before it and no sentence
  after the numbers. For no prerequisite, write `Waits for: none` and
  nothing else on that line. Since aw 0.7.81 `aw` reads `none` as the first
  word as "no prerequisite" and ignores the rest of the line
  (faberline/aw#751); an older `aw` reads a number after it as a
  prerequisite.
  The issue body must have this line on its own line (not after `Part of
  #N.` in one line), and the spec signal
  must repeat it. Use `Waits for: #N`, with commas for more than one number
  (`Waits for: #12, #15`), and `owner/repo#N` for another repository. A title
  or free text alone is not permitted. When the prerequisite has no issue
  yet, do not write a `Waits for:` line with text only: say in the signal that
  the prerequisite has no issue. The body line and the signal must name the
  same numbers.
  Put `Waits for: #N` as the first line of the signal message. `aw report`
  then sets the `Waits for:` line of the issue body to the same numbers (it
  adds the line when the body has none) and, while a named issue of the same
  repository is open, adds `blocked` and the comment `blocked: waits for #N
  (open)`. A prerequisite in another repository, or one with no number, is
  not changed by `aw`: the desk decides. Use this first line only for a clean
  list (`Waits for: #1, #2`). If the line has other words (for example
  `Waits for: #290 is closed ...`), `aw report` changes nothing and prints a
  warning. An issue never waits for itself, and a closed number adds no `blocked`.
- Keep it to one pull request: at most about six files and 400 changed
  lines. When one pull request is not enough, split the issue (below).
- The pull request closes the issue: `aw report ready` always writes
  `Closes #<n>`. Do not write a spec for a slice that must leave the issue
  open.
- **Too large, and the split needs no decision: report `split`.** `aw`
  makes the child issues; no person and no supervisor is necessary.
  Write a file and run `$AW report <who> split -F <file>`:

  ```text
  Too large: <one line that says why>.

  ## Child: <title of the first child>
  <what it must do, its acceptance criteria, and `Waits for: <exact title of
  another child>` on its own line when it needs that child first (`aw`
  makes the children in the order of the waits, replaces each title with
  the issue number of that child, and adds `blocked` and a comment while
  that child is open; a title that names no child of this split, or a circle
  of waits, fails the split and `aw` makes no child; for a prerequisite
  outside the split write `Waits for: #<number>`; a child title can hold
  `#<n>`, for example `... (1/5 of #387)`: `aw` 0.7.83 or later reads it as
  the title, and an older `aw` leaves the line as a title and adds no
  `blocked` (faberline/aw#790))>

  ## Child: <title of the second child>
  ...
  ```

  - 2 to 5 children, one pull request each. Each child has a title of its
    own and a text that a spec run can use without the parent.
  - The children must cover all acceptance criteria of the parent. Copy
    each criterion to the child that proves it.
  - `aw` gives each child the milestone and the priority label of the
    parent, `expedite` when the parent has it (`aw` 0.7.82 or later), the
    `agent:` label and `stage:spec`. It writes the links in one
    comment on the parent and closes the parent as replaced. Do not make
    issues, labels or comments for the split yourself.
  - When `aw` refuses the report (more than 5 children, a child without
    text, or the issue is itself a grandchild of a split), the claim stays.
    Correct the file, or report `blocked` as the next point says.
- **Too large, and the split needs a decision: report `blocked`.** A
  decision is a choice between two designs, a change of an acceptance
  criterion, or money. The first line of the message names the decision in
  one line, for example `Decision: one crate or two for the adapter`. Then
  write the split that you propose for each choice. The supervisor opens one
  decision issue from that line.
- **Before you report `blocked` to ask for a paid run, look for one that
  exists.** A paid run is a GKE acceptance run or any `workflow_dispatch`
  that starts GKE nodes. Do these reads first, with `gh api` (REST):
  1. List the runs of the acceptance workflow:
     `gh api -X GET "repos/<owner>/<repo>/actions/workflows/<file>/runs" -f per_page=20`.
  2. Read the approval ledger in the body of the faberline/aw issue with the
     title `status(desk)` (now faberline/aw#713): the approvals of this
     repository, each cap in TWD, and `used` or `unused`.
  3. When a passed run exists, compare its evidence (job log, job summary,
     committed evidence files) with the acceptance points of the issue, one
     point at a time.

  Ask only for what is not proved, and write the measured cost of the earlier
  run from the ledger. When every point is proved, do not report `blocked`:
  write the evidence in the spec or in the signal. Do not write
  `no approval on record` before you did reads 1 and 2. You never start a
  paid run (evidence: faberline/aw#715, sift#214. The spec run wrote
  `no approval on record`; the acceptance workflow had two passed runs two
  days earlier, and the ledger listed the approval as used).
- A child of a split (depth 1) may split once more: report `split` as for
  any issue (`aw` 0.7.30 or later; an older `aw` refuses it, then report
  `blocked` with `Decision: split child #<n> again`). `aw` gives the grandchildren (depth 2) the
  `<!-- aw:child parent=<n> -->` mark, the milestone and the priority label
  of the child, and closes the child as replaced. A grandchild is not split
  again by a spec run. When a grandchild is still too large, report
  `blocked`; the first line says `Decision: split grandchild #<n> again`.
- A parent issue can have to stay open, for example a tracker that waits
  for other work. Then split the work into child issues. Each pull request
  has `Closes #<child>`. A pull request must not close the tracker. `aw`
  cannot link a pull request to an issue without closing it. The tracker
  closes when its children are closed (faberline/aw issue 261).

- When the spec must make tdd start again from the newest default branch
  (the old pull request branch is wrong or dirty), write the line
  `aw:redo` alone on its own line in the spec file. Do not only write
  "start from main" in prose: `aw claim` reads only this line. Then
  `aw claim` for tdd gives a new branch `<head>-r2` (later `-r3`) from the
  default branch and closes the old pull request with a comment. When the old
  branch is on origin and has no open pull request (for example its pull
  request was closed), the redo still applies: the claim gives `-r2`, closes
  nothing and deletes nothing. Without `aw:redo`, such an old branch is
  reused as it is: `aw` does not read closed pull requests, so write
  `aw:redo` when the old work must not continue. The redo
  happens once: a claim that gives a new branch, or a tdd or review signal
  that is not `blocked`, ends it. A `blocked` signal, or a claim that kept the
  old branch, does not end it (faberline/aw#620). Later claims continue the
  new branch.
- `$AW report <who> ready -F <file>`. The spec becomes the signal comment.

### tdd

- The spec is the issue body and the newest `stage=spec` signal.
  On rework, also read the newest `stage=review` signal and the pull request
  review comments.
- A Rust sample of the spec that shows `vec[` where only the macro call
  `vec![` compiles has lost one character in transport (faberline/aw#754).
  Read it as `vec![` and go on. This alone is not a reason for `respec`.
- A `desk:` comment can give a file of a public repository to copy: the
  repository, the commit, the path and a SHA-256 (supervisor rule G68).
  Copy the file at that commit into the repository as a fixture, compute
  the SHA-256 of the copy and compare it with the number of the comment.
  Record the repository, the commit and the path next to the copy. When
  the numbers differ, or you cannot read the file, report `blocked` with
  what you read. Never write the file from memory.
- A `desk:` comment can allow a new expected string after an upstream
  release changed a public signature on purpose (supervisor rule G70).
  Change only that expected string. Keep the same assertion: no pattern,
  no prefix match, no `#[ignore]`, no exclusion and no deleted test. Map
  each old string to the new string in the pull request text, with the
  link of the upstream record.
- Work on the branch that `aw claim` checked out. On rework it is the open
  pull request's branch. Do not copy files from another branch.
- `aw claim` already ran `git merge origin/<default>` when that branch was
  behind and the merge was clean. When the merge conflicts, or the spec
  has an `aw:redo` line, `aw claim` gives a new branch `<head>-r2` (or
  `-r3`) from the default branch and closes the old pull request. Use the
  branch in the claim JSON; never switch branches yourself. Never rebase.
  Never force-push. The net diff must still hold only the spec's files.
- If you must merge yourself (for example `main` moved during the run), run
  `git merge origin/<default>`, not rebase, and resolve it.
- First compare the spec with the spec checklist, before any other work.
  When the spec does not meet it, do not guess. Report `respec`:
  `$AW report <who> respec -F <file>`. The file lists the missing points,
  one numbered line each: name each missing file, rule, test or value
  exactly. `aw` moves the issue to `stage:spec` and adds no `blocked`.
- **A false precondition (a missing file or interface from another issue).**
  The spec needs a file or an interface that is not on the default branch,
  and another issue supplies it. Do not only release the claim: the next run
  would take the same issue first and stop, and the whole queue stops.
  1. Check it: read the default branch (`gh api` contents or tree), and read
     the state of the issue that supplies the item.
  2. Post a comment on the issue. Name the missing item and the issue that
     supplies it: `Blocked: <item> is not on <default>. It comes from #<n>.`
  3. Add the label `blocked` to that one issue, with one `gh api` call for
     that issue: `gh api -X POST repos/<repo>/issues/<issue>/labels -f 'labels[]=blocked'`.
  4. Run `$AW release <who>`.
  5. In the same run, run `$AW claim <who>` one more time, with `--skip
     <issue>`. Do the stage for the issue that it gives. Do not stop the run
     with nothing done when other claimable issues exist.
  I checked `aw report --help` and `aw release --help`: no `aw` command posts
  the comment and adds the label. `aw report blocked` is for a decision that
  only a person can make, so do not use it here. Add `blocked` to no other
  issue. The supervisor or the desk removes it when the supplier merges.
- **An advisory outside the diff.** On rework, read the failed checks of
  the head of the pull request first. When the only failed check is an
  advisory or dependency audit job (`cargo deny`, `cargo audit`, or a job
  with `audit`, `deny`, `advisories` or `supply` in its name), read the same
  job on the head of the default branch. When it also fails there for the
  same advisory, the pull request cannot fix it. Do not change the lock file
  or an ignore list in this pull request, and do not claim the issue again:
  1. Find the open issue that fixes the advisory: search the issues of the
     repository and of the organization for the advisory ID
     (`gh api -X GET search/issues -f q='org:faberline <advisory ID> in:title,body state:open'`).
  2. Post one comment on the issue: `Waits for: <the advisory issue>`, with
     `owner/repo#N` for another repository. When no advisory issue is open,
     write `Waits for: <advisory ID> (no issue)`; the supervisor opens it
     (aw-supervisor G47).
  3. Add the label `blocked` to that one issue:
     `gh api -X POST repos/<repo>/issues/<issue>/labels -f 'labels[]=blocked'`.
  4. Run `$AW release <who>`, then `$AW claim <who> --skip <issue>` in the
     same run, as for a false precondition (above).
  The supervisor removes `blocked` one time when the advisory issue is
  closed (aw-supervisor G63). When the audit job passes on the default
  branch, the diff can be the cause: do the rework as usual (evidence:
  faberline/aw#730 and faberline/aw#733; tdd runs claimed and released
  faberline/lumen pull requests 582 and 583 and faberline/tape pull request
  241 again and again).
- **A dependency that `aw claim` cannot read.** A `Waits for:` line can name
  an issue in a repository that this run cannot read (403, 404). `aw claim`
  then treats that one issue as waiting, prints `aw: skipped #N: could not
  read <dependency>: ...; treated as waiting`, and goes on to the next
  issue. When a claim still ends with an error that names one issue, post
  one comment on that issue (check first that no comment of yours already
  says it: once, not each hour), then claim again with `--skip <number>`.
  Never end the run at the first error while other issues wait.
- **A download that the network rules of the routine refuse.** A download
  can fail with HTTP 403 or a policy refusal from the proxy of the routine,
  while a workflow of the repository downloads the same file in `ci`
  (evidence: faberline/aw#783; faberline/rsqlite#80 and #82 could not get
  `sqlite-amalgamation-3540100.zip`, and the `ci` run of `main` got it).
  Find the script or the step of `.github/workflows/*.yml` that downloads
  it. When one exists, do not report `blocked` and do not ask for a
  network change. Do the work, run the tests that need no download, push,
  and run `aw report ready`, so that the pull request opens. Write in the
  pull request text which tests did not run here and that `ci` runs them.
  Read their result from the `ci` run of the pull request; on rework, fix
  from the job log. When no workflow downloads the file, report `blocked`
  with the URL and the exact refusal (aw-supervisor G82, G58).
- **The desk sends an issue back.** An issue in `stage:tdd` or `stage:spec`
  whose last signal is `ready` of that stage is not claimed. The desk
  starts a new comment with `desk:` or `desk,` (after the signal) and the
  claim treats it as rework: tdd or spec takes it, in the order of a
  failed review, also in a `--rework-only` run. A comment of another kind
  does not do this. The desk also sets the stage label.
- Report `respec`, not `blocked`, when the spec needs a new version: the
  cause in the spec is not confirmed (for example the spec's failing test
  passes on the current code), a test that the spec requires does not fail,
  the spec cannot be implemented, or the spec does not match the
  repository (it says "Create" for a file that exists on the default
  branch, names an item that is not there, or leaves open how to add to
  existing code). Start the reason with `the spec` and name each
  mismatch. This needs no person: the spec stage reads the code again.
  Name what is missing or wrong, one
  numbered line each. `blocked` is only for a wait on an outside item:
  another issue, a person, or infrastructure. (faberline/kit#221 reported
  `blocked` for an unconfirmed cause, and faberline/core#403 for a "Create"
  file that already existed; no routine took either issue.)
- Never report `blocked` for an incomplete or unclear spec. `blocked` keeps
  `stage:tdd` and adds `blocked`: the spec run does not read `stage:tdd`,
  and the tdd run does not take `blocked`, so no run takes the issue.
  As a safety net, `aw` changes a tdd `blocked` report to
  `respec` when its first line says the spec is the cause (for example
  `spec unclear: ...`); a reason that does not name `the spec` with a gap or
  unsound phrase (for example `does not hold`, `not confirmed`, `does not fail`)
  is not changed. Do not rely on it.
- Give the implementation to one subagent with the Agent tool and
  `model: "haiku"`. Its brief has: the clone path and branch; the whole spec;
  on rework, the review findings; the repository rules file to read; and
  these rules: write the failing tests first, then the smallest code that
  makes them pass; stay inside the spec; run the spec's commands in the
  foreground; do not commit, push, run `aw` or `gh`, or switch branches;
  report the changed files, each command and its result, and every point
  where the spec was unclear.
- When the Agent tool is not available, do the implementation yourself with
  the same rules.
- Check the result yourself: read `git diff`, compare it with the spec, and
  run the spec's commands in the foreground. When a check fails or the diff
  leaves the spec, send the findings to the same subagent once
  (SendMessage). Fix small remaining faults yourself. When the work is still
  not right, report `blocked` with the reason. When the subagent says the
  spec is unclear or lacks a file or a rule, report `respec` instead.
- Format Rust with `cargo fmt`. It reads each crate's edition. When
  `cargo fmt --all -- --check` also fails on files the branch did not
  change, format only the changed files with
  `rustfmt --edition <edition in that crate's Cargo.toml> <file>`.
  Never guess the edition: a wrong edition sorts imports differently and
  review fails on CI's `cargo fmt --all -- --check`.
- When the branch changes `.github/workflows/ci.yml`, run
  `$AW ci check --dir . --no-ruleset` in the clone.
  It checks the CI stages standard, `docs/standards/ci.md` in aw. Every
  check must be `pass`, `excepted` or `skipped`. Fix each `fail`. Put the
  JSON output in a fenced block in the report file below.
- When the repository's `aw.toml` has `[standards.coverage]` (standard S8,
  `docs/standards/coverage.md` in aw), the tests run every new and changed
  line. Put this rule in the subagent's brief. On rework after a CI coverage
  failure, follow the check's detail: COV3 needs more tests. Do not edit `line` in a feature pull request:
  COV4 only warns, and a parallel pull request that edits the same line
  conflicts (aw#551). Only a `test(coverage):` issue raises `line`. Never
  lower `line`.
- Commit with conventional messages.
- On rework, do not remove required items from the pull request body.
  The body keeps the one `Closes #<n>` line. It also keeps each item that
  `aw ci check` or the review requires. Add to the body; do not drop items.
- Do not report `ready` while a required check of your pull request is red.
  Read the checks of the current head first. A red check of an older head is
  not a reason to wait when the new commits fix its cause, a merge of the
  default branch included: say so in the report file. When you cannot fix the
  cause, report `blocked` with the check name and the message. Never lower a
  threshold, widen a tolerance, add an exclusion or skip a test to make a
  check green (supervisor rule G96).
- With a clean tree, run `$AW report <who> ready -F <file>` in the clone.
  The file becomes the pull request body after `Closes #<n>`: summary,
  changes, the checks you ran and their results. `aw` writes the
  `Closes #<n>` line. Do not write it in the file. Do not write `close`,
  `fix` or `resolve` before an issue number or a link anywhere in it: CI
  then finds no linked issue and fails `development preflight`.
- When you cannot finish in this run, commit the work in progress. In a cloud
  session the clone is gone after the run, so push it:
  `git push origin <branch>` (never force). Then run `$AW release <who>`.
  The next claim continues from that branch.
- When the push is refused for that branch, report `blocked` with the branch
  name and the error.

### review

- CI is the test evidence; do not run tests.
- First do the quick gates yourself with the REST calls above. The pull
  request JSON has `head.sha`, `mergeable` and `mergeable_state`.
  - Checks are still running: `$AW release <who>`. Remember the issue
    number. Claim again with `--skip` for it (section 3, step 4). A later
    run reviews it.
  - A check failed because of a flake: rerun it once, do not send the pull
    request back. All of these must be true:
    - the failing test is outside the pull request diff (neither its file
      nor the code it runs is changed by the diff), read from the job log;
    - an open issue in the repository names that test as an intermittent
      test or flake (search the open issues for the test name);
    - the head commit has no earlier rerun: the pull request has no comment
      `<!-- aw:rerun sha=<head sha> -->` (at most one rerun per head commit).

    Then post that comment on the pull request, call
    `gh api -X POST repos/<repo>/actions/runs/<run id>/rerun-failed-jobs`,
    run `$AW release <who>` and claim again with `--skip` for the issue. A
    later run reviews the new result. Do not report `failed` for it. Never
    mark a check as optional or ignore it. A failure inside the diff, a
    failing test that no open issue tracks, or a second failure on the same
    head commit is a real failure (next item).
  - A check failed or the pull request has a merge conflict:
    `$AW report <who> failed -F <file>` with the failed checks or the
    conflict. No subagent is needed, except on the third review (below).
    When the failing test is outside the diff and no open issue tracks it,
    add the line `flake: <test name> outside the diff, no tracking issue,
    run <run id>`. The supervisor opens the tracking issue (aw-supervisor,
    G44).
- All checks are green and there is no conflict: give the verdict to one
  subagent with the Agent tool and `model: "opus"`. Its brief has: the
  repository and pull request number; the issue number; the REST calls for
  the pull request, its diff, its checks and whole files at the head branch;
  the repository rules file; and these rules:
  - review as a stranger would: trust only the issue, the newest
    `stage=spec` signal, the diff and CI;
  - compare the diff with the spec and each acceptance criterion; check that
    a test in the diff proves each criterion and that CI ran it;
  - read the acceptance criteria of the issue body, word for word, not only
    the criteria of the spec. A criterion of the issue that the diff does
    not prove is a finding, also when the spec dropped or changed it. It is
    not a finding only when a desk decision on record changed it (a `desk:`
    comment or a decision issue; write its link). Do not answer
    `VERDICT: passed` while such a finding is open (aw-supervisor G64;
    evidence: faberline/core#650, pull request 651);
  - when the pull request moves a dependency across a major version, read
    every `Cargo.toml` and the lock file at the head branch. A workspace
    crate that still names the old major version is a finding, unless the
    spec has a `stays: <reason>` line for it. Two major versions of the
    dependency in the lock file with no such line are a finding
    (aw-supervisor G65; evidence: faberline/core#648);
  - a small model wrote the code: look for tests that assert nothing,
    skipped or ignored tests, and changes outside the spec's files;
  - a lower `line` in `[standards.coverage]` of `aw.toml`, or a new
    `[[standards.coverage.exclude]]` whose reason the S8 page
    (`docs/standards/coverage.md` in aw, section "Excludes") does not
    allow, is a finding;
  - read only; do not run `aw`, `git` writes or `gh` writes;
  - the first line of the pull request body, `Closes #<n>`, is written by
    `aw` and links the issue; it is required, not a finding;
  - answer with the first line `VERDICT: passed`, `VERDICT: failed` or
    `VERDICT: closed` (on the third review also `VERDICT: blocked`), then
    the findings per file with a fix for each;
  - `closed` means that rework cannot save the pull request and a new start
    from the default branch costs less. Use it only for one of these, and
    name the one that applies with its evidence:
    - the default branch already has the change, or another pull request
      replaced this one;
    - the diff does not build what the spec asks for, so most of it must be
      written again;
    - the issue has two or more `stage=review` `failed` signals for this
      pull request and the same findings are still there;
    - the branch is so far behind that its conflicts touch most of the diff.
- Use the subagent's verdict. Do not change `failed` to `passed`. You may
  change `passed` to `failed` only for a fact you can show (a red check, a
  conflict, a file outside the spec). Only the subagent gives `closed`; do
  not choose it yourself.
- The third review is a diagnosis. When the issue already has two or more
  `stage=review` `failed` signals for this pull request, always give it to
  the subagent, also when a check failed or there is a conflict (the quick
  gates do not apply). Add to its brief the failed checks or the conflict,
  the earlier `failed` signals, and this task: read the issue, the newest
  `stage=spec` signal and the diff, and find why the rework does not
  converge. It answers with one cause on the first line:
  - `VERDICT: failed` — the spec is clear and the code is close. Give each
    remaining finding with the exact fix, so the next tdd run cannot miss it.
  - `VERDICT: closed` — the spec is clear but the pull request cannot be
    saved (the `closed` cases above).
  - `VERDICT: blocked` — the issue or the spec is the cause: it is unclear,
    it contradicts itself or the repository, it is too large, or a criterion
    cannot be tested. Name the sentence or criterion and say what is missing.
  - `VERDICT: passed` — all checks are green and the earlier findings are
    fixed.
- `blocked` from the diagnosis: `$AW report <who> blocked -F <file>`. Start
  the file with `spec unclear:` and the subagent's reason. The next spec run
  reads it, writes the spec again and moves the issue to `stage:spec`
  (section 2, step 2). The pull request stays open; the new spec says to
  keep it or to start again.
- `passed`: `$AW report <who> passed -F <file>` with the summary.
  `aw` squash-merges. It does not approve: the verdict is the review.
  A strict ruleset refuses a branch that is behind the default branch.
  Then `aw` updates the branch instead of merging. Its JSON
  has `"updated_branch": true`, the issue stays at `stage:review` and the
  claim becomes a `branch updated` note. CI runs again. This is not a
  failure; do not report `failed` for it.
- Only one review pull request per repository is brought up to date at a
  time. When another `stage:review` pull request is already up to date with
  the default branch, `aw` does not update this branch. Its
  JSON has `"waiting_for": <pr>`, the issue stays at `stage:review` and the
  claim becomes a `waiting to update` note. This is not a failure either.
  An up-to-date pull request counts only when every check that the repo
  ruleset requires exists on its head and none failed; a required check may
  still run. A pull request with a required check missing
  or failed cannot merge next, so it does not count and the behind branch
  is updated. When `aw` cannot read the required checks, it keeps the older
  rule (only a failed check frees the update) and the `branch updated` note
  says so. An up-to-date pull request of a lower
  priority label (for example `p2` against `p0`) does not count either; the
  higher-priority branch is updated at once.
- The same applies to a merge. When a pull request of a higher priority was
  just updated and its required checks still run, `aw`
  does not merge a lower-priority pull request of the repo. Its JSON has
  `"waiting_for": <pr>` and the claim becomes a `waiting to update` note.
  Merging it would make the `p0` branch behind again.
- `mergeable_state` `behind` alone is not a failure. Review as usual; `aw`
  updates the branch on `passed`.
- The newest `aw` comment on the issue is a `branch updated` or
  `waiting to update` note, and the head has no commit after it except an
  update merge from the default branch: the code was already reviewed. When
  all checks are green, report `passed` again without a subagent.
- `failed`: `$AW report <who> failed -F <file>` with the findings per file.
  `aw` sends the issue back to tdd.
- `closed`: `$AW report <who> closed -F <file>` with the reason and its
  evidence. `aw` comments the reason on the pull
  request, closes it without a merge, deletes its branch and sends the issue
  back to tdd. The next tdd run starts again from the default branch. When
  the default branch already has the change, say so in the file; the next
  spec run closes the issue.

## Repository notes

- `faberline/core` binds each issue to a reviewed CI contract in
  `.github/issue-ci-required-gates.json` (`qualification.contracts`).
  When CI says `linked issue has no reviewed contract`, the tdd pull request
  adds the contract for its own issue. Copy the shape of contract `100`:
  every category `required` with all existing checks of that kind,
  `additional` and `unresolved` empty, and `title_sha256` and `body_sha256`
  as the SHA-256 of the issue's exact title and body text (UTF-8).
  Put the same entry in `ci_handoff_policy.qualification.contracts`.
  Change nothing else in that file.

## Rules

- `aw` does every pull request, review, merge and signal comment, and the
  push of a finished stage. Do not do them with `git` or `gh`.
  The only other push is the work-in-progress push in tdd.
- Work only on the issue that `aw claim` gives. One claim at a time.
- When you stop with an active claim and cannot finish, run `$AW release <who>`.
- Run `$AW release <who>` only for a claim that this run made. `aw claim` can say
  that an issue is "still claimed by" your agent name. Another run of the same
  agent (a second routine) may hold that claim: leave it, do not release it.
  `aw release` and `aw report` refuse a tdd claim when this checkout is on another branch.
- Name the issue when you report or release: `$AW report <who> <outcome> --issue <N>`
  and `$AW release <who> --issue <N>`, with the number that `aw claim` gave you.
  Another run of the same agent may hold a newer claim. With `--issue`, `aw` uses
  the claim of that issue. When your claim is gone and your checkout is on the
  work branch of the issue, `aw report --issue` still writes the signal, with a
  note that the claim was lost. Never report on an issue that you did not work on.
- A tdd rework that pushed a head must end with `$AW report <who> ready` (when
  the work is done and the checks are green or still running), or with
  `blocked` and its reason. Do not end it with `release` and no word. A `release`
  of a tdd claim with a pull request posts a note on the issue; it does not
  replace the signal. When a sent-back issue already has a pull request head
  that is newer than the review `failed` signal and all checks are green, the
  rework is done: report `ready`.
- Never edit or delete a claim or signal comment (`<!-- aw:`). Only `aw` writes them.
- The claim comment is the only lock in this skill. `aw claim` prevents
  overlap; do not check for other workers in another way.
- Run builds and checks in the foreground and wait for them. Do not end the
  run while a command still runs.
- When a command is denied by a permission rule, do not work around it. Run
  `$AW release <who>` and name the command and the rule in the final answer.
  Exception: when a guard rejects only the shell form (for example a `trap`
  or a compound command), run the same action once more as one plain
  command. When that is also denied, release.
- `blocked` is for a decision that only a person can make, or for a refusal
  that this run cannot fix. Write the reason. An incomplete or unclear spec
  is `respec` (tdd). A too-large issue whose split needs no decision is
  `split` (spec).
- Local runs only: when `aw report` cannot push over HTTPS (no git
  credentials, or a token without the `workflow` scope for a change under
  `.github/workflows/`) and an SSH key works, run the same command once more
  with SSH for that command only:
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.git@github.com:.insteadOf GIT_CONFIG_VALUE_0=https://github.com/ $AW report ...`.
  Do not change git or `gh` configuration files.

## Final answer

Use the user's language. Give:

- the repositories you checked;
- the plan changes: label moves, triage, closed issues;
- each stage you did: issue, stage, outcome and pull request;
- why the run stopped;
- in a tdd or spec run: each repository skipped by backpressure, with the
  `backpressure:` line above;
- in a review run: `review waiting: <n>` (the count before the first claim), how
  many pull requests you reviewed, and each one you left because of a required
  check that was queued, missing, skipped or cancelled;
- each issue you skipped because it waits for an open issue or pull request,
  and what it waits for;
- for each repository, the count of open issues per `stage:` label;
- a milestone that is ready for release (section 2, step 4);
- the health: `正常` (normal) or `異常` (abnormal) with the reason.
