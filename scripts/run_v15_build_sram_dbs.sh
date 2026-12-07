#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LOG_DIR="/tmp/nutshell_v15_sram_db"
mkdir -p "$LOG_DIR"

export PATH="/opt/Synopsys/lc/V-2023.12/bin:$PATH"
lc_shell -f "$ROOT_DIR/scripts/asic/build_sram_dbs.tcl" < /dev/null > "$LOG_DIR/lc_compile.log" 2>&1
ls -lh "$LOG_DIR"/*.db
