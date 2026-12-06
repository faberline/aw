# aw-supervisor: Release checks: G75 and G104

This file is part of the `aw-supervisor` skill. `SKILL.md` says when to read it.
The rules keep their numbers and their text. The Extra rules of `SKILL.md` apply to them.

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
