#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DC_OUT="/tmp/nutshell_v15_dc"
RPT_DIR="$ROOT_DIR/reports/v1.5/dc"
mkdir -p "$DC_OUT" "$RPT_DIR"

export PATH="/opt/Synopsys/syn/V-2023.12-SP1/bin:$PATH"

cd "$ROOT_DIR/rtl"

echo "=== [1/3] Synthesizing L2MetaWayArray (1 slice, linked 8x) ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth_l2_meta_way.tcl" < /dev/null > "$DC_OUT/dc_l2_meta_way.log" 2>&1

echo "=== [2/3] Synthesizing MesiL1Array ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth_l1_array.tcl" < /dev/null > "$DC_OUT/dc_l1_array.log" 2>&1

echo "=== [3/3] Synthesizing Top NutShellCacheIpTop ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth.tcl" < /dev/null > "$DC_OUT/dc_synth.log" 2>&1

echo "=== DC Synthesis QoR Summary ==="
cat "$RPT_DIR/qor.rpt"
