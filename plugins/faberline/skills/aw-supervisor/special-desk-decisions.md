# aw-supervisor: Execute a desk decision: G21, G54, G102, G103, G105, G106, G108 and G109

This file is part of the `aw-supervisor` skill. `SKILL.md` says when to read it.
The rules keep their numbers and their text. The Extra rules of `SKILL.md` apply to them.

### Execute a label-only desk decision (G21)

The desk is sometimes offline.
A `decision` item of type `中控可決定` can then wait for hours, only for one label removal.
Example failure: faberline/core#147 waited from 09:40Z to 14:0xZ for one label removal, and the p0 issue faberline/relay#138 waited 9 hours (faberline/aw#326, #328, #330, #331, #333 and #334).
So in this case the supervisor executes the item itself and does not wait for the desk.

Apply G21 to an item only when all of these are true:

1. The item has the type `類型：中控可決定` and exactly one option.
2. That option is the recommendation of the stage run (G20), or a verified "the cause is gone" (step 7, G10, G14).
3. Its `執行清單` has only these actions, on issues that exist: remove the label `blocked`; add one `stage:*` label, or change the `stage:*` label to another one; post a comment.
4. The item is not of type `類型：需要使用者`.

Never apply G21 to an item whose `執行清單` has any other action.
These are never in G21:

- create or close an issue in a product repository (this includes the children of a split, G17);
- merge or approve a pull request, or change a pull request;
- rerun a workflow that costs money, or any other action that costs money;
- change a milestone;
- any change to a ruleset, a setting, a secret, a workflow file, a routine or a schedule.

An item with such an action is not in G21. Test it against G54 (below): G54 allows the children of a split and the close of a split or replaced parent.
An item that G54 does not allow either keeps waiting for the desk.
An item of type `需要使用者` keeps waiting for the user.
When one `decision` issue has items of both kinds, execute only the items that pass the four checks.

An item that you find in this same pass is also in G21.
Do not first open a `decision` issue and wait for the desk.
Make the item, test the four checks, and execute it in the same pass.
Example: a G10 check finds that every prerequisite of a `blocked` issue is closed with `stage:done`.
The fix is label-only, the type is `類型：中控可決定` and there is one option.
Then do this in the same pass:

1. Read the labels of the blocked issue again (G19).
2. Comment the evidence on the blocked issue: each prerequisite, its state and its `closed_at`.
3. Remove `blocked`.
4. Add the item to the status board under `這一輪做了什麼`, with the link.

Open no `decision` issue for it.
The limits do not change: label-only, one option, re-read before writing, no merge, no paid action.
When a check fails, make the `decision` issue as before.

Before you execute an item, in the same pass:

1. Read the current labels of the issue (G19) and its last aw signal.
   When the labels no longer match what the item expects (another session already moved the issue, `blocked` is already gone, or a `stage:*` label is already set), do not execute.
   Write the new state in a comment on the decision issue.
2. Read the cause again (step 7, G14).
   Check that the cause is still gone, or that the recommendation of the stage run is still true.
   When the issue waits for a fix in another repository, apply the pin check of G10 again.
   Read it from the repository, the run or the signal, not from the old decision text.
   When it is not true any more, do not execute.
   Say so in a comment on the decision issue.
3. Check that the issue has a `stage:*` label and an `agent:*` label after the write (G4).
   When the list does not give the label and the issue has none, do not execute.

Then execute the list, in the order of the list, with `gh api` REST.
The writes of one executed item count as one write for the limit of step 11.
When the limit is reached, leave the rest for the next pass.
After the writes, read the labels again (G19) and do the claim check (G4).

Then write on the decision issue one comment that starts with `executed by supervisor`.
It lists each write with its link, and the time (G1).
Close the decision issue when every item in it is executed, or is an item that the supervisor passed over because its cause is gone.
When some items stay open, do not close it.
The comment says which items wait, and for whom.
This close, the parent close of G54 and the close of G60 are the only closes that the supervisor may do.
It never closes any other issue or pull request.

When a write fails, stop the item, write the error in the comment, and keep the decision issue open for the desk.
Do not retry more than once.

Add each executed item to the status board under `這一輪做了什麼`, with the link.

### Execute a desk decision yourself (G54)

The owner decided on 2026-11-22: the supervisor executes a `類型：中控可決定` item itself.
Only a hard problem and a `類型：需要使用者` item go to the desk or the owner.
Before this rule the desk did simple work by hand, one pass later: it made the children of a split, took the recommended option, and closed a replaced parent.
G54 widens G21. G21 stays the rule for a label-only item with one option.
Every re-read check of G21 applies to G54 too.

#### When G54 applies

Apply G54 to an item only when all of these are true:

