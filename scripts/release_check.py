#!/usr/bin/env python3
"""Check the V1.6.1 release criteria and write reports/release_v1.6.1/.

V1.6.1 is V1.6 plus the BUG-R05-001 fix in CpuMmioRouter.sv; the frozen
V1.6 package (tag v1.6, reports/release_v1.6/) is left untouched.

Criteria (the v1.3.2 criteria, approved by the project owner on 2026-12-04,
carried over to V1.6):
  * every RTL line is hit by at least one dataset;
  * every branch is hit, except the approved unreachable outcome below;
  * every unhit toggle point is in the approved list docs/toggle_review_v1.6.csv;
  * the RTL-derived FSM gate is closed.
All datasets must come from the committed sources: run `make
coherence_coverage_audit coherence_v16_targeted_coverage coherence_rtl_fsm_gate`
and scripts/run_v16_block_coverage.sh on a clean checkout first.
CI evidence is read from GitHub for the tested commit (needs `gh`).
"""
import csv
import hashlib
import json
import os
import shutil
import subprocess
import sys
import tempfile

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
sys.path.insert(0, os.getcwd())

import coverage_union as cov  # noqa: E402
from dv.coverage.rtl_coverage_dataset_manifest import source_fingerprint  # noqa: E402

VERSION = "v1.6.1"
OUT = "reports/release_v1.6.1"
REPO = "cwu766485-ctrl/nutshell_cache"
FSM_DIR = "reports/coherence/rtl_fsm"
APPROVED_TOGGLES = "docs/toggle_review_v1.6.csv"
APPROVAL_DATE = "2026-12-09"  # owner approved the V1.6 toggle groups and the carried-over branch waiver
APPROVED_BRANCHES = {("bus/axi/LineMemoryAxi4Adapter.sv", 368, "else")}
SOURCES = ["rtl", "dv", "formal", "tests", "scripts", "Makefile", "mk"]


def run(*command):
    return subprocess.run(command, check=True, capture_output=True, text=True).stdout


def union(load):
    total = {}
    for path in cov.ALL:
        for key, count in load(path).items():
            total[key] = total.get(key, 0) + count
    return total


def toggle_rows(path):
    # Line numbers are informative only.
    with open(path, newline="") as stream:
        return {(r["group"], r["class"], r["file"], r["signal"], r["edge"])
                for r in csv.DictReader(stream)}


def sha256(path):
    with open(path, "rb") as stream:
        return hashlib.sha256(stream.read()).hexdigest()


def main():
    errors = []
    if APPROVAL_DATE is None or not os.path.exists(APPROVED_TOGGLES):
        errors.append("the V1.6 toggle list has not been approved")
    if run("git", "status", "--porcelain", "--", *SOURCES).strip():
        errors.append("uncommitted changes in the verified sources")
    commit = run("git", "log", "-1", "--format=%H", "--", *SOURCES).strip()
    committed = int(run("git", "log", "-1", "--format=%ct", commit))
    for path in cov.ALL:
        if os.path.getmtime(path) < committed:
            errors.append(f"{path} is older than the tested commit")

    lines = union(cov.lines)
    branches = union(lambda path: cov.points(path, "v_branch"))
    toggles = union(lambda path: cov.points(path, "v_toggle"))
    errors += [f"line not hit: {key}" for key, count in lines.items() if not count]
    open_branches = {(k[0], k[1], k[3]) for k, count in branches.items() if not count}
    errors += [f"branch not hit or approved: {b}" for b in open_branches - APPROVED_BRANCHES]
    with tempfile.TemporaryDirectory() as folder:
        current = os.path.join(folder, "toggles.csv")
        review = subprocess.run([sys.executable, "scripts/toggle_review.py", current],
                                capture_output=True, text=True)
        if review.returncode:
            errors.append(review.stderr.strip())
        unhit = toggle_rows(current)
    approved = toggle_rows(APPROVED_TOGGLES) if os.path.exists(APPROVED_TOGGLES) else set()
    errors += [f"toggle not hit or approved: {row}" for row in sorted(unhit - approved)]

    fingerprint = source_fingerprint()[0]
    if not os.path.exists(f"{FSM_DIR}/summary.json"):
        sys.exit(f"{VERSION}: OPEN, the FSM gate has not completed")
    with open(f"{FSM_DIR}/summary.json") as stream:
        fsm = json.load(stream)
    with open(f"{FSM_DIR}/source_fingerprint.txt") as stream:
        if stream.read().strip() != fingerprint:
            errors.append("FSM results belong to other sources")
    if fsm["status"] != "CLOSED":
        errors.append("FSM gate is not closed")

    # CI evidence: a successful run on the tested commit, or on a later commit
    # of the branch whose verified sources are identical (docs-only commits).
    branch = run("git", "rev-parse", "--abbrev-ref", "@{upstream}").strip().split("/", 1)[1]
    runs = json.loads(run("gh", "run", "list", "--repo", REPO, "--branch", branch,
                          "--limit", "50", "--json", "databaseId,conclusion,url,headSha"))
    passed = [r for r in runs if r["conclusion"] == "success" and subprocess.run(
        ["git", "diff", "--quiet", commit, r["headSha"], "--", *SOURCES]).returncode == 0]
    if not passed:
        errors.append(f"no successful CI run on sources identical to {commit}")
    if errors:
        print("\n".join(errors[:40]))
        sys.exit(f"{VERSION}: OPEN, {len(errors)} findings")

    def ratio(points):
        return {"hit": sum(count > 0 for count in points.values()), "total": len(points)}

    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(OUT)
    with open(f"{OUT}/coverage_summary.txt", "w") as stream:
        stream.write(run(sys.executable, "scripts/coverage_union.py"))
    shutil.copy(f"{FSM_DIR}/transition_matrix.csv", f"{OUT}/fsm_transition_matrix.csv")
    shutil.copy(f"{FSM_DIR}/summary.md", f"{OUT}/fsm_summary.md")
    manifest = {
        "release": VERSION,
        "status": "PASS",
        "tested_commit": commit,
        "source_fingerprint": fingerprint,
        "ci_run": passed[0]["url"],
        "ci_commit": passed[0]["headSha"],
        "coverage": {"line": ratio(lines), "branch": ratio(branches), "toggle": ratio(toggles),
                     "fsm_native": fsm["native_fsm_clean"], "fsm_rtl_derived": fsm["status"]},
        "approvals": {
            "approved_by": "project owner", "date": APPROVAL_DATE,
            "unreachable_branches": [list(b) for b in sorted(APPROVED_BRANCHES)],
            "toggle_list": APPROVED_TOGGLES,
            "toggle_points": {kind: sum(row[1] == kind for row in unhit)
                              for kind in ("constant", "open")},
        },
    }
    with open(f"{OUT}/manifest.json", "w") as stream:
        json.dump(manifest, stream, indent=2, ensure_ascii=False)
        stream.write("\n")
    files = run("git", "ls-files", "rtl").split()
    files += ["docs/toggle_review_v1.6.md", APPROVED_TOGGLES]
    files += [f"{OUT}/{name}" for name in sorted(os.listdir(OUT))]
    with open(f"{OUT}/SHA256SUMS", "w") as stream:
        stream.writelines(f"{sha256(path)}  {path}\n" for path in files)
    print(json.dumps(manifest, indent=2, ensure_ascii=False))


if __name__ == "__main__":
    main()
