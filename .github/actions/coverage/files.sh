#!/usr/bin/env bash
# The per-file coverage of a run, and its change against the base commit of a
# pull request (standard S8, docs/standards/coverage.md in aw).
#
#   files.sh <files> [<base files>]
#
# <files> is the COVERAGE_FILES_OUT file of check.sh. <base files> is the same
# data of the base commit (base-measured.sh); leave it out when unknown. A
# path that does not exist counts as unknown.
#
# A cloud run cannot download an artifact, so the data goes into check run
# annotations, which the job token can read:
#
# - `aw-coverage-files`: this run, in parts "part <i>/<n>", for later pull
#   requests;
# - `aw-coverage-change`: the files whose uncovered lines differ from the base.
#
# The full change table goes to the job log and to GITHUB_STEP_SUMMARY.
# Needs bash and awk.
set -euo pipefail

if [ $# -lt 1 ] || [ $# -gt 2 ]; then
  echo "usage: files.sh <files> [<base files>]" >&2
  exit 2
fi
files=$1
base=${2:-}

# One annotation holds at most this many characters of data, and a step at
# most 10 notices.
part_size=3500
max_parts=8
# Rows of the change in the log and the summary, and in the annotation.
log_rows=50
note_rows=20

if [ ! -f "$files" ]; then
  echo "No per-file coverage data of this run."
  exit 0
fi

awk -v size="$part_size" -v max="$max_parts" '
  { gsub(/%/, "%25"); gsub(/\r/, "%0D")
    if (n == 0 || (len > 0 && len + length($0) + 1 > size)) { n++; len = 0 }
    data[n] = data[n] "%0A" $0; len += length($0) + 1 }
  END {
    if (n == 0) n = 1
    if (n > max) {
      print "::notice title=aw-coverage-files::not recorded: " NR " files need " n " parts"
      exit
    }
    for (i = 1; i <= n; i++)
      print "::notice title=aw-coverage-files::part " i "/" n data[i]
  }' "$files"

if [ -z "$base" ] || [ ! -f "$base" ]; then
  echo "No per-file coverage data of the base commit; no change is printed."
  exit 0
fi

# "<change> <base uncovered> <uncovered> <file>", the largest rise first. A
# file that is not in a list has no uncovered line there.
change=$(awk '
  function name() { s = $0; sub(/^[0-9]+ [0-9]+ /, "", s); return s }
  side == "base" { was[name()] = $1; next }
  { now[name()] = $1 }
  END {
    for (f in now) if (now[f] != was[f] + 0)
      printf "%+d %d %d %s\n", now[f] - was[f], was[f], now[f], f
    for (f in was) if (!(f in now))
      printf "%+d %d 0 %s\n", -was[f], was[f], f
  }' side=base "$base" side=now "$files" | LC_ALL=C sort -k1,1gr -k4)

if [ -z "$change" ]; then
  count=0
else
  count=$(wc -l <<<"$change" | tr -d ' ')
fi

table() {
  echo "## Coverage change per file against the base"
  echo
  echo "$count files differ in uncovered lines."
  if [ "$count" -gt 0 ]; then
    echo
    echo "| File | Uncovered at base | Uncovered now | Change |"
    echo "|---|---|---|---|"
    awk -v rows="$log_rows" 'NR <= rows {
      s = $0; sub(/^[^ ]+ [0-9]+ [0-9]+ /, "", s)
      printf "| `%s` | %s | %s | %s |\n", s, $2, $3, $1 }' <<<"$change"
  fi
}

table
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  table >>"$GITHUB_STEP_SUMMARY"
fi

note="$count files differ in uncovered lines (change, base, now, file)"
if [ "$count" -gt 0 ]; then
  note+=$(awk -v rows="$note_rows" 'NR <= rows {
    gsub(/%/, "%25"); printf "%%0A%s", $0 }' <<<"$change")
fi
echo "::notice title=aw-coverage-change::$note"
