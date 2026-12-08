#!/usr/bin/env python3
"""Record current-fingerprint V1.6 release campaigns in the V1.6 run tree."""

from __future__ import annotations

import argparse
import fcntl
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

from dv.coverage.v16_release import BLOCK_DATASET_IDS, CAMPAIGNS, ROOT, RUN, files_attestation, fingerprint, read_json, valid_result, write_json
from dv.coverage.coverage_raw_runs import DATASETS
from dv.coverage.rtl_coverage_dataset_manifest import DATASET_META

ARTIFACTS = {
    "coherence_v16_block_audit": [p for label, (dat, info, _) in DATASETS.items()
                                  if DATASET_META[label]["id"] in BLOCK_DATASET_IDS for p in (dat, info)],
    "coherence_coverage_audit": [p for dat, info, _ in DATASETS.values() for p in (dat, info)],
    "coherence_rtl_fsm_gate": [ROOT / f"reports/coherence/rtl_fsm/{name}" for name in
                              ("summary.json", "transition_matrix.csv", "source_fingerprint.txt")],
    "coherence_full_system_evidence_gate": [ROOT / f"reports/full_system/{name}" for name in
                                           ("functional_coverage.json", "cross_coverage.json",
                                            "full_system_coverage_closure.json", "full_system_coverage.json")],
}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", nargs="*", metavar="TARGET")
    parser.add_argument("--jobs", type=int, default=2)
    args = parser.parse_args()
    if args.jobs < 1 or any(name not in CAMPAIGNS for name in args.targets):
        parser.error(f"Use positive jobs and a target from {', '.join(CAMPAIGNS)}")
    logs = RUN / "campaigns"
    logs.mkdir(parents=True, exist_ok=True)
    status_file = RUN / "campaigns.json"
    with (RUN / ".campaign-lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        current = fingerprint()
        statuses = read_json(status_file)
        failed = False
        for target in args.targets or CAMPAIGNS:
            log = logs / f"{target}.log"
            required = ARTIFACTS.get(target, [])
            paths = {path.relative_to(ROOT).as_posix() for path in [log, *required]}
            previous = statuses.get(target, {})
            if previous.get("source_fingerprint") == current and valid_result(previous, current, paths):
                print(f"{target} PASS (reused)", flush=True)
                continue
            statuses.pop(target, None)
            write_json(status_file, statuses)
            # Legacy Make entry points write some tracked report and benchmark
            # files. Save those exact checkout bytes, even for local edits.
            tracked = subprocess.check_output(
                ["git", "ls-files", "-z", "reports/full_system", "reports/litmus",
                 "benchmarks/results", "docs/coverage_audit_phase1"],
                cwd=ROOT,
            ).decode().strip("\0").split("\0")
            saved = {ROOT / name: (ROOT / name).read_bytes()
                     for name in tracked if name and (ROOT / name).is_file()}
            print(f"Running {target}", flush=True)
            with tempfile.TemporaryDirectory(dir=RUN) as temp:
                environment = dict(os.environ, TMPDIR=temp)
                try:
                    with log.open("w") as stream:
                        result = subprocess.run(
                            (["bash", "-c", "python3 -m dv.coverage.full_system_closure && "
                              'make "COHERENCE_JOBS=$1" coherence_full_system_evidence_gate', "v16", str(args.jobs)]
                             if target == "coherence_full_system_evidence_gate"
                             else ["make", f"COHERENCE_JOBS={args.jobs}", target]),
                            cwd=ROOT, env=environment, stdout=stream, stderr=subprocess.STDOUT, check=False,
                        )
                    # Copy tracked generated evidence before restoring history.
                    evidence = [log]
                    for path in required:
                        if not path.is_file():
                            continue
                        if path in saved:
                            copy = logs / f"{target}.{path.name}"
                            shutil.copyfile(path, copy)
                            evidence.append(copy)
                        else:
                            evidence.append(path)
                    rc = result.returncode if len(evidence) == len(required) + 1 else result.returncode or 1
                finally:
                    for path, content in saved.items():
                        if not path.is_file() or path.read_bytes() != content:
                            path.write_bytes(content)
            if fingerprint() != current:
                raise SystemExit("Verification inputs changed during the campaign")
            statuses[target] = {"source_fingerprint": current, "returncode": rc,
                                "files": files_attestation(evidence)}
            write_json(status_file, statuses)
            print(f"{target} {'PASS' if rc == 0 else f'FAIL (exit {rc})'}", flush=True)
            failed |= rc != 0
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())
