#!/usr/bin/env bash
set -euo pipefail

# Wake the shared cluster: give system-pool one Ready node and wait for
# kube-dns. Repository pools need no wake; the autoscaler adds their nodes
# when their pods are Pending.
#
# Call it AFTER the test namespace exists with its faberline.dev/test-run
# label. park.sh refuses to park while such a namespace exists, so this order
# keeps the parker and the reaper from parking a run that just woke the
# cluster.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=common.sh
source "$SCRIPT_DIR/common.sh"
: "${KUBECONFIG:?KUBECONFIG must point at a task-local file}"

# Resize even when a Ready node is there. A park that started before this
# run labeled its namespace still shows the node as Ready while GKE drains and
# deletes it (seen 2026-10-19: tape run 39214223760 lost kube-dns that way).
# While the park operation runs, GKE refuses the resize and resize_pool
# retries; when the park ends, the resize brings the node back. A resize to 1
# when the pool has 1 node changes nothing.
log "waking $GKE_SYSTEM_POOL (resize to 1)"
resize_pool "$GKE_SYSTEM_POOL" 1

deadline=$((SECONDS + 600))
until (( "$(ready_nodes "$GKE_SYSTEM_POOL")" >= 1 )); do
  if (( SECONDS >= deadline )); then
    log "timed out waiting for a Ready node in $GKE_SYSTEM_POOL"
    kubectl get nodes -o wide >&2 || true
    exit 1
  fi
  sleep 10
done

# Not `rollout status`: kube-dns sat Pending while the pool had 0 nodes, so
# its progress deadline has often passed already and `rollout status` fails at
# once. The Available condition only asks for a ready replica.
#
# 600 s, not 300 s: on a cold start the 300 s wait timed out two times before
# any test started (som run 45141712461 on 2026-11-23, defer run 46509805992
# on 2026-11-30), and the rerun passed each time (aw#724). A longer wait keeps
# no node: every pool still has minimum 0.
KUBE_DNS_WAIT_SECONDS=600
if ! kubectl -n kube-system wait --for=condition=Available deployment/kube-dns \
  --timeout="${KUBE_DNS_WAIT_SECONDS}s" >&2; then
  # Help for the next reader. None of these commands changes the exit code,
  # and none prints a Secret: pod rows, node rows and event messages only.
  log "kube-dns was not available after ${KUBE_DNS_WAIT_SECONDS} s; its pods, the nodes and the last events of kube-system follow"
  kubectl -n kube-system get pods -l k8s-app=kube-dns -o wide >&2 || true
  kubectl get nodes -o wide >&2 || true
  { kubectl -n kube-system get events --sort-by=.lastTimestamp | tail -n 20; } >&2 || true
  exit 1
fi
log "awake: $GKE_SYSTEM_POOL has a Ready node and kube-dns is available"
