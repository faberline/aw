# Core reuse

`faberline/core` has a special role. It is the shared Rust library of the
organization. Every Rust repository uses a `core` crate when one does the job.
A repository does not write its own copy.

Status: **active standard S4, 2026-10-15**. The checker is
`aw standards check`. It is in the Rust `aw` since version 0.7.34. See the
[definition](README.md#what-a-standard-is).

## Rules

1. **Use core first.** Before you write shared-looking code, look in
   [`core/crates/`](https://github.com/faberline/core/tree/main/crates). If a
   crate does the job, depend on it.
2. **Do not copy core.** A local copy of what a `core` crate does is a defect.
   Fix it by moving to the crate.
3. **Pin by tag.** Depend on `core` by git tag:
   `{ git = "https://github.com/faberline/core", tag = "vX.Y.Z" }`. Never use a
   path, a branch, or a bare revision.
4. **One tag per repository, declared once.** A virtual workspace names each
   `core` crate once in `[workspace.dependencies]`. Members use
   `<crate>.workspace = true`. See [rust-layout.md](rust-layout.md).
5. **One tag across the organization.** Every repository pins the current
   `core` release. An older pin needs an exception with a reason.
6. **Grow core, not copies.** When two repositories need the same thing and
   `core` does not have it, add a crate to `core`. Do not copy it from one
   repository to the other.
7. **Core depends on no app.** `core` never depends on another faberline
   repository.

## Which crate does what

| Need | Crate |
|---|---|
| `llm`, `upgrade`, and `issue` commands for a CLI | `cli-std` |
| Git SHA, build time, and target stamped in `build.rs` | `build-stamp` (as a build dependency) |
| Bind, drain, readiness, shutdown | `server-lifecycle` |
| TCP accept loop and connection budget | `server-tcp` |
| HTTP/1.1 and h2c serving | `server-http` |
| Probe routes, `{error, message}` envelope, readiness wiring | `service-http` |
| Request authentication middleware | `service-auth` |
| Signed claim-check tokens | `claim-token` |
| Logs, OTLP traces, metrics, process sampling | `service-observability` |
| Prometheus counters, gauges, latency, text encoder | `metrics-prometheus` |
| Prometheus Remote Write | `metrics-remote-write` |
| OTLP HTTP and gRPC transport | `transport-otlp` |
| HTTP/2 cleartext client and pooling | `transport-h2c` |
| Peer mTLS material | `peer-tls` |
| Raft consensus | `raft-core`, driven by `raft-runtime` |
| Kubernetes operator, CRDs, leader election, resize | `service-k8s` |
| Backup schema, sinks, runner | `service-backup` |
| fsync, atomic replace, CRC logs, snapshots | `storage-durable` |
| Local and cloud object store | `storage-object` |
| Immutable segments and manifests | `storage-segment` |
| Text index base | `index-text` |
| Bounded async execution | `service-executor` |
| Checkpointed collectors | `service-collector` |
| Projections, catch-up, rebuild | `service-projection` |
| MCP stdio and streamable HTTP transport | `service-mcp` |
| Typed API clients from OpenAPI | `openapi-codegen` |
| Code navigation and analysis | `compass` |
| UI element model and component runtime | `surface`, `ui-runtime` |

A service that runs Raft gets its replica mode from
`raft_runtime::cluster::replica_mode()` and its peers from
`ClusterTopology::from_env`. An operator renders through
`service_k8s::ClusterSpec`, `ManagedService`, and the render helpers.

## Checker

Run it from any folder:

```bash
aw standards check --core ~/faberlines/core --repo ~/faberlines/keep
```

`--repo` repeats. `--core` defaults to a `core` folder next to the first
repository. `--format json` prints a `core-reuse-report/1` document. The exit
code is 0 for pass, 1 for a finding, and 2 for a usage error (a folder that
is not a git checkout, or a `core` checkout without a `vX.Y.Z` tag). CR1 to
CR8 all run; no rule is left unchecked. The default output is text, one line
per finding.

The checker reads only tracked `Cargo.toml` and `build.rs` files. It skips
`vendor/`, `fixtures/`, `testdata/`, and `target/`. The current release is the
highest `vX.Y.Z` tag in the `core` checkout.

| Check | Fails when |
|---|---|
| CR0 | an exception has no known check or no reason, or an `intentional_old_pins` entry has no name or no reason |
| CR1 | a `core` dependency uses `branch`, `rev`, no tag, or a path outside the repository |
| CR2 | a repository pins more than one `core` tag |
| CR3 | a repository pins a tag other than the current `core` release, except the release just before it for `GRACE_DAYS` (7) days |
| CR4 | a workspace member names the `core` git source instead of `<crate>.workspace = true` |
| CR5 | a repository builds a binary but does not depend on `cli-std` |
| CR6 | a `build.rs` prints `cargo:rustc-env=*GIT_SHA` but its package has no `build-stamp` build dependency |
| CR7 | a manifest names `prometheus`, `openraft`, or `raft` directly |
| CR8 | `core` itself depends on another faberline repository |

### CR3 grace

A new `core` release makes every consumer fail CR3 at once. So a repository may pin the release just before the current one for 7 days. The number is `GRACE_DAYS` in `src/domain/standards/core_reuse.rs`.

- The window starts at the commit date of the current release tag. A lightweight tag has no date of its own.
- In the window, CR3 prints `warn CR3 <path>: ...` with the date from which it fails. The run passes.
- A pin two or more releases back fails at once. Without a readable date there is no grace.
- A release candidate (`-rc.N`) is never the current release.

The check reads the crates of `core` from the git tree of the tag. A clone made with `--no-checkout` has no working tree (aw#590: `core v0.5.1 (0 crates)`).

### Exceptions

A repository opts out of one check in its own `aw.toml`. The reason is
required. `path` is optional and limits the exception to one file.

```toml
[[standards.core_reuse.exception]]
check = "CR3"
reason = "pinned until the index migration lands"
path = "Cargo.toml"
```

An excepted finding is still printed and counted. It does not fail the run.
`aw.toml` holds the exceptions because `aw` owns this standard. `ddd.toml`
stays owned by the S3 checker.

### An old pin on purpose

Some repositories keep one `core` dependency on an old release on purpose, for
example for an upgrade test. List each one in `aw.toml` with the dependency
name (the key in `Cargo.toml`) and a reason:

```toml
[standards.core_reuse]
intentional_old_pins = [
  { name = "raft-runtime-v0414", reason = "the upgrade test of defer#328" },
]
```

- A listed dependency that pins only a tag is not part of CR2 and CR3. The
  report prints it as an excepted CR3 line when its tag is not the current
  release.
- A listed dependency that uses `branch` or `rev` is not left out.
- An entry with no name or no reason fails CR0 and leaves nothing out.
- `aw supervise --check` leaves the listed pins out of `core_pin=` and counts
  them in `core_pin_ignored=` (since `aw` 0.7.91).

## Measured state, 2026-10-14

`aw standards check` on 25 local checkouts: 8 pass, 17 fail.

| Check | Repositories that fail |
|---|---|
| Pass | core, courier, defer, mesh, pgpool, relay, sift, tape |
| CR3 old tag | lumen (`v0.4.13`) |
| CR4 member names the git source | jet, mamba, meter, vat |
| CR5 binary without `cli-std` | arena, cgdb, guard, jev, model-router, preview, rig, som |
| CR6 hand-written build stamp | beam, cap, jet, keep, loom, mamba, vat |
| CR7 direct `prometheus` | mamba (`crates/queuekit`) |

The cheapest fixes are CR6 and CR4. Seven repositories carry the same
`build.rs` that `build-stamp` already ships. CR4 is a one-line change per
member.
