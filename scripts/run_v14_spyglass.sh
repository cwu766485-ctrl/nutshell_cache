#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RPT_DIR="$ROOT_DIR/reports/v1.4/spyglass"
mkdir -p "$RPT_DIR"

export SPYGLASS_HOME=/opt/Synopsys/spyglass/V-2023.12-SP1/SPYGLASS_HOME
export PATH="$SPYGLASS_HOME/bin:$PATH"

cd "$ROOT_DIR/rtl"
sg_shell -tcl "$ROOT_DIR/scripts/spyglass/run_spyglass.tcl" < /dev/null > "$RPT_DIR/sg_shell.log" 2>&1

# Remove temporary SpyGlass project directories after extracting reports
rm -rf "$ROOT_DIR"/.sg_proj_* "$ROOT_DIR"/rtl/.sg_proj_* "$ROOT_DIR"/rtl/spyglass-1* "$ROOT_DIR"/rtl/sg_shell_command.log "$ROOT_DIR"/spyglass-1* "$ROOT_DIR"/sg_shell_command.log

echo "=== SpyGlass Summary ==="
for f in "$RPT_DIR"/*_summary.rpt; do
  echo "--- $(basename "$f") ---"
  cat "$f"
done
