#!/usr/bin/env python3
"""Line coverage that does not depend on the order of the test binaries
(standard S8, docs/standards/coverage.md in aw).

  stable.py <summary> <llvm-cov-target> <out>

<summary> is the output file of `cargo llvm-cov --json --summary-only`.
<llvm-cov-target> is the directory in which cargo-llvm-cov keeps the profile
data (`*.profdata`) and the instrumented binaries: `target/llvm-cov-target`.
<out> gets the same summary with the stable line numbers.

Why: `cargo llvm-cov` gives all the binaries to one `llvm-cov` call, sorted by
path. A function that is in more than one binary has one record in each of
them. `llvm-cov` keeps only the record of the first binary. A binary that
links a function and does not call it has a record with no executed line. So
the result depends on which binary is first, and the path of a binary
contains a hash that changes with each change of `Cargo.lock`, of a
dependency or of the toolchain (faberline/aw#826).

How: this script reads each binary alone and merges the records itself. The
records of one function, and of all the instances of one generic function,
are one group: the records that start at the same place in the same file.
The covered lines of a group are the largest value in the group. This is the
rule of `llvm-cov` for the instances of a generic function, applied to all
the records. A file is the sum of its groups.

The result is never below the value of `cargo llvm-cov`: a file keeps the
larger of the two values. The files and their line counts stay as
`cargo llvm-cov` wrote them, so its filters stay in effect.

`LLVM_COV` names the `llvm-cov` to use. The default is the one of the active
Rust toolchain (the `llvm-tools` component). Needs python3 3.8 or later.
"""
import json
import os
import subprocess
import sys

SKIP_DIRS = {"incremental", ".fingerprint", "fingerprint", "build"}
OBJECT_SUFFIXES = {"", ".so", ".dylib"}


def fail(message):
    print(f"stable.py: {message}", file=sys.stderr)
    sys.exit(1)


def llvm_cov():
    tool = os.environ.get("LLVM_COV")
    if tool:
        return tool
    try:
        sysroot = subprocess.check_output(["rustc", "--print", "sysroot"], text=True).strip()
        verbose = subprocess.check_output(["rustc", "-vV"], text=True)
    except (OSError, subprocess.CalledProcessError) as error:
        fail(f"cannot ask rustc for the toolchain: {error}")
        raise
    host = next(line[6:] for line in verbose.splitlines() if line.startswith("host: "))
    tool = os.path.join(sysroot, "lib", "rustlib", host, "bin", "llvm-cov")
    if not os.path.isfile(tool):
        fail(f"{tool} does not exist; install the llvm-tools component")
    return tool


def profile_data(target):
    found = sorted(name for name in os.listdir(target) if name.endswith(".profdata"))
    if len(found) != 1:
        fail(f"{target} has {len(found)} .profdata files; 1 is necessary")
    return os.path.join(target, found[0])


def object_files(target):
    """The executables and shared libraries below <target>, sorted."""
    found = []
    for directory, subdirs, names in os.walk(target):
        subdirs[:] = sorted(d for d in subdirs if d not in SKIP_DIRS)
        for name in names:
            path = os.path.join(directory, name)
            if os.path.splitext(name)[1] not in OBJECT_SUFFIXES:
                continue
            if os.path.islink(path) or not os.access(path, os.X_OK):
                continue
            found.append(path)
    return sorted(found)


def function_starts(tool, profdata, obj, wanted):
    """(file, function name) -> the start of the function, from one binary."""
    out = subprocess.run(
        [tool, "export", f"-instr-profile={profdata}", obj],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
    )
    if out.returncode != 0 or not out.stdout:
        return None
    starts = {}
    for export in json.loads(out.stdout)["data"]:
        for function in export.get("functions", []):
            filenames = function.get("filenames") or []
            if not filenames or filenames[0] not in wanted:
                continue
            # A region is [line, column, end line, end column, count,
            # file id, expanded file id, kind]. File id 0 is filenames[0].
            first = next((r for r in function["regions"] if r[5] == 0), None)
            if first is not None:
                starts[(filenames[0], function["name"])] = (first[0], first[1])
    return starts


