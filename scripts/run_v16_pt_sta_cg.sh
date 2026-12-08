#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STA_OUT="/tmp/nutshell_v16_sta_cg"
RPT_DIR="$ROOT_DIR/reports/v1.6/sta_cg"
mkdir -p "$STA_OUT" "$RPT_DIR"

export PATH="/opt/Synopsys/prime/V-2023.12-SP2/bin:$PATH"
export STA_CLK_PERIOD="${STA_CLK_PERIOD:-4.00}"

cd "$STA_OUT"
pt_shell -f "$ROOT_DIR/scripts/asic/pt_sta_v16_cg.tcl" < /dev/null > "$STA_OUT/pt_sta.log" 2>&1

echo "=== V1.6 CG PrimeTime 5-Corner QoR Summary (CLK_PERIOD=${STA_CLK_PERIOD} ns) ==="
for f in "$RPT_DIR"/*_qor.rpt; do
  echo "--- $(basename "$f") ---"
  grep -E 'Timing Path Group|Critical Path|Worst Hold|Total Negative|No\. of Violating' "$f" || true
done