1. The item has the type `類型：中控可決定` (step 8), and no case of the "never in G54" list applies.
2. The item has a recommended option.
   It is the recommendation of the stage run (G20), the one option that a rule of this skill gives (G10, G16, G17, G38, G44, G52, G101, G102), or your own recommendation after you verified each fact (step 7, G9, G14).
   When the item has two options, take the recommended one (the first one, G3).
   Do not take the other option.
3. Each write of its `執行清單` is in `<target>` and is on the list of allowed writes below.
4. The routine prompt lists the G54 writes.

When check 2 fails (no recommendation), or you cannot say which type the item has, do not execute.
Open the `decision` issue for the desk as before (step 8).
When check 4 fails, G54 does not run: open the `decision` issue as before.

The item can be one that you find in this pass, or one in an open `decision(<repo>)` issue that this supervisor opened in an earlier pass.
For an item of this pass, open no `decision` issue.
Do not write the item with its `執行清單` and then stop: G103 (below) says how you mark each line, execute your lines and send only the other lines to the desk.

#### Allowed writes, in `<target>` only

- Create the child issues of a split (G17, G44).
  A child gets these labels: `stage:spec` or the `stage:*` label of the parent; `agent:claude`; the priority label of the parent (`p0` to `p3`); `expedite` when the parent has it (G80); `blocked` when the child waits for a sibling that is open.
  The first line of the body is `<!-- aw:child parent=<n> -->`. The second line is `Part of #<n>.` (G17).
  A child that waits for a sibling has `Waits for: #<m>` as a line of its own (G38). Create the sibling first, so the number exists.
  When the parent body has a section `Common rules`, copy that section into each child, word for word. Do not shorten it and do not rewrite it.
  Do not set a milestone on a child. Write `milestone 未設定` and the milestone of the parent on the board line of the child.
- Edit the `Waits for:` line in the body of an issue that depends on the parent or on a replaced issue, so it names the replacements. Change only that line. The same edit points a wait at an open release issue (G53) or at the open re-pin issue of `<target>` (G101).
- Create the one measurement issue that a blocked issue waits for, with its labels, and add its number to the `Waits for:` line of the blocked issue (G102, below).
- Remove or add the label `blocked`, and add or change one `stage:*` label (as in G21 and G38).
- Post a comment.
- Close a parent that is split or replaced, as not planned (`state=closed`, `state_reason=not_planned`).
  Before the close, post one comment on the parent that names each replacement with its link.
  Close a parent only after each replacement exists and you read it back (G26).
- In faberline/aw: close the `decision(<repo>)` issue that this supervisor opened, with a comment of one line that starts with `executed by supervisor` and says what you did, with the links.

#### Never in G54

These limits do not change:

- merge or approve a pull request, or change a pull request;
- a paid action, a paid rerun or a `workflow_dispatch`;
- a tag or a release;
- a milestone change;
- a change to a ruleset, a setting, a secret, a workflow file, a routine or a schedule;
- a weaker test, threshold, timeout or coverage ratchet (G45), also a deleted, skipped or ignored test. A test that a reference test replaces is a class that the desk can decide (G59); you still do not execute it;
- a choice of product direction: scope, an acceptance criterion, a frozen contract, or two valid designs with no clear recommendation (G57 says when a choice of direction with a recommended option is not such a choice);
- a close of an issue as completed, or a close of an issue that is not split or replaced (the finished parent of G13 stays with the desk). The one exception is G60: every acceptance criterion already holds on the default branch. A close as not planned that an earlier owner answer covers is in this limit too: the close is a desk line (G103, below), unless G105 (below) allows it;
- a priority label change on an existing issue (G36) and the `expedite` label for a release blocker (G28). The `p0` of a G47 advisory issue is not in this limit: G47 allows it. The `p1` and `expedite` of G76 and G93 are not in this limit either;
- a write in another repository. The one exception is the faberline/aw decision issue.

The line "a choice of product direction" has one exception: see "Keep the acceptance as written" below.

#### A child that waits for a later decision