def function_lines(tool, profdata, obj, files):
    """(file, function name) -> (lines, covered lines), from one binary."""
    out = subprocess.run(
        [tool, "report", "-show-functions", f"-instr-profile={profdata}", obj, *files],
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
    )
    if out.returncode != 0:
        fail(f"llvm-cov report failed for {obj}")
    lines = {}
    current = None
    from_end = None
    for row in out.stdout.splitlines():
        if row.startswith("File '") and row.endswith("':"):
            current = row[6:-2]
            from_end = None
            continue
        cells = row.split()
        if current is None or len(cells) < 2:
            continue
        if cells[0] == "Name" and "Lines" in cells:
            from_end = len(cells) - cells.index("Lines")
            continue
        if from_end is None or cells[0] == "TOTAL" or len(cells) <= from_end:
            continue
        try:
            count = int(cells[-from_end])
            missed = int(cells[-from_end + 1])
        except ValueError:
            continue
        name = " ".join(cells[: len(cells) - from_end - 3])
        key = (current, name)
        old = lines.get(key, (0, 0))
        lines[key] = (max(old[0], count), max(old[1], count - missed))
    return lines


def main():
    if len(sys.argv) != 4:
        fail("usage: stable.py <summary> <llvm-cov-target> <out>")
    summary_path, target, out_path = sys.argv[1:]
    if not os.path.isdir(target):
        fail(f"{target} is not a directory")
    with open(summary_path) as handle:
        summary = json.load(handle)
    data = summary["data"][0]
    wanted = {entry["filename"] for entry in data["files"]}

    tool = llvm_cov()
    profdata = profile_data(target)
    objects = object_files(target)

    # (file, start) -> [lines, covered lines]
    groups = {}
    used = 0
    for obj in objects:
        starts = function_starts(tool, profdata, obj, wanted)
        if not starts:
            continue
        used += 1
        files = sorted({file for file, _ in starts})
        for key, (count, covered) in function_lines(tool, profdata, obj, files).items():
            start = starts.get(key)
            if start is None:
                continue
            group = groups.setdefault((key[0], start), [0, 0])
            group[0] = max(group[0], count)
            group[1] = max(group[1], covered)
    if used == 0:
        fail(f"no binary below {target} has coverage data of the files of {summary_path}")

    merged = {}
    for (file, _), (count, covered) in groups.items():
        entry = merged.setdefault(file, [0, 0])
        entry[0] += count
        entry[1] += covered

    raised_files = 0
    raised_lines = 0
    other_count = 0
    below = 0
    total = 0
    total_covered = 0
    for entry in data["files"]:
        lines = entry["summary"]["lines"]
        count, covered = lines["count"], lines["covered"]
        merged_count, merged_covered = merged.get(entry["filename"], [0, 0])
        other_count += merged_count != count
        below += merged_covered < covered
        stable = min(merged_covered, count)
        if stable > covered:
            raised_files += 1
            raised_lines += stable - covered
            lines["covered"] = stable
            lines["percent"] = stable * 100 / count
        total += count
        total_covered += lines["covered"]
    totals = data.setdefault("totals", {}).setdefault("lines", {})
    totals["count"] = total
    totals["covered"] = total_covered
    totals["percent"] = total_covered * 100 / total if total else 0
    data["aw_stable_lines"] = {
        "binaries": used,
        "raised_files": raised_files,
        "raised_lines": raised_lines,
        # Files for which the binaries that this script found do not give
        # the line count, or give fewer covered lines, than cargo llvm-cov.
        "other_count_files": other_count,
        "below_files": below,
    }
    with open(out_path, "w") as handle:
        json.dump(summary, handle)
    print(
        f"stable line coverage: {used} binaries, {total_covered} of {total} lines; "
        f"{raised_lines} lines in {raised_files} files were covered only in a binary "
        "that llvm-cov did not use for them"
    )


if __name__ == "__main__":
    main()
