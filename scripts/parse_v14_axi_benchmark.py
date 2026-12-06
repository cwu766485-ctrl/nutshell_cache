#!/usr/bin/env python3
"""Parse V1.4 VCS AXI benchmark logs into JSON and CSV matching v3 schema."""

import csv
import json
from pathlib import Path

SEEDS = [6699, 24301, 12648430, 195936478, 219540062]
LOG_DIR = Path("reports/v1.4/dv")
OUT_JSON = Path("benchmarks/results/axi_top_benchmark_v3_v14_sram.json")
OUT_CSV = Path("benchmarks/results/axi_top_benchmark_v3_v14_sram.csv")

FIELDS = [
    "seed",
    "cycles",
    "ops",
    "mean_latency_cycles",
    "p95_latency_cycles",
    "ops_per_cycle",
    "read_beats",
    "write_beats",
    "read_bytes_per_cycle",
    "write_bytes_per_cycle",
    "total_bytes_per_cycle",
    "peak_read_outstanding",
    "ar_stalls",
    "aw_stalls",
    "w_stalls",
    "r_stalls",
    "b_stalls",
]


def main() -> None:
    rows = []
    for seed in SEEDS:
        log_path = LOG_DIR / f"axi_seed_{seed}.log"
        text = log_path.read_text(encoding="utf-8", errors="replace")
        found = None
        for line in text.splitlines():
            if line.startswith("AXI_TOP_BENCH,"):
                found = json.loads(line.split("AXI_TOP_BENCH,", 1)[1])
                break
        if found is None:
            raise RuntimeError(f"Missing AXI_TOP_BENCH line in {log_path}")
        rows.append(found)

    payload = {
        "schema_version": 1,
        "benchmark_version": "3_v14_sram",
        "dut": "CoherentCacheAxiSubsystem with SramSpWrapper (synchronous 4096x64 SRAM) and standalone AXI RAM model",
        "clock_period_ns": 10,
        "seed_count": len(rows),
        "metric_definitions": {
            "mean_latency_cycles": "Mean accepted CPU request to CPU response latency measured in the SV testbench",
            "p95_latency_cycles": "Nearest-rank P95 of accepted CPU request to CPU response samples",
            "ops_per_cycle": "Completed CPU requests divided by active simulation cycles",
            "memory_bandwidth": "Accepted AXI R/W data beats times 8 bytes divided by simulation cycles",
            "peak_read_outstanding": "Maximum concurrent AXI read bursts observed by the independent top-level memory model",
        },
        "results": rows,
    }
    OUT_JSON.write_text(json.dumps(payload, indent=2) + "\n", encoding="utf-8")

    with OUT_CSV.open("w", newline="", encoding="utf-8") as fh:
        writer = csv.DictWriter(fh, fieldnames=FIELDS)
        writer.writeheader()
        for r in rows:
            writer.writerow({k: r[k] for k in FIELDS})

    print(f"Wrote {OUT_JSON} and {OUT_CSV} ({len(rows)} seeds)")


if __name__ == "__main__":
    main()
