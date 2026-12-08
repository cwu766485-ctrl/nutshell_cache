#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DC_OUT="/tmp/nutshell_v16_dc_cg"
RPT_DIR="$ROOT_DIR/reports/v1.6/dc_cg"
mkdir -p "$DC_OUT" "$RPT_DIR"

export PATH="/opt/Synopsys/syn/V-2023.12-SP1/bin:$PATH"

cd "$ROOT_DIR/rtl"

echo "=== [1/3] Clock-Gated DC: L2MetaWayArray ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth_cg_l2_meta_way.tcl" < /dev/null > "$DC_OUT/dc_l2_meta_way.log" 2>&1

echo "=== [2/3] Clock-Gated DC: MesiL1Array ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth_cg_l1_array.tcl" < /dev/null > "$DC_OUT/dc_l1_array.log" 2>&1

echo "=== [3/3] Clock-Gated DC: Top NutShellCacheIpTop ==="
stdbuf -oL -eL dc_shell -f "$ROOT_DIR/scripts/asic/dc_synth_cg.tcl" < /dev/null > "$DC_OUT/dc_synth.log" 2>&1

echo "=== Clock-Gated DC QoR Summary ==="
cat "$RPT_DIR/qor.rpt"
echo "=== Clock Gating Summary ==="
cat "$RPT_DIR/clock_gating.rpt"
