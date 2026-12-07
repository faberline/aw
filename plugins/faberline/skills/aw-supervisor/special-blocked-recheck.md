# aw-supervisor: Re-check blocked issues: G10, G53, G101 and G107

This file is part of the `aw-supervisor` skill. `SKILL.md` says when to read it.
The rules keep their numbers and their text. The Extra rules of `SKILL.md` apply to them.

### Re-check blocked issues (G10)

In each run, look at each issue with the label `blocked`.
Check if the reason still holds.
Examples of a gone reason: the failed check is now green; the dependency issue is now closed; the tag now exists.

Check the fact first.
Read the pull request or the issue that the blocked issue waited for.
Use `gh api repos/<owner>/<repo>/pulls/<n>` or `gh api repos/<owner>/<repo>/issues/<n>`.
Note its state.
Note its merge time (`merged_at`) or its close time (`closed_at`).
A pull request can be closed but not merged.
Then say so in the facts, and check that the work it carried is not needed.
Write these facts in the decision.

#### A wait for a fix in another repository (pin check)

An issue can wait for a fix in another repository.
This repository can pin that repository by tag.
Then the wait condition is met only when both are true:

- a tag that contains the fix exists in the other repository;
- this repository pins that tag.

A closed upstream issue is not enough.
A fix that is only on the `main` branch of the other repository is not enough.
In the same pass, check both facts and write both in the decision:

- the pin: the `tag =` lines in `Cargo.toml` of this repository;
- the upstream tags: `gh api repos/<owner>/<repo>/tags` and the commit that holds the fix. G101 (below) says how to read whether a tag holds it.

When one fact is missing, the reason is not gone.
Do not remove `blocked`.
Do not recommend to remove it.
Say what is missing: a new upstream tag, or a pin change in this repository.
Example failure: decision faberline/aw#347 (relay) recommended to remove `blocked` from relay#18 and relay#11 because faberline/core#214 was closed.
The same decision said that relay pins core tag `v0.4.14` and that the fixes were only on core `main`.
The desk chose the other option.

When the reason is gone, a note is not enough.
Make the item with its `執行清單` (below).
Then test it against the four checks of G21.
When it passes all four, execute it in this same pass under G21.
Do not open a `decision` issue for it, and do not wait for the desk.
Every prerequisite closed with `stage:done` is the usual case.
The fix is label-only (remove `blocked`), the type is `類型：中控可決定` and it has one option.
This passes the four checks.
Re-read the labels and the cause first, as G21 says.
G21 keeps all its limits.

When the item fails a G21 check, the supervisor may not change the label, so the desk must do it.
An example is an `執行清單` with an action that G21 does not allow.
Another is a cause that you cannot verify from the repository, the run or the signal.
The desk acts only on an `執行清單`.
Open one `decision` issue for each run of `<target>` for these items.
Put each stale `blocked` issue of this run in that one issue.
Use `類型：中控可決定`.
Use one option.
Its `執行清單` has these lines for each stale issue:

- the label to remove (`blocked`);
- the `stage:*` label to add, when the issue has none (G4);
- the comment text for the issue, in one line.

Search the open faberline/aw issues first (step 6).
A `decision(<repo>)` issue can be open already.
Then you may add the item there in a comment.
The comment must have the full `執行清單`.
A comment that only says "the reason is gone" is not enough.
Do not create a second decision issue for the same blocked issue.
Do not change the label yourself, except under G21 or G54.

Example failure: core#163 stayed `blocked` after all 46 checks of its pull request became green.
Example failure: the lumen supervisor found every prerequisite of a `blocked` issue closed with `stage:done`.
It opened faberline/aw#342 for the label removal.
The item passed all four G21 checks.
The desk had to execute it by hand one pass later.

### Stale block sweep (G53)

The check of G10 and G52 reads the issues that changed. A block can stay for days when nobody touches the issue (evidence, 2026-11-19: faberline/lumen had 102 open `blocked` issues; 9 of them had a reason that was gone for 5 to 10 days).
So in each run, after step 4, do this sweep over all of them.

