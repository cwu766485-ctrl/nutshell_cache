#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="/tmp/nutshell_v14_bench"
REPORT_DIR="$ROOT_DIR/reports/v1.4/dv"
mkdir -p "$BUILD_DIR" "$REPORT_DIR" "$ROOT_DIR/benchmarks/results"

echo "=== Compiling V14CacheBenchmark_tb with VCS ==="
(
  cd "$ROOT_DIR/rtl"
  vcs -full64 -sverilog +v2k -timescale=1ns/1ps -lca \
    -f "$ROOT_DIR/dv/blocks/v14_benchmark/filelist.f" \
    -top V14CacheBenchmark_tb \
    -Mdir="$BUILD_DIR/csrc" \
    -o "$BUILD_DIR/simv_bench" \
    -l "$REPORT_DIR/v14_benchmark_compile.log"
)

echo "=== Running V14CacheBenchmark_tb ==="
"$BUILD_DIR/simv_bench" -l "$REPORT_DIR/v14_benchmark.log"

/usr/bin/python3 "$ROOT_DIR/scripts/parse_v14_axi_benchmark.py"
/usr/bin/python3 "$ROOT_DIR/scripts/parse_v14_benchmark.py" "$REPORT_DIR/v14_benchmark.log"
