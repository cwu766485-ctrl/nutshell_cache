#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export PX_NETLIST="${PX_NETLIST:-/tmp/nutshell_v15_dc/NutShellCacheIpTop_mapped.v}"
export PX_SAIF_DIR="${PX_SAIF_DIR:-/tmp/nutshell_v16_saif/baseline}"
export PX_RPT_DIR="${PX_RPT_DIR:-$ROOT_DIR/reports/v1.6/power}"
export PX_CLK_PERIOD="${PX_CLK_PERIOD:-4.00}"
PT_LOG_DIR="${PT_LOG_DIR:-/tmp/nutshell_v16_px}"
CORNERS="${PX_CORNERS:-tt0p9v25c ffg0p99v125c}"

mkdir -p "$PX_RPT_DIR" "$PT_LOG_DIR"
export PATH="/opt/Synopsys/prime/V-2023.12-SP2/bin:$PATH"

cd "$PT_LOG_DIR"
for c in $CORNERS; do
  export PX_CORNER="$c"
  if [[ "$c" == "ssg0p81v125c" ]]; then
    export PX_WORKLOADS="idle mixed_random"
  else
    export PX_WORKLOADS="idle l1_read_hit l1_write_hit l1_miss_l2_hit dram_refill dirty_writeback mesi_ping_pong mixed_random"
  fi
  echo "=== Running PrimeTime PX for corner=$c ==="
  pt_shell -f "$ROOT_DIR/scripts/asic/pt_px_power.tcl" < /dev/null > "$PT_LOG_DIR/pt_px_${c}.log" 2>&1
done

echo "=== PrimeTime PX Power Summary ==="
for f in "$PX_RPT_DIR"/*_power.rpt; do
  echo "--- $(basename "$f") ---"
  grep -E "Total Dynamic Power|Cell Leakage Power|Total Power" "$f" || true
done