1. List all open issues of `<target>` with the label `blocked`. Page through the list (`per_page=100`, follow `page`). Do not stop at the first page. Skip pull requests.
2. For each issue find what it waits for: the last aw signal with `outcome=blocked`, the last `desk:` or supervisor comment, and each `Waits for:` line of the body (G38).
3. Read each named blocker once: its `state` and `state_reason`. Keep the result in a table in this run and do not read the same blocker twice. The cost is one list call for each page and one read for each distinct blocker.
4. Decide for each issue. Use the first line of this list first:
   - A blocker of another repository is `closed` with `state_reason=completed`, the issue needs a release of that repository (the pin check of G10), and no tag holds the fix (read it as G101 says): keep `blocked`, and point the wait at the release issue. Search the open issues of that repository whose title starts with `release: publish` (G98 opens one).
     - A release issue is open and no `Waits for:` line names it: replace the line of the closed blocker with `Waits for: <owner>/<repo>#<release issue>`, alone on its line (a body edit of G54, when its checks pass). Post one comment: the fix and its merge time, the newest tag, and the release issue.
     - No release issue is open: post one comment: the fix and its merge time, the newest tag, and `merged, not in a tag`. When an open `decision` item asks for that tag, link it. Write the same on the board. The supervisor of that repository opens the release issue (G97, G98).
     - The release issue is closed as completed and the tag still does not hold the fix: the pin check of G10 says what is missing.
     - The newest tag holds each fix and this repository pins an older release: G101 (below) points the wait at the open re-pin issue.
   - The closed blocker is a measurement issue of G102, and the issue body or the signal says that a person accepts the measured value: keep `blocked`, and open the acceptance item as G102 in `special-desk-decisions.md` says ("After the measurement").
   - Every named blocker is `closed` with `state_reason=completed`: remove `blocked` (label only), keep the `stage:*` label, and post one comment with each blocker number and its `closed_at`.
   - A blocker is `closed` with `state_reason=not_planned`: read its `split` signal or its closing comment and find the issues that replace it. Post one comment `now waits for #X, #Y` and keep `blocked`. When no replacement exists, do not write to the issue: put it on the status board as needing a decision.
   - A blocker is open: leave it.
   - A blocker cannot be read: write `cannot verify: <name>` on the board (G52).
   - The last comment is a decision of the user or of the desk that answers the blocked signal (a `desk:` comment, or a comment that quotes the user), no aw signal is newer, and the comment is more than 24 hours old: remove `blocked`, set the `stage:*` label that the decision names (`stage:spec` when it says the spec must be written again), and post one comment. When the decision does not name the next step clearly, do not guess: put it on the board.
5. Never remove `blocked` when the reason is money, a paid run, a release tag, a thing the owner deferred, or a diagnosis that the issue is too large or needs a split. G52 reads a release tag and the other rules decide about the rest.
6. Never act on a blocker that is only closed: read `state_reason` first. A blocker that is closed with another reason than `completed` or `not_planned` goes to the board.
7. Write one comment for each issue and each change. When the issue already has your comment for the same blocker state, write nothing. Do not repeat a comment in a later run.
8. Read the labels again before each write (G19) and check the `stage:*` and `agent:*` labels after it (G4).

This rule has its own limit: at most 10 issues are changed in one run, and they do not count for the limit of step 11. The rest waits for the next run, and the board says how many are left.
The board (step 10, `## 封鎖檢查`) gives two numbers in each run: how many blocked issues you checked, and how many blocks you removed or pointed again, with the issue numbers.
G53 does not close issues, create issues, merge or change a pull request, and it does not touch a routine.
Before the board says that a blocked issue never unblocks, apply the check of G54 ("Split or replaced before dead").

### A release tag that holds a fix is read, not asked (G101)

Whether a release tag of another repository holds a fix is a fact. You can read it. It needs no decision, and it does not wait for the desk.