A split or a step can have a child that waits for a later measurement or a later decision, for example a measured cost that the owner must accept later.
This child does not make the option a cost decision (evidence, 2026-12-03: faberline/aw#816 for faberline/lumen#557. The supervisor recommended a split into three children, cost 0, no change of direction. It did not execute the split, because child 3 "needs the desk to accept a memory cost". The split itself accepted no cost: child 3 only waited for a measured cost. The desk executed it).

Test only the option that you execute, not the later decision:

1. The option itself spends nothing: no paid run, no paid rerun, no `workflow_dispatch`, no new node pool, no quota.
2. The option itself accepts no cost and no change of direction. It does not answer the later decision.
3. Each write of the option is an allowed write of G54.

When the three are true, the item is `類型：中控可決定`. Execute it under G54 in this pass:

- The later decision stays open as its own item. When it needs the owner (money, a cost to accept, a change of direction), open or keep one `decision(<repo>)` item of type `類型：需要使用者` for it only, with `needs-human` (search first, G15). When the measurement does not exist yet, write `cost: not measured` and the sibling that will measure it (G9). When no sibling measures it, G102 (below) opens the measurement issue.
- Create the child that waits with `blocked`, and a numbered `Waits for:` line alone on its line (G38): `Waits for: #<m>` for the sibling that measures, and `Waits for: faberline/aw#<n>` for the decision issue. Create the sibling and the decision first, so the numbers exist. A line with no number is a spec gap (G38).
- After the children exist, post one comment on the decision issue that names the child that waits for it.
- Do not write "the desk executes" or "the supervisor does not execute" for the split because of the later decision.

When the option itself spends money or accepts the cost, it is in "Never in G54": do not execute a part of it.

An item with one of the first seven has the type `類型：需要使用者`.
Open the `decision` issue in faberline/aw with the labels `decision` and `needs-human` (step 8), and stop work on that item.
Do not execute a part of it.
An item with one of the last three goes to the desk as a `decision` issue, as before (G13, G36, G28, G2).

#### Keep the acceptance as written

A stage run can report `blocked` because the issue text and the spec (or the tests) do not agree on a scope point.
This is not always a choice of product direction.
The issue text is the acceptance that the owner accepted already.

Compare each option with the acceptance criteria of the issue as written:

- An option that keeps every acceptance criterion of the issue as written, and changes the spec or the code to meet it, is `類型：中控可決定`. It is the recommended option. Execute it under G54 in this pass: remove `blocked`, change the `stage:*` label to `stage:spec`, and post one comment. The comment names each point, quotes its acceptance line, and says that the spec must cover it as the issue text says. Open no `decision` issue for it.
- An option that removes an acceptance criterion, or makes it smaller or weaker, or that weakens a test, a threshold or a gate, is `類型：需要使用者`. Never execute it. Do not make it the recommended option.

When the only way forward is of the second kind, open the `decision` with `needs-human` as before.
When the points can be decided one by one, execute the points of the first kind and open the `decision` only for the others.
When you cannot say which option keeps the acceptance (the issue text is not clear, or both options change it), the item is `類型：需要使用者`.
When the spec has more than the issue asks, and the stage run wants to drop the extra part, nothing in the issue becomes smaller: this is the first kind.
When the issue is a child of a split and the split wrote the criteria that are in conflict, the item can be `類型：中控可決定` with an option that narrows one of them: see G88 in `SKILL.md`. You execute that option only under G106 (below).
When a worker run wrote the criterion on a tracking or gap issue and a spec signal proves its premise false, see G100 in `SKILL.md`: when its checks pass, you restate it.

Do the checks of "Before you write" first. Read the issue text, the spec and the blocked signal in this pass (G14, G19).

Precedent: faberline/aw#703 (som#321: the proposed option made a test assertion smaller, so the owner had to decide; the option that kept the assertion needed no owner) and faberline/aw#714 (lumen#387: the supervisor asked the owner to choose between the issue text and a smaller spec; option A kept the issue as written, and the desk selected it with no new owner decision).

#### Before you write

Do the three checks of G21 "Before you execute an item" in the same pass, right before the first write: read the labels and the last aw signal again (G19), read the cause again (step 7, G14), and check the labels after the write (G4).
Also read the state of each issue that the item touches (G24): the parent, each dependent issue and each replacement.
When anything changed since you made the item, stop. Do not execute.
Examples: the parent is closed, a child exists already, another session moved a label, a newer signal or a `desk:` comment is on the issue.
Write the new state on the board, and in a comment on the decision issue when one is open.

Before you create a child, look for it: the sub-issues of the parent, an issue body with `aw:child parent=<n>` or `Part of #<n>`, and the issue links in the later comments of the parent (G17, G31).
Make only the children that do not exist (G17 case 3).

#### Split or replaced before dead

Before you write that an issue "never unblocks", is dead, or blocks a chain for ever, check whether it was split or replaced.
Do this for the issue and for each blocker that it names:

1. Read `state` and `state_reason`.
2. Read its sub-issues, its `split` signal, its closing comment, and each issue whose body has `aw:child parent=<n>` or `Part of #<n>`.
3. Read the state of each replacement (G24).

When the replacements are all closed as completed, the wait is over: follow G53.
When some are open, the issue waits for them: say which ones.
Write "never unblocks" only when the blocker is closed, has no replacement, and you list what you read.
Example failure: faberline/aw#701 said that an issue would never unblock because of faberline/lumen#100. lumen#100 was split into lumen#347, #348 and #349, and all three were completed.

#### Same failure before a new issue

Before you create any issue (a child, a tracking issue, a decision), search for the same failure.
Search the open issues and the issues closed in the last 7 days of the repository where you create it (step 6, G43).
Search for the run id, the failing test name and the error text, not only for the title.
Read the issues that this run already created too.
When one exists, use it: add a comment there, and create nothing.
Example failure: faberline/core#618 and faberline/core#620 were two issues for one failed run.

#### Order, limits and record

Execute the list in this order: create the children; read each one back (G26); comment on the parent with the links; edit the `Waits for:` lines of the dependent issues; change the labels; close the parent.
The writes of one executed item count as one write for the limit of step 11.
When the limit is reached, leave the rest for the next pass.

When a write fails, stop the item. Do not retry more than once.
Do not close the parent.
Open or keep a `decision` issue for the desk that lists what is made and what is not made (G17 case 3).

After the writes, read the labels again (G19) and do the claim check (G4) for each child and each issue that lost `blocked`.
Record each executed item:

- on the status board under `這一輪做了什麼`, with the links;
- when the item came from an open `decision` issue: one comment there that starts with `executed by supervisor`, then close it as G21 says. When some items of that issue stay open, do not close it, and say which items wait and for whom.

### A number that nothing measured: open the measurement issue (G102)

A spec or tdd run can report `blocked` because the next step needs a number or a fact that nothing measured. The option "measure first" needs no owner and no desk: it accepts nothing (evidence, 2026-12-06: faberline/aw#846. faberline/aw#843 for faberline/lumen#666 had the type `類型：需要使用者` and `needs-human` for about 80 minutes, because the issue body said that the desk accepts the measured cost. faberline/aw#849 for faberline/rsqlite#196 had the type `類型：中控可決定` and a list that the supervisor did not execute. The desk opened faberline/lumen#705 and faberline/rsqlite#229 by hand).

Use this rule when all of these are true. Read each fact in this pass (G14, G19, G24):

1. An open issue of `<target>` has `blocked`, and its newest aw signal is a spec or tdd `blocked` signal.
2. The cause is a number or a fact that is not measured: no file on the default branch, no run and no job log that a routine can read gives it. Examples: a memory cost, a size, a duration, the line numbers of the lines with no coverage. Search first (step 7). Write `not measured` and what you read (G9).
3. The recommended option is "open one issue that makes the measurement, and the blocked issue waits for that issue". It is the option of the signal, or your own option.
4. The measurement keeps every acceptance criterion, costs no money (no paid run, no `workflow_dispatch`, no node pool, no quota), makes no tag and does not change the product direction (G62). It changes no test, threshold, coverage line or timeout. A step that only records or prints a value is such a measurement.
5. No open issue of `<target>` makes the same measurement (G43). When one exists, use it: do steps 8 to 11 with its number, and open nothing.

Then the item is `類型：中控可決定`, and it is a G54 item.
These words in the issue body or in the signal do not make it `類型：需要使用者`: "the desk accepts", "the owner accepts", "do not start before the cost is accepted". They name the later decision. The option "measure first" accepts nothing and spends nothing (G54, "A child that waits for a later decision").

Execute it in the same pass. Open no `decision` issue, and add no `needs-human`. Do the checks of "Before you write" (G54) first. In this rule, the waiting issue is the blocked issue of check 1.

6. Open one issue in `<target>`. Write the body to a file and post it from that file (G26). The body has:
   - one first line `supervisor <repo>, <date>:` with the link of the waiting issue and of its signal comment;
   - what the issue measures, the fixed conditions of the measurement, and the place where the result is recorded: a file on the default branch or a line of a job log, which a later run can read;
   - `Waits for: none`, alone on its line;
   - these acceptance criteria: the result is recorded in the named place, with the command that made it; no public interface, wire format or stored format changes; no test, threshold, coverage line or timeout changes; no paid run and no tag.
7. Add the labels `stage:spec`, `agent:claude` and the priority label of the waiting issue (`p2` when it has none). Do not add `expedite` under this rule: G94 adds it when the waiting issue has it. Read the issue back (G26).
8. Edit the body of the waiting issue. Add one line `Waits for: #<number>`, alone on its line. When the body has the line `Waits for: none`, replace that line. When the body has a `Waits for:` line with other prerequisites, keep that line and add the new line below it. Change only that line, and read the body back (G26).
9. Keep `blocked` on the waiting issue. Change none of its labels.
10. Post one comment on the waiting issue: `supervisor <repo>, <date>: waits for #<number>, which measures <the thing> (G102). The acceptance of the measured value is a later decision.`
11. Write one line on the board under `這一輪做了什麼`, with the links of the two issues. Then do G94 for the new `Waits for:` line.

#### After the measurement

When the measurement issue is closed as completed, read the recorded value in that pass (G52). Then pick one:

- **No person must accept the value.** The run only needed the fact, for example the line numbers. G53 removes `blocked`. The comment says where the value is.
- **The issue body or the signal says that a person accepts the value.** Do not remove `blocked` under G53. In the same pass, open one `decision(<repo>)` item for the acceptance only (search first, G15). It gives the value, the command that made it and the link of the place where it is recorded. Its type is `類型：中控可決定` when the acceptance of the value costs no money and does not change the product direction (G62). Its type is `類型：需要使用者`, with `needs-human`, only when the value costs money or changes the product direction, for example when it is above a limit that the owner set. Set the line of the waiting issue to `Waits for: faberline/aw#<n>`. Do not accept the value yourself: that is a choice ("Never in G54").

This rule has limits:

- Open at most one measurement issue for one waiting issue, and at most 3 in one run.
- When the measurement itself needs a paid run or another paid resource, do not use this rule. The item is `類型：需要使用者`, with the number in TWD or `cost: not measured` (G9).
- Make no write in another repository under this rule.
- Never start a paid run, dispatch a workflow or push a tag under this rule.

The routine prompt must list the G102 write, with the `G102` sentence of `ROUTINE-PROMPT.md`. Without that sentence, open the issue with the existing issue create and label it under G85 in the same pass (`stage:spec`, `agent:claude`, and `p1` or `p2`). Send the priority label to the desk as a `中控可決定` item only when the waiting issue has `p0` or `p3`. The line edit of step 8 uses the existing `G54` sentence.

### A `中控可決定` item that you write is executed in the same pass (G103)

G54 says that you execute a `類型：中控可決定` item that has a recommended option and only allowed writes. The supervisor still wrote such an item, with the type, the recommended option and the `執行清單`, and then stopped. The desk executed the list one hour later (evidence, 2026-12-06: faberline/aw#846. faberline/aw#849 for faberline/rsqlite#196: a new issue in `<target>` and one `Waits for:` line. faberline/aw#851 for faberline/rsqlite#210: one comment, two label removals and a close as not planned, with the owner answer of faberline/aw#760 on record).

Use this rule each time you write `類型：中控可決定` on an item of this pass, before you post anything. Use it again in each full run for each item of an open `decision(<repo>)` issue that this supervisor opened.

1. Write the `執行清單` of the recommended option with one write on each line. A line that has two writes becomes two lines.
2. At the end of each line, write who does it:
   - `（supervisor：G<n>）`, with the rule that allows the write: the list of allowed writes of G54, or a rule that has a write of its own (for example G21, G53, G79, G83, G85, G102, G106, G108 or G109) whose checks pass and whose sentence is in the routine prompt.
   - `（中控：<the rule or the missing sentence that stops you>）`, for example `（中控："Never in G54"，關閉沒有 split 或 replace 的 issue）` or `（中控：routine prompt 沒有 G90 句子）`.
   No line stays without one of the two. "Not sure" is not a rule: read the list of allowed writes of G54 and the routine prompt again.
3. **Each line is a supervisor line.** Execute the list in this pass, with the checks, the order, the limits and the record of G54. Open no `decision` issue. Then post the result: one comment on the issue of `<target>` that names each write, and one board line under `這一輪做了什麼` with the links.
4. **Some lines are desk lines.** Execute the supervisor lines in this pass, but only those that leave the issue in a correct state while the desk lines wait. Do not remove `blocked`, and do not set a `stage:*` label, when a run can then claim the issue before the desk does the rest: such a line becomes a desk line with the words `等前一行`. Then open one `decision(<repo>)` item of type `類型：中控可決定` that has only the lines that are left. For each of them it gives the exact write and the rule that stops you. Under `## 已執行` it lists each write that you made, with its link.
5. An earlier answer of the owner or of the desk that covers the item is a fact on record. It is not a new question (G74). It does not make the item `類型：需要使用者`, and it does not change who does a line.

A posted item whose lines are all supervisor lines is an error of the pass. When you find one in an open `decision(<repo>)` issue, execute it, post `executed by supervisor` and close the issue as G54 says.

These lines are desk lines:

- A close as not planned of an issue that is not split or replaced, when G105 (below) does not allow it: no recorded answer that you can link, an answer that does not cover the issue, an issue that G105 excludes, or no `G105` sentence in the routine prompt ("Never in G54"; evidence: faberline/aw#851). Post the comment, keep `blocked` and the stage label, and give the close to the desk. After the close, G83 removes the labels.
- When G105 allows the close, the line is `（supervisor：G105）`.
- A close as completed, except under G60 and G90.
- Each other line of the "Never in G54" list, and each write in another repository, except under G79, G108 and G109.

This rule adds no write, and the routine prompt needs no new sentence for it. The close of an issue that an earlier owner answer covers is the write of G105.

### Close as not planned an issue that an earlier owner answer covers (G105)

G103 left the close as not planned of such an issue to the desk, also when the owner had answered already (evidence, 2026-12-06: faberline/aw#851 for faberline/rsqlite#210, with the owner answer of faberline/aw#760 on record). The owner decided on 2026-12-06 that the supervisor may do this close itself, under the limits below (faberline/aw#855 records the answer).

Use this rule in each full run, and for a `中控可決定` line of G103 whose write is this close. It closes only an open issue of `<target>`.

All of these must be true. Read each of them in this pass (G14, G19, G24):

1. **A recorded answer.** The owner answer is on record, and you can link it: a `decision` issue of faberline/aw, or a desk comment that quotes the owner's words. You read the answer itself in this pass. No link, no close.
2. **The answer covers this issue.** The answer names the issue by repository and number, or states a class in words, and the issue is in that class by those words. Do not extend an answer to a new case, to a similar issue, or to a wider class. When you doubt it, the item is `類型：需要使用者`.
3. **The issue is not excluded.** The issue has none of these: the label `expedite`; a user report; an issue for a red `main`; an issue for a security advisory; an open pull request that has commits (a person can use them). For these, the item goes to the open `decision(<repo>)` issue as before.
4. **Nothing changed.** The issue is open. No newer comment, signal or `desk:` comment contradicts the answer, and no label changed since the answer.

Then do these writes, in this order, for each issue:

1. Post one comment: `supervisor <repo>, <date>: closed as not planned. The owner answer (<link>) says: "<quote>". It covers this issue because <name, number or class>. (G105)`. The quote is the owner's words, word for word.
2. Remove `blocked` and the `stage:*` label, as G83 does. Add no `stage:done`. Change no other label.
3. Close the issue: `state=closed`, `state_reason=not_planned`. Read it back (G26), also the labels (G19).
4. Write one board line under `這一輪做了什麼`, with the links of the issue and of the answer.

Limits:

- At most 3 issues in one run. Write the rest on the board for the next run.
- No payment, no tag, no workflow start, no change of product direction. An answer that needs one of these is not covered by this rule.
- Do not close an issue as completed. Do not close a pull request here (G83 does that after the close).
- Do not merge, approve or change a pull request.

The routine prompt must list the G105 writes, with the `G105` sentence of `ROUTINE-PROMPT.md`. Without that sentence, G105 does not run: the close stays a desk line (G103).

### The narrowing option of a G88 item is executed in the same pass (G106)

G88 gives the type `類型：中控可決定` to a conflict between acceptance criteria that a split wrote on a child issue, and it left the writes to the desk. The desk then did three writes that need no judgement beyond the four G88 checks (evidence, 2026-12-06: faberline/aw#852 for faberline/lumen#543. The supervisor proved the conflict with file and function names, recommended the option that only narrows the fixture text, and wrote the three lines of the `執行清單`. The desk executed them about one hour later with no new fact. A pull request waited for that time). faberline/aw#857 asks for this rule.

Use this rule each time G88 gives an item the type `類型：中控可決定`, before you post the item. Execute the narrowing option yourself, in the same pass, only when all of these are true. Read each one in this pass (G14, G19, G24):

1. **The G88 checks.** The four checks of G88 pass in this pass.
2. **Only a narrowing.** The option only narrows text that the split wrote. The parent issue has no such sentence, in words or in meaning (G88, check 2). The option adds no criterion and changes no other text of the body.
3. **The same narrowing.** A spec signal of the issue and its newest `blocked` signal name the same narrowing. When the issue has an open pull request, its head already has the narrowing: read the file at the head of the pull request. When the two signals do not agree, or the pull request does not have it, this rule does not apply.
4. **Nothing weaker.** No test is removed, skipped or made weaker. No threshold, coverage line or timeout changes (G45). The narrowing needs no change of production code, no payment, no tag and no change of product direction.

Do the checks of "Before you write" (G54) first. Then do these writes, in this order, and read the issue back (G26):

1. Edit the body of the issue. Change only the narrowed criterion: write the new text, and under it the line `Old criterion (kept as a record): "<old text>"`, word for word. Post the body from a file (G26).
2. Post one comment that starts with `desk:`. It has the link of the split signal, the two criteria as written, the new text and what does not change (`測試：不變`, `公開合約：不變`, `費用：0`, `方向：不變`), and ends with `(G106)`.
3. Remove the label `blocked`. Change no other label.

Open no `decision` issue for the item. When an open `decision(<repo>)` issue that this supervisor opened already has the item, close it with a one-line record, as G54 says ("Order, limits and record"): that close is a G54 write. Without the `G54` sentence, post one comment there with the link of your `desk:` comment. Write one board line under `這一輪做了什麼`, with the link of the issue. In a `執行清單` (G103) these lines are `（supervisor：G106）`.

Limits:

- At most 1 issue in one run. Write the rest on the board for the next run.
- Each other option of a G88 item stays with the desk or the owner: an option that widens a criterion, that removes one, or that changes the parent issue.
- Do not change the `Waits for:` line under this rule.
- Do not merge, approve or change a pull request.

The routine prompt must list the G106 writes, with the `G106` sentence of `ROUTINE-PROMPT.md`. Without that sentence, G106 does not run: the item goes to the desk as G88 says.

### A cause in another repository that a `blocked` signal proves with the code at a release tag (G108)

G79 opens an issue in another repository only when the evidence is a CI run. A tdd `blocked` signal with a local test result, and a cause that is read from the source, did not qualify. The supervisor sent a `中控可決定` item to the desk, and the desk opened the issue (evidence, 2026-12-06: faberline/aw#862. The tdd run of faberline/lumen#77 was blocked at 18:39 UTC by a defect of `openapi-codegen` in faberline/core. The supervisor read the code at the core tag `v0.6.4`, with file and lines, checked that no open core issue covered it, and wrote the whole `執行清單`. The desk checked the same facts and opened faberline/core#763 about four hours after the signal. The desk added no judgement). faberline/aw#864 asks for this rule.

You open the issue in the other repository yourself, and you open no `decision` item, when all of these are true. Read each fact in this pass (G14, G24):

1. **The signal.** The newest aw signal of an open issue of `<target>` is a spec or tdd signal with the outcome `blocked`. It names another repository as the place of the fix, and an aw routine serves that repository (the list of G79, step 1).
2. **The code at the newest release tag.** You read the named code yourself at the newest release tag of that repository: the highest `vX.Y.Z` tag, and a tag with `-rc` is not a release (G101, step 2). Read the file with `gh api "repos/<owner>/<repo>/contents/<path>?ref=<tag>"`. You can give the file path and the line numbers, and the code still has the defect. A defect that the signal only supposes does not count. When the code at that tag does not have the defect, this rule does not apply.
3. **No open issue covers it.** Search the open issues of that repository for the file, the function and the symptom (G43). Search the closed issues too, and name each closed issue that asked for the same thing.
4. **Nothing else changes.** The new issue changes no data, no acceptance criterion of an existing issue, no cost, no label of another issue and no product direction. It weakens no test and no threshold. It needs no payment, no paid run and no tag.

When one of them is false, do not use this rule: the item goes to the desk as before (G57, G54, and "An issue that a spec signal asks the desk to open in another repository" of G79). The one exception: when an open issue of step 3 covers the defect, open no new issue, and do steps 7 to 9 with its number. Before an item with CI log lines and no proved cause goes to the desk, test G109 (below).

Then:

5. Write the body to a file and post it from that file (G26). Open one issue in the other repository. The body has:
   - one first line `supervisor <repo>, <date>:` with the link of the waiting issue and of its signal comment;
   - the evidence: the tag, the file path, the line numbers, the lines in a code block, and the test result as the signal gives it;
   - each closed issue of step 3 that asked for the same thing, or `none`;
   - `Waits for: none`, alone on its line;
   - these acceptance criteria: the defect is fixed in the other repository; the test of `<target>` that the signal names passes with the fix; every test, threshold, coverage line and timeout stays as it is.
6. Add only the labels `stage:spec`, `agent:claude` and the priority label of the waiting issue (`p2` when it has none). Add `expedite` only when the waiting issue has `expedite`. Read the issue back (G26).
7. Edit the body of the waiting issue, as step 7 of G79 says: one line `Waits for: <owner>/<repo>#<number>`, alone on its line. Change no label of the waiting issue: it keeps `blocked` when it has it.
8. Post one comment on the waiting issue: `supervisor <repo>, <date>: <owner>/<repo>#<number> is for <the defect> (<tag>, <path>:<lines>). This issue now waits for it. (G108)`.
9. Write one line on the board under `這一輪做了什麼`, with the links of the waiting issue and of the other issue.

When the issue cannot be created (HTTP 403 or 404), open the `decision` item as before (G57), with the HTTP status. Do not edit the waiting issue in that case.

Limits:

- At most 1 new issue in one run. Write the rest on the board for the next run.
- Change no other issue, label, comment or file in the other repository. Post no comment there.
- Do not remove `blocked` and do not change a `stage:*` label of the waiting issue. When the other issue is closed as completed, G53 and G101 apply.
- Never start a paid run, dispatch a workflow, change a pin or push a tag under this rule.

The routine prompt must list the G108 writes, with the `G108` sentence of `ROUTINE-PROMPT.md`. Without that sentence, G108 does not run: send the item to the desk as a `中控可決定` item, with the exact title and body of the issue.

### A failure with logs from another repository and no proved cause (G109)

G79 needs a cause that the signal proves. G108 needs the defect read in the code of the other repository at its newest release tag. A spec run can prove with job logs that a failure comes from a dependency in another repository, and still not name the defect in that code. Then the supervisor sent a `中控可決定` item to the desk, and the desk opened the issue by hand (evidence, 2026-12-07: faberline/aw#874. `main` of faberline/tape was red and intermittent, faberline/tape#310. The spec signal gave the run, the jobs and the node log lines of `raft-runtime` of faberline/core, and it said that it read no code of faberline/core. The desk copied the evidence into faberline/core#771 and set the `Waits for:` line about 45 minutes later; the wait can be up to 3 hours. The desk added no judgement). faberline/aw#875 asks for this rule.

Test G79 and G108 first. When they do not open the issue, you open ONE investigation issue in the other repository yourself, and you open no `decision` item, when all of these are true. Read each fact in this pass (G14, G24):

1. **The signal.** The newest aw signal of an open issue of `<target>` is a spec signal with the outcome `blocked`. The issue has `expedite`, or it is the issue for a red `main` (G28). The signal names another repository as the place of the cause, and an aw routine serves that repository (the list of G79, step 1).
2. **The logs come from code of the other repository.** The signal gives a run id, a job id and log lines. Read the run and the job as step 2 of G79 says, and check that the log lines are in that job. The log lines come from code of the other repository: for example, they have a module path of a crate, and that crate is in the other repository. Name the crate and its path there. Log lines that come only from code of `<target>` do not count.
3. **The signal rules out a change in `<target>`.** The signal says so in words, and every change in `<target>` that it can name weakens a test, a threshold or a timeout. When the signal names a change in `<target>` that weakens nothing, this rule does not apply: that change is the work. A signal that says nothing about a change in `<target>` does not count.
4. **No open issue covers the symptom.** Search the open issues of the other repository for the test name, the run id and the error text (G43). Search the closed issues too, and name each closed issue that had the same symptom.
5. **Nothing else is necessary.** The issue needs no payment, no paid run, no tag and no change of product direction.

When one of them is false, do not use this rule: the item goes to the desk as before (G57, G54, and "An issue that a spec signal asks the desk to open in another repository" of G79). The one exception: when an open issue of step 4 covers the symptom, open no new issue, and do steps 8 to 10 with its number.

Then:

6. Write the body to a file and post it from that file (G26). Open one issue in the other repository. The title names the symptom, the waiting issue and the run id. It does not give a hypothesis as a fact. The body has:
   - one first line `supervisor <repo>, <date>:` with the link of the waiting issue and of its signal comment;
   - the evidence: the run id, the job id, the link of the job, the log lines in a code block, and the crate of step 2;
   - each closed issue of step 4 that had the same symptom, or `none`;
   - a part `## Not known` with the sentence `The cause is NOT proved. No one read the code of <owner>/<repo> for this.`, and each hypothesis of the signal as a list item that starts with `Hypothesis:`;
   - `Waits for: none`, alone on its line;
   - these acceptance criteria: the cause is named with evidence; when the cause is in the other repository, it is fixed there and the failed test of `<target>` passes with the fix; every test, threshold, coverage line and timeout stays as it is; `If the evidence shows that the cause is not in <owner>/<repo>, say so with the evidence and stop with blocked.`
7. Add only the labels `stage:spec`, `agent:claude` and the priority label of the waiting issue (`p2` when it has none). Add `expedite` only when the waiting issue has `expedite`. Read the issue back (G26).
8. Edit the body of the waiting issue, as step 7 of G79 says: one line `Waits for: <owner>/<repo>#<number>`, alone on its line. Change no label of the waiting issue: it keeps `blocked` when it has it.
9. Post one comment on the waiting issue: `supervisor <repo>, <date>: <owner>/<repo>#<number> investigates <the symptom> (run <run id>, job <job id>). The cause is not proved. This issue now waits for it. (G109)`.
10. Write one line on the board under `這一輪做了什麼`, with the links of the waiting issue and of the other issue.

When the issue cannot be created (HTTP 403 or 404), open the `decision` item as before (G57), with the HTTP status. Do not edit the waiting issue in that case.

Limits:

- At most 1 new issue in one run, counted together with G79 and G108: when this run opened an issue in another repository under G79 or G108, open none under this rule. Write the rest on the board for the next run.
- Do not write a hypothesis as a cause, in the title, in the body or in the comment.
- Change no other issue, label, comment or file in the other repository. Post no comment there.
- Do not remove `blocked` and do not change a `stage:*` label of the waiting issue. When the other issue is closed as completed, G53 and G101 apply.
- Do not change a test, a threshold or a timeout of `<target>` under this rule.
- Never start a paid run, dispatch a workflow, change a pin or push a tag under this rule.

The routine prompt must list the G109 writes, with the `G109` sentence of `ROUTINE-PROMPT.md`. Without that sentence, G109 does not run: keep the old path, and send the item to the desk as a `中控可決定` item, with the exact title and body of the issue.
