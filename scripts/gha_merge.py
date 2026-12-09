#!/usr/bin/env python3
"""
Merge repeated GitHub Actions benchmark runs into benchmark result directories.

Usage: python scripts/gha_merge.py <artifacts-dir> <benchmarks-dir>

Each artifact is named `bench-<night>_<short-commit>-<rep>` and holds the results
of one run: test JSON/PNG files at the root, logos-delivery results under
`logos-delivery/`. Repetitions of the same night and commit are merged into
`<benchmarks-dir>/<night>_<short-commit>/`: every numeric field of a test JSON
is the median over the repetitions, other fields and the PNG chart come from
the first repetition. A `runner.txt` records the runner and repetition count.
A night holds one GitHub Actions run: a new run replaces an earlier one of the
same night.
"""

import json
import os
import re
import shutil
import statistics
import sys
from collections import defaultdict

ARTIFACT_RE = re.compile(r"^bench-(?P<run>\d{8}T\d{6}_[0-9a-f]+)-(?P<rep>\d+)$")
SUBDIRS = ["", "logos-delivery"]


def test_key(filename):
    """Test id without the timestamp suffix, e.g. `test_idle[wakuV2LightClient_True]`."""
    return filename.rsplit("-", 2)[0]


def median_merge(docs):
    first = docs[0]
    if isinstance(first, bool) or not isinstance(first, (int, float, dict)):
        return first
    if isinstance(first, dict):
        return {k: median_merge([d[k] for d in docs if isinstance(d, dict) and k in d]) for k in first}
    values = [d for d in docs if isinstance(d, (int, float)) and not isinstance(d, bool)]
    median = statistics.median(values)
    return int(round(median)) if all(isinstance(v, int) for v in values) else median


def merge_dir(rep_dirs, target):
    json_files = defaultdict(list)
    png_files = {}
    for rep_dir in rep_dirs:
        if not os.path.isdir(rep_dir):
            continue
        for name in sorted(os.listdir(rep_dir)):
            path = os.path.join(rep_dir, name)
            if name.endswith(".json"):
                json_files[test_key(name)].append(path)
            elif name.endswith(".png"):
                png_files.setdefault(test_key(name), path)

    if not json_files:
        return 0

    os.makedirs(target, exist_ok=True)
    for key, paths in json_files.items():
        docs = []
        for path in paths:
            with open(path) as f:
                docs.append(json.load(f))
        with open(os.path.join(target, os.path.basename(paths[0])), "w") as f:
            json.dump(median_merge(docs), f, indent=2)
        if key in png_files:
            shutil.copy(png_files[key], target)
    return max(len(p) for p in json_files.values())


def remove_same_night(benchmarks_dir, run):
    """Remove other GitHub Actions runs of the night of `run`; Jenkins runs are kept."""
    night = run[:8]
    for name in os.listdir(benchmarks_dir):
        path = os.path.join(benchmarks_dir, name)
        if name != run and name.startswith(night) and os.path.exists(os.path.join(path, "runner.txt")):
            print(f"{run}: replaces {name}")
            shutil.rmtree(path)


def main():
    artifacts_dir, benchmarks_dir = sys.argv[1], sys.argv[2]

    runs = defaultdict(list)
    for name in sorted(os.listdir(artifacts_dir)):
        match = ARTIFACT_RE.match(name)
        if match:
            runs[match["run"]].append(os.path.join(artifacts_dir, name))

    for run, rep_dirs in sorted(runs.items()):
        target = os.path.join(benchmarks_dir, run)
        counts = {}
        for sub in SUBDIRS:
            counts[sub or "go-waku"] = merge_dir([os.path.join(d, sub) for d in rep_dirs],
                                                 os.path.join(target, sub))
        if not any(counts.values()):
            print(f"{run}: no results")
            continue
        remove_same_night(benchmarks_dir, run)
        with open(os.path.join(target, "runner.txt"), "w") as f:
            f.write("github-actions ubuntu-24.04\n")
            for backend, count in counts.items():
                f.write(f"{backend}: median of {count} runs\n")
        print(f"{run}: " + ", ".join(f"{b}={c}" for b, c in counts.items()))


if __name__ == "__main__":
    main()
