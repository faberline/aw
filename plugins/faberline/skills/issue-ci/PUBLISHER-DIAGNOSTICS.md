# Publisher stage diagnostics — AW #88

This is an unpublished, manual issue-88 candidate based on AW
`c9ec41e3e01c2a0c9462e3de5c64ed0a5ea320d5`. It is not evidence that the
production publisher is repaired. AW remains excluded from routine automatic
development; this task does not add routing labels, schedules or a worker claim.

## Frozen evidence and uncertainty

Tape PR45 head `492ced50b2ee655db14b77c1032839b570ecec32`, base
`caf41306974493c35d95b56e21fd73ded9f8dc0b`, produced a strict pass/exact
receipt in review run `40428778089`, job `121941242811`. The receipt SHA256 is
`ab7e616d7c54cb40371bd129534417eafe210338ab6bd507f0b807fec06b908b`.
The receipt passed a subsequent read-only exact-context verifier.

Publisher run `40428933443`, job `121941589663`, failed with the old outer
`findings_operation_unknown_no_retry` catch. The actual exception and original
event were not retained. Zero observed issue44 comments does not prove that
no POST was attempted or accepted. In offline controls, both pre-POST failures
and post-POST reconciliation failures reproduce that old generic code.
Null fields and transport failures are examples, not an asserted live cause.

## Diagnostic contract

The CLI emits one `AW_FINDINGS_DIAGNOSTIC_V1` JSON record on stderr on ordinary
success or caught failure. Existing confirmation stdout remains unchanged.
Fields are fixed version, controller-owned stage, finite reason/refusal enums,
boolean `post_attempted`, and finite `write_outcome`.

Stages cover entry/event read/validation, policy/source/log/receipt/target
validation, publisher identity, render, reconciliation before writing,
receipt/publisher revalidation, POST, reconciliation after writing, and complete.
They identify the last entered boundary, not an inferred root cause. Reason is
one of `none`, `refused`, `transport`, `data`, `filesystem`, or `unexpected`.
Known publisher refusal codes retain their safe spelling; other shared or
injected refusal text maps to `findings_operation_refused`. No exception string
method is called to produce a diagnostic. Malformed events/API shapes refuse.

The publisher's privately loaded GH JSON/log clients suppress subprocess stderr;
provider responses, headers and error prose cannot bypass the fixed outer
diagnostic through inherited stderr. Shared source files and process-global
subprocess behavior are unchanged. GH stdout remains privately parsed under the
existing receipt/metadata contracts, and is never dumped for diagnosis.

`post_attempted` becomes true immediately before entering the one existing API
POST call. Any exception or malformed POST response still leads only to the
existing bounded reconciliation reads, never another POST. A failure after
that boundary reports `write_outcome=unknown` unless the exact bot-owned comment
has been reconciled. `confirmed` can also describe a historical comment found
before this invocation attempted any POST; it does not claim a new write.

This state is in memory, not a persistent intent journal or exactly-once
guarantee. A killed process may emit no record. `post_attempted=false` concerns
only the reported invocation, never a prior failed run. Diagnostics confer no
retry, merge, issue-close, receipt, scope or permission authority.

## Offline acceptance and recovery boundary

Permanent controls block real subprocess/network transport and cover success,
historical confirmation, malformed/null event and metadata, API/log errors,
injected secret/exception sentinels, duplicated JSON records, read failure before
POST, POST timeout, malformed response, delayed/absent visibility, read failure
after both written and unwritten POST, duplicate/rerun refusal, and the unchanged
GH JSON adapter argument contract. Original skill/receipt/identity tests remain.
These fixtures prove diagnostic and no-retry behavior, not the actual old cause
or successful live writeback.

Before any later live action: independently review the exact patch; preserve
issue44's hash-bound body and PR45's no-merge restriction; explicitly reconcile
any unknown old write outcome. Changes to deployment main/base/policy can stale
the existing receipt. A fresh bounded deployment/recovery plan must account for
that contract rather than rerunning the old publisher or pretending fixtures
prove freshness. This candidate does not authorize publication, POST, GKE/Claude
calls, CI dispatch, credentials/permissions or cron changes. Automatic merge
remains disabled.
