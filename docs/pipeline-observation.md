# Pipeline observation MVP (issue #89)

This tool observes boundaries. It does not schedule work, own a lease, qualify CI,
review code, merge a PR, or close an issue. It calls no model CLI. AW itself is
excluded from automated development targets. Codex/AGY external CLI execution is
disabled; there is no execution fallback.

## Current wiring

The initial MVP was local-only. A separately recorded Core-only deployment now
installs the matched observer/work.py and changes only Core dispatch arguments;
its saved readback is not evidence of natural runtime success. No MCP service or
access setting is changed. Existing scheduler events can be read now. Worker receipts require
an explicit correlation handoff; historical conversation creation is not evidence
of a worker start, claim, finish or successful test. An attached application sidecar
and a standalone model CLI are distinct. The Core pilot adapter below uses only the documented app-sidecar agentapi interface; it never calls a standalone model CLI.

The smallest future deployment is:

1. Install this observer and matched `work.py` from one reviewed version.
2. In the existing **native** dispatcher, allocate `run_id` once, then record
   `dispatch/started`, the actual returned conversation ID, and any fixed failure
   reason. Pass the same run identity to its existing worker. Never resend an
   uncertain dispatch automatically. `prepare` generates a contract, not a task.
3. Set the existing worker helper environment, without changing owner tokens:
   `ISSUE_OBSERVATION_DIR`, `ISSUE_OBSERVATION_RUN_ID`, `GH_REPO`, and optionally
   `ISSUE_OBSERVATION_CONVERSATION_ID`. Each is a correlation field, never authority.
4. Record application preflight holds/refusals with the same run ID. The helper
   cannot see preflight failures before it starts, model task completion, or crashes
   after it exits. Such missing boundaries remain unknown.
5. Collect receipts with the existing controller. No new cron is needed. Back up
   only the changed dispatcher/worker files and restore those exact files to roll
   back; never clear a guard or lease. Global dispatcher configuration changes are
   separate from code installation; the Core-only pilot is recorded below.

`work.py` does no observation import or I/O unless opted in. Observation errors are
suppressed without retries and do not change its existing 0/2/3 exit semantics.
`claim` means confirmed helper ownership; `finish/submitted` means normal PR
submission and lease release, not CI success. `held` is a command boundary, not
proof the whole model conversation terminated. Receipts state
`worker_scope=issue-work-helper`; native app-loop state is reported separately and never certifies helper execution.

## CLI (stdlib Python, no model invocation)

From the repository root, use:

```sh
python3 -B plugins/faberline/skills/issue-loop/scripts/pipeline_observer.py prepare --repo faberline/tape
python3 -B plugins/faberline/skills/issue-loop/scripts/pipeline_observer.py record --store /tmp/aw-observations --event-file event.json
python3 -B plugins/faberline/skills/issue-loop/scripts/pipeline_observer.py report --store /tmp/aw-observations --run-id RUN_UUID --write-receipt
```

