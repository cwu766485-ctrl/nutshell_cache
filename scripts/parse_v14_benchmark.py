#!/usr/bin/env python3
"""Parse V1.4 native VCS benchmark output into JSON and CSV."""

import csv
import json
import sys
from pathlib import Path

LOG_PATH = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("reports/v1.4/dv/v14_benchmark.log")
OUT_JSON = Path("benchmarks/results/v14_sram_benchmark.json")
OUT_CSV = Path("benchmarks/results/v14_sram_benchmark.csv")

FIELDS = [
    "workload",
    "case",
    "mem_delay",
    "ops",
    "window_cycles",
    "mean_latency_cycles",
    "max_latency_cycles",
    "ops_per_cycle",
    "l1_hits",
    "l1_misses",
    "l2_refill_hits",
    "l2_refill_misses",
    "snoops",
    "dirty_writebacks",
    "parallel_speedup_vs_serial",
]


def main() -> None:
    text = LOG_PATH.read_text(encoding="utf-8", errors="replace")
    rows = []
    for line in text.splitlines():
        if line.startswith("BENCH_V14,"):
            rows.append(json.loads(line.split("BENCH_V14,", 1)[1]))
    if not rows:
        raise RuntimeError(f"No BENCH_V14 records found in {LOG_PATH}")

    payload = {
        "schema_version": 1,
        "benchmark_version": "4_v14_sram",
        "dut": "CoherentCacheSubsystem (L1_SETS=128, L2_SETS=512, SramSpWrapper Behavioral 4096x64)",
        "clock_period_ns": 10,
        "results": rows,
    }
    OUT_JSON.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    with OUT_CSV.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=FIELDS)
        writer.writeheader()
        for r in rows:
            writer.writerow({k: r[k] for k in FIELDS})

    print(f"Wrote {OUT_JSON} and {OUT_CSV} ({len(rows)} rows)")


if __name__ == "__main__":
    main()
