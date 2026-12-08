#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
export FM_DC_DIR="${FM_DC_DIR:-/tmp/nutshell_v15_dc}"
export FM_OUT_DIR="${FM_OUT_DIR:-/tmp/nutshell_v16_lec}"
export FM_RPT_DIR="${FM_RPT_DIR:-$ROOT_DIR/reports/v1.6/lec}"

mkdir -p "$FM_OUT_DIR" "$FM_RPT_DIR"
export PATH="/opt/Synopsys/fm/V-2023.12-SP3/bin:$PATH"

cd "$FM_OUT_DIR"

if [[ "${FM_SKIP_STAGE1:-0}" != "1" ]]; then
  echo "=== [1/3] Formality LEC: L2MetaWayArray ==="
  fm_shell -f "$ROOT_DIR/scripts/asic/fm_lec_l2_meta_way.tcl" < /dev/null > "$FM_OUT_DIR/fm_l2_meta_way.log" 2>&1
fi

if [[ "${FM_SKIP_STAGE2:-0}" != "1" ]]; then
  echo "=== [2/3] Formality LEC: MesiL1Array ==="
  fm_shell -f "$ROOT_DIR/scripts/asic/fm_lec_l1_array.tcl" < /dev/null > "$FM_OUT_DIR/fm_l1_array.log" 2>&1
fi

echo "=== [3/3] Formality LEC: NutShellCacheIpTop (Compositional) ==="
fm_shell -f "$ROOT_DIR/scripts/asic/fm_lec_top.tcl" < /dev/null > "$FM_OUT_DIR/fm_top.log" 2>&1

echo "=== Formality LEC Summary ==="
for stage in l2_meta_way l1_array top; do
  echo "--- $stage ---"
  grep -E "Verification (SUCCEEDED|FAILED)|Passing|Failing|Aborted|Unmatched" "$FM_RPT_DIR/${stage}_status.rpt" || true
done

echo "=== Running SRAM Black Box Audit ==="
/usr/bin/python3 "$ROOT_DIR/scripts/audit_sram_blackbox.py" \
  --netlist "$FM_DC_DIR/NutShellCacheIpTop_mapped.v" \
  --out "$FM_RPT_DIR/sram_blackbox_audit.md"