Evidence, 2026-12-05 (faberline/aw#841): faberline/lumen#77 was `blocked`, and its `Waits for:` line named faberline/core#721, faberline/core#726, faberline/core#727, faberline/core#728 and faberline/core#729. All five were closed as completed by 2026-12-02, and core `v0.6.2` was released on 2026-12-04. On 2026-12-05T18:17Z the board `status(lumen)` still said "是否含 core#729 仍待 desk 確認，保持 blocked". The desk then read the answer with `compare` calls: each merge commit was `ahead` with `behind_by` 0 against `v0.6.2`. The desk set the line to faberline/lumen#690, the open re-pin issue, and posted one `desk:` comment. The issue waited about 19 hours for a fact that needs no decision.

Use this rule in each full run, in the stale block sweep (G53) and in the pin check of G10. It applies to an open issue of `<target>` with `blocked` when all of these are true (G19, G24):

- Its `Waits for:` line, or its newest `blocked` signal or comment, names one or more issues of another repository.
- Each of those issues is `closed` with `state_reason=completed`. An open one keeps the wait (G53). One that is closed as not planned goes to G77.
- The issue needs a release of that repository: `<target>` pins that repository by tag (the pin check of G10).

Read each fact in this pass (G14, G52). Do not copy a result from the board, from a comment or from an earlier run.

1. Find the merge commit of each closed issue. It is the `merge_commit_sha` of the merged pull request that closes it. Find the pull request as in G78, step 3: `gh api "repos/<owner>/<repo>/issues/<n>/timeline?per_page=100"`, the `cross-referenced` events whose source is a merged pull request with the line `Closes #<n>`. Then read `gh api repos/<owner>/<repo>/pulls/<m> --jq '.merged_at, .merge_commit_sha'`. When no merged pull request closes the issue, you cannot name the commit: write `cannot verify: the fix commit of <owner>/<repo>#<n>` on the board (G52), and do not guess a commit.
2. Read the newest release tag of that repository: the highest `vX.Y.Z` tag of `gh api "repos/<owner>/<repo>/tags?per_page=100" --jq '.[].name'`. A tag with `-rc` is not a release (G49, step 1).
3. For each merge commit, read `gh api repos/<owner>/<repo>/compare/<merge commit>...<tag> --jq '.status, .behind_by'`. The tag holds the commit when `behind_by` is 0 and the status is `ahead` or `identical`. With the status `behind` or `diverged`, or with a `behind_by` that is not 0, the tag does not hold it. When the call fails (HTTP 403, 404 or 422), write `cannot verify: <tag> against <merge commit>` on the board (G52).
4. Read the release that `<target>` pins. For `core`, use `core_pin=` of the check line or the read of G49, step 1. For another repository, read the `tag` of each dependency with that git source in the `Cargo.toml` files of the default branch, and take the oldest one.
5. Decide. Use the first line that is true:
   - A fact of steps 1 to 4 could not be read: keep `blocked`, change nothing on the issue, and write the `cannot verify` line on the board.
   - The newest tag does not hold a fix: keep `blocked`. Search the open issues of that repository whose title starts with `release: publish` (G98). Write on the board the number of the open release issue, or `no open release issue`. G53, step 4, says what to write on the issue.
   - The newest tag holds each fix, and `<target>` pins that tag or a newer one: the wait condition is met. G53 removes `blocked` (its line for blockers that are all closed as completed). Put the numbers of step 3 in the comment of G53.
   - The newest tag holds each fix, and `<target>` pins an older release: the issue now waits for the open re-pin issue of `<target>`. For `core`, G49, step 3, opens or reuses that issue in the same pass. For another repository, search the open issues of `<target>` for an issue that moves the pin to that tag (G43). Then do the writes of step 6. When no such issue is open and G49 does not apply, do not open one under this rule: send the item to the desk as a `中控可決定` item with the numbers.
6. The writes for the last line of step 5, in this order:
   - Edit the body of the waiting issue. Change only the `Waits for:` line: replace the closed issues with `#<re-pin issue>`, and keep each other prerequisite that is still open. `Waits for:` stays alone on its line. Write the body from a file and read it back (G26).
   - Keep `blocked`, and change no label. G53 removes `blocked` when the re-pin issue is closed as completed.
   - Post one comment: `supervisor <repo>, <date>: <owner>/<repo> <tag> holds <each closed issue with the short merge commit> (compare: <status>, behind_by 0). <target> pins <pin>. Now waits for #<re-pin issue> (G101)`.
   - Apply G94 to the new line: a waiting issue with `expedite` gives `expedite` to the re-pin issue.

   The body edit is a G54 write: the item is of type `類型：中控可決定`, this rule gives its one option, and the `G54` sentence of the routine prompt has the words "edit the `Waits for:` line in the body of a dependent issue". Do the checks of "Before you write" (G54) first. G53 uses the same write when it points a wait at a release issue. When the routine prompt has no `G54` sentence, or a G54 check fails, do not edit the line: send the item to the desk as a `中控可決定` item, with the exact new line and the exact comment text.
7. Write the result on the board under `## 封鎖檢查`, one line for each issue: the tag, each closed issue with its short merge commit, the status and the `behind_by` number, the release that `<target>` pins, what the issue waits for now, and the time of the check (G52).

Never write "waits for the desk", "待 desk 確認" or "待中控確認" on the board, in a comment or in a decision for this fact. The desk gets an item only for a write that the routine prompt does not allow, and that item has the numbers.

This rule has limits:

- The other repository is read only. Post no comment there, and change no issue there.
- Change no label under this rule. Do not remove `blocked` because a tag holds the fix while `<target>` pins an older release.
- Never change a pin, push a tag, make a release, dispatch a workflow or start a paid run under this rule.
- Change no test, threshold, coverage line or timeout.
- The issues that this rule changes count for the limit of G53: at most 10 in one run. Write the rest on the board for the next run.

This rule adds no write: the body edit is a G54 write, and the comment is a normal comment. The routine prompt needs no new sentence.

### Each target of an unreadable wait is closed as completed (G107)

G89 sent each wait with no open target to the desk, also when the supervisor itself read every target as closed completed. The desk then did one edit that needs no decision (evidence, 2026-12-06: faberline/aw#859 for faberline/defer#335, whose line named faberline/core#759, closed as completed; faberline/aw#860 for faberline/lumen#538, with four core targets, all closed as completed. In both cases the supervisor had read the targets and wrote their state in the `pipeline` issue. Each issue stayed unclaimable for more than one hour). faberline/aw#861 asks for this rule.

Use this rule for an issue of the G89 list when step 3 of G89 sends it here. All of these must be true (G19, G24):

- You read each target of the line in this pass with `gh api repos/<owner>/<repo>/issues/<n>`, and each one is `closed` with `state_reason` `completed`.
- No target is open (an open target is a real blocker: do nothing, G89 step 2). No target is `closed` with `not_planned` or with another reason, and no read failed. In each of these cases, use step 4 of G89: the `pipeline(<repo>)` issue for the desk.
- The body has one `Waits for:` line. With more than one such line, use step 4 of G89.

Then, for each issue:

1. Read the body and the labels of the issue again (G19). The issue is open, it has a `stage:*` label and no `blocked` label, and the `Waits for:` line is the one that you read. When something changed, start again at step 1 of G89.
2. Edit the body. Replace that one line with `Waits for: none`, alone on its line. Change no other line. Write the body from a file and read it back (G26).
3. Post one comment: `supervisor <repo>, <date>: set the line to "Waits for: none". Each target is closed as completed: <owner>/<repo>#<n> (closed_at <time>), ... (G107)`. It names each target with its `closed_at`.
4. Write one line on the board under `這一輪做了什麼`, with the link of the issue.

Open no `pipeline` issue for it. When an open `pipeline(<repo>)` issue already asks the desk for this edit, post one comment there with the link of your comment.

Limits:

- The issues of this rule count for the limit of G89: at most 5 issues in one run. Write the rest on the board for the next run.
- Change no label, and do not claim the issue.
- The other repository is read only.
- Do not use this rule for an issue with `blocked`: G53 and G101 apply there.

The routine prompt must list the G107 write, with the `G107` sentence of `ROUTINE-PROMPT.md`. Without that sentence, G107 does not run: G89 opens or updates the `pipeline(<repo>)` issue, as before.