`record` accepts only the closed JSON schema below. It derives a missing event
content digest; an existing digest must match. Events are immutable mode-0600
files, atomically linked without overwrite, under `runs/RUN_UUID/events/`.
`report --write-receipt` atomically replaces only that run's `receipt.json`.
Keep the store in a controller-owned directory. Symlink components are rejected
(except macOS's exact system `/tmp` and `/var` aliases). These checks are ordinary
local hygiene, not a sandbox against concurrent malicious directory replacement.
Digests prove content identity, **not authenticity or truthful claims**.

Read the documented application scheduler output, never chat/session state:

```sh
python3 -B plugins/faberline/skills/issue-loop/scripts/pipeline_observer.py snapshot-sidecars --config CONFIG_JSON --runtime SIDECAR_DATA --store /tmp/aw-observations --repo faberline/tape
```

Only `sidecars.issue-work-REPO.enabled` and the latest normal event's timestamp,
returned conversation ID and source-byte hash are retained. Raw prompts, errors,
account settings and other configuration are not emitted or copied. Snapshot run
IDs are deterministic from repo/conversation, so repeated reads deduplicate.
The adapter is read-only and does not call agentapi, modify manifests, or create a
conversation. Missing/malformed/denied sources return unknown, never no-work.

For an explicitly selected PR, ordinary authenticated `gh api --method GET` reads
PR metadata and paginated check runs (bounded at 50 pages):

```sh
python3 -B plugins/faberline/skills/issue-loop/scripts/pipeline_observer.py snapshot-pr --store /tmp/aw-observations --repo faberline/tape --pr 35 --run-id RUN_UUID
```

The adapter reads HEAD again to detect drift. It reports check presence/failure
signals and observed GitHub merged state; it cannot determine required branch
protection checks, legacy statuses, substantive review, issue acceptance or a
safe merge. Thus even all-success check runs leave `qualification=unknown` and
`required_checks_verified=false`. Review events can be ingested from an existing
controller receipt using `record`, bound to exact PR/HEAD. No review is invented.
Errors expose fixed classifications, never raw API responses or stderr.

## Event contract

Required: `schema=aw.pipeline.event/v1`, UUID `run_id`, allowlisted `repo`, UTC
`at`, `stage`, `outcome`, fixed `reason`, fixed `origin`, and `evidence` list.
Optional: content-derived `event_id`, UUID `conversation_id`, UUID or `task-N`
`task_id`, positive integer `issue` / `pr`, 40-hex `head`, numeric `exit_code`, and
SHA256 `receipt_sha256`. No arbitrary strings such as body, prompt, token,
exception, owner token, shell command, environment, private URL or API payload.
Evidence URLs accept only same-repository GitHub issue/PR/run/job/commit URLs,
without credentials or query parameters. The enum constants in the implementation
are the executable schema; unknown fields/enums are rejected rather than copied.

Stages cover `scheduler`, `dispatch`, `conversation`, `worker_start`, `claim`,
`finish`, `held`, `refused`, `idle`, `worker_exit`, `source_read`, `service`, `ci`,
`review`, `merge`. CI/review/merge require exact PR and HEAD. An external report
or fixture remains explicitly such an origin, not independently authenticated
scheduler/worker/GitHub proof. Never relabel a model's prose as a native receipt.

## Collector semantics

Deduplicate by validated content digest, then sort by event time. Ambiguous
same-time lifecycle boundaries are unknown rather than ordered by a hash.
Missing, malformed, partial/crashed writes, future timestamps, stale worker
records and conflicting repo/PR/HEAD bindings prevent terminal inference. Fresh
CI/service data cannot refresh old worker evidence. New worker starts without a
finish/held/refusal/idle boundary remain partial; an exit code alone is insufficient.
A finished helper followed by a failed exit is also partial. Original events are
retained even when a later observation contradicts them.

All receipts always say `qualification=unknown`, `gate_authority=false`.
`terminal_observed` refers only to the last observed helper boundary, not product
acceptance or whole-conversation termination. Absent product logs or assertions
never become pass. A service health failure does not establish a stopped service,
a quota signal does not establish the sole root cause, and a deadline does not
establish product failure. Use source receipts and their age to investigate.

## First real blockers and next action

The authorized read-only `aw mcp doctor --client all` observation reported three
configured clients and `service: unavailable` (exit 1). Current doctor collapses
several causes into that state: URL, credentials/auth, response and network.
Configured proxy syntax is not admission or delivery proof. No service start or
restart was attempted; it is not safe to infer which instance to start from this
result. The intended service owner must identify the intended existing endpoint
and normal service configuration, then use documented `aw mcp serve` / doctor
checks and native registration receipts. This observer does not repair it.

Relay's existing read-only GKE artifact triage records quota exceeded,
unschedulable pods and deadline, with source context explicitly
`caller-supplied-unverified`. Reuse its artifact digest and classifications as
external observations. Product-suite start and acceptance remain unknown. No new
Relay-specific observer, GKE run or model call is necessary.

## Isolated controls

```sh
python3 -B -m unittest discover -s plugins/faberline/skills/issue-loop/tests -p test_pipeline_observer.py -v
```

Controls use temp files and mocked readers/helpers only: deduplication, reordering,
ambiguous ties, missing/stale/partial/crash, source/head drift, fail-closed shapes,
redaction, symlink paths, no external model execution and original worker exits.
They are observer unit controls, not product or cloud integration evidence.

## Lane and verification provenance

Events additionally require `lane`, `evidence_source`, and boolean
`independently_verified`. Builders default these from their adapter, with
independent verification false. Lanes distinguish `agy_scheduler`,
`agy_worker_helper`, `native_codex_worker`, `github`, `external_observation`.
Sources distinguish normal scheduler/helper/native-task receipts, parent
attestations, GitHub API observations, artifact triage and fixtures.
`controls_count` and `target_repo` are optional bounded-type metadata.
`local_candidate` / `local_controls` are report-only stages, excluded from worker
completion and CI inference. These labels are attribution claims, not signatures.
Even an independently inspected local test receipt is not cloud CI qualification.

A parent's verified native Codex candidate can be recorded as
`lane=native_codex_worker`, `evidence_source=parent_attestation`,
`independently_verified=false` until this observer inspects that source receipt.
Do not invent missing start/claim events or attribute that work to AGY. A short
commit prefix is displayed only as reported context outside the event identity;
HEAD-bound events require the full hash.

## Concrete installation and natural-run handoff

Read-only inventory confirmed the six original manifests reference:

`/Users/chrischeng/.gemini/config/plugins/faberline/skills/issue-work/scripts/work.sh`

The installed `work.py` baseline SHA256 is
`6252864c3ca22f3cbc69d5fd82bd275bdf2c420c665fdf603e5110d2fc2642e7`, equal to
this branch's parent. `work.sh` and `milestone_queue.py` also match the parent.
Mamba/SOM have special guarded handoff prompts and do not reference that helper
path directly; **do not replace them with ordinary blind `next` invocation**.

The minimal code installation would replace only the matched installed
`issue-work/scripts/work.py` and add `issue-loop/scripts/pipeline_observer.py`.
Back up the existing file bytes/mode/hash; verify unchanged baseline immediately
before replacing. Leave work.sh, selector, reviewer, all guards and leases alone.
By itself this install remains inert: absent opt-in environment means no writes.

For native Codex tasks, the existing dispatch owner can call
`begin_native_dispatch(store, repo)` before its already-authorized dispatch, then
`end_native_dispatch(store, contract, actual_conversation_id, original_exit)`
after inspecting the normal result. These hooks only record and never execute,
retry or replace the caller's original exit. Pass the contract's UUID and actual
returned conversation/task identity to the existing child explicitly; write
start/finish only at boundaries truly observed. This needs no model CLI or new
scheduler. A worker hook writes to the same run only when those correlation
values are explicitly supplied.

For the **AGY application's** existing eight builtin schedules, the managed
native dispatch adapter must supply that same before/after callback and worker
environment contract. Current manifests directly call the documented application
`agentapi new-conversation`; it is an app-sidecar interface, not the removed
standalone AGY CLI. This observer does not invoke it. Simply putting a run ID in a
prompt is not validated runtime handoff. The app-returned ID must be recorded and
matched; absent a supported injection point, retain scheduler-only snapshots and
unknown worker state. Do not guess an application API or response shape.

Any future managed-wrapper deployment must be a separately reviewed exact delta
to the eight `~/.gemini/config/sidecars/issue-work-REPO/sidecar.json` argument
arrays plus the worker handoff contract; preserve the existing `*/10` schedule,
projectId, model, enabled state and all special scope/owner holds. It must use the
existing normal app-sidecar executor only, not add a standalone CLI fallback.
Global `config.json` is needed only if the official entry's manifest pointer
changes; it is not necessary for the inert two-file code install. The initial MVP made no global configuration changes. The authorized Core-only
pilot changes its one manifest argument array; seven other manifests remain unchanged.

Before activation: save selected manifest bytes/hashes and worker baseline;
review the exact callback/return shape with the documented app interface; prove
single dispatch and no retry with a fake native callback; verify redacted event
and environment output using fixtures. Rollback restores just those exact files
and arguments, leaving already-written receipts and all worktrees intact.

After activation: wait for the next natural scheduled trigger, verify its actual
conversation ID and run UUID, then inspect a real helper start/held/claim/finish
receipt. Do not Run now, send an extra model request, claim a test issue, rerun
GKE, or clear a guard as a deployment test. Failure to obtain a supported runtime
handoff is a wiring blocker, not evidence of a failed product or stopped worker.


## Core-only native application pilot

The follow-up adapter `dispatch-core-sidecar` is restricted to Core and defaults
to a no-model dry run. Managed execution requires the documented application
`ANTIGRAVITY_EXECUTABLE_DATA_DIR` to identify Core's existing data directory.
The existing app-created launcher at `~/.gemini/antigravity/bin/agentapi` invokes
`/Applications/Antigravity.app/Contents/Resources/bin/language_server agentapi`;
it is not the removed standalone AGY binary. There is no fallback or credential
lookup. The adapter calls exactly the original scheduled `new-conversation`,
once; it does not add another dispatch, send-message, model change or immediate
run. Standard output/error are discarded rather than copied into receipts.

The Core manifest keeps `builtin=schedule`, its exact cron, project binding and
restart policy. Its original prompt moves byte-for-byte into a mode-0600 helper
file alongside the manifest. Only command arguments change to the installed
observer's Core adapter, pointing to that prompt and the documented Core events
directory. The adapter appends a non-authorizing correlation block with a UUID
and environment values for existing helper commands. This is not itself proof
that the worker used them.

After the native call returns, the adapter checks normal scheduler events for
that unique correlation marker and records the one actual returned conversation
ID and source hash. Missing or multiple IDs remain unknown, with no resend.
The original app command exit is preserved even if recording or mapping fails.
Only a subsequent real helper event with that same run ID establishes worker
hook coverage. A Core preflight that exits before the helper remains uncovered.
Nothing enables the seven other repositories' worker correlation automatically.


## Core native lifecycle receipt (no inherited environment required)

The official App hook contract supplies `conversationId` and `workspacePaths` on
stdin: https://antigravity.google/docs/hooks/ . The Core-only workspace
`.agents/hooks.json` registers `SessionStart` and `Stop`. These callbacks return
neutral JSON, never tool permission decisions, injected steps, or continuation.
They ignore transcript/artifact paths, prompts and raw errors. Core checkout and
registered worktree identity are checked from ordinary Git metadata before writing.

Hook records use UUID5(repo/conversation), independent of dispatcher timing.
Collection joins them only through the verified normal scheduler-event CID and
source hash, not the latest conversation or an external attestation. Invalid,
conflicting, missing or stale mappings stay unknown. This handles SessionStart
occurring before the dispatch call returns without inventing a start event.
`fullyIdle=false` stays background-pending; an observed fully-idle Stop is not test
success or issue completion. Missing helper invocation remains unknown even when
a native session start/stop is observed. This is native App callback evidence,
not OS process inspection or a guarantee the model implemented anything.

No environment inheritance across new-conversation is assumed. Existing helper
environment correlation remains opt-in; native lifecycle receipts do not need it.
Installation backs up the prior observer and exact local exclude bytes. Only
`/.agents/hooks.json` is locally excluded to keep this machine setting out of
product commits. Existing global hooks and other projects are unchanged. Rollback
removes only the hash-matched Core hook and restores the backed-up exclude and
observer; receipts remain. The staged native-hook rollback precedes the earlier
Core dispatcher rollback if the entire pilot is reverted.


## Unapproved offline PostToolUse candidate

This section describes prepared code, **not an installed hook**. The running Core
pilot remains the SessionStart/Stop version; do not add a PostToolUse entry until
explicit pilot authorization and normal review of the candidate.

Official PostToolUse stdin includes full tool arguments and optional raw error
text. The API documents no source-field projection. This candidate's bounded
JSON parser therefore receives and materializes that payload in memory. Business
logic never looks up `toolCall.args`, command contents, transcript/artifact paths,
or unknown nested fields. It extracts a fixed tool-name class, CID, nonnegative
step index, one-callback count and a boolean indicating nonempty tool error.
It retains none of the raw strings. **Output minimization is not zero reception
or zero memory contact.** If even transient receipt of raw args is disallowed,
this hook cannot satisfy that policy and must remain uninstalled.

Fixed classes are read, file_write, command, task_control, scheduling,
coordination, permission, interaction and other. Unknown names become other,
not arbitrary persisted text. Every callback count is exactly one; aggregate
counts deduplicate CID/step pairs. Conflicting metadata, partial/stale/unverified
sources and missing records stay unknown. Counts describe observed callbacks,
not complete tool coverage. They never establish helper invocation, command
process completion, tests passing or product acceptance. Async tasks and absent
correlation remain separate uncertainties.

The handler returns `{}`/exit 0 for malformed input, observation write failures
and oversized stdin. It emits no permission decision, overwrite, injected step,
continuation or retry. Synthetic tests use harmless sentinel contents only and
exercise no real tool payload, transcript, model or cloud test.

Pending deployment would upgrade only the observer to the approved candidate,
then add one PostToolUse matcher under the existing Core-local observation hook.
Keep current SessionStart/Stop, dispatcher, cron/project/model, global hooks and
all seven other repositories unchanged. Before any write, back up and compare
fresh exact observer and Core hook bytes; stop on drift. Roll back just the
hash-matched candidate observer and added PostToolUse entry to their saved base;
retain Start/Stop, all receipts, worktrees, guards and leases. No deployment,
configuration write or real input capture was performed for this preparation.

A strict no-raw-input alternative is invocation-number metadata from
PreInvocation/PostInvocation. That measures model activity, not tool activity or
which helper was executed. Neither option closes the helper-call uncertainty by
itself. A separately authorized explicit helper-entry wrapper could report its
own execution; absence of that wrapper receipt would still not prove no helper
ran by another path.

## Offline Core helper-entry candidate (not deployed)

`issue-work/scripts/observed_work.py` is a prepared, invocation-scoped launcher.
It does not call `next` itself, change eligibility or bypass the existing
preflight. Only when the existing worker would call `work.sh`, the proposed
replacement is:

```text
GH_REPO=faberline/core ISSUE_WORK_OWNER=<same-existing-owner> python3 -B <skill>/scripts/observed_work.py --store <exact-Core-observation-store> --run-id <this-dispatch-UUID> -- <unchanged-helper-arguments>
```

The CLI always execs its fixed sibling `work.sh`; there is no shell evaluation
or configurable executable. Its argument vector, working directory, business
environment and signals are inherited unchanged. `execve` preserves the helper's
actual exit, including success, refusal and busy/idle. It captures no arguments,
commands, child output or private payload. Only observation variables are scoped
to this invocation. Missing/invalid context disables diagnostics and clears stale
inherited observation IDs; it never suppresses the original helper call. The
repository environment must already be Core and the store must exactly match
the Core pilot path. An old CID is discarded, rather than attributed to this
run; the actual dispatch run-to-CID mapping provides the join.
The launcher validates context shape, not the caller's identity or run freshness.
A syntactically valid but explicitly stale UUID remains unverified caller
metadata; a missing/ambiguous/stale scheduler mapping cannot establish the
current conversation. No context value grants work or lease authority.

Before exec and before `work.py` imports its modules, the launcher attempts one
`helper_entry` receipt. This proves launcher entry only, never helper startup,
claim, tests or success. Collector worker state remains unknown until actual
helper lifecycle receipts exist. A known OS launch error emits fixed
`helper_launch_error`/fail metadata if possible and returns shell-convention
126 (cannot launch) or 127 (not found), with no raw exception. If helper module
loading then fails, entry can exist with no worker-start/exit, leaving the
worker outcome unknown. Observation import/write failure cannot block exec;
if observation itself cannot load or persist, missing entry remains unknown.

Deployment would require only the new launcher, the observer's two additional
stage enums/report field, and a Core-only change to the existing helper-call
instruction template. No hooks, cron, model, permission, owner, lease or work
selection changes are proposed. Preserve and hash-check the current observer
and Core prompt bytes first; restore those exact matching backups and remove
only the newly installed launcher to roll back. This preparation performs no
deployment or natural dispatch. Synthetic fixtures cover lost exports, absent
context, incorrect run/store/repo, pre-import failure, write denial, raw-value
exclusion, observed launch errors, exact run linkage and unchanged helper exits.
The model may still omit or bypass the launcher; absence alone remains unknown.
