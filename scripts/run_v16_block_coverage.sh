#!/usr/bin/env bash
# V1.6 block-level coverage: Soft IP top, SRAM wrapper, L1 and L2 arrays.
# Memory-safe build: verilate first (no --binary), then compile with make, one
# testbench at a time. Usage: scripts/run_v16_block_coverage.sh [jobs] [block...]
set -euo pipefail

jobs="${1:-2}"
shift || true
project_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_root"
source scripts/env.sh

out_root="reports/v16_dv/run/blocks"
mkdir -p "$out_root"
coverage_flags=(--coverage-line --coverage-branch --coverage-toggle --coverage-fsm)

declare -A TOPS=(
  [sram_sp_wrapper]=SramSpWrapper_tb
  [nutshell_cache_ip_top]=NutShellCacheIpTop_tb
  [mesi_l1_array]=MesiL1Array_tb
  [shared_l2_directory_array]=SharedL2DirectoryArray_tb
)
blocks=("$@")
[[ ${#blocks[@]} -gt 0 ]] || blocks=(sram_sp_wrapper nutshell_cache_ip_top mesi_l1_array shared_l2_directory_array)

for name in "${blocks[@]}"; do
  top="${TOPS[$name]}"
  mdir="$out_root/${name}_obj"
  dat="$out_root/${name}.dat"
  rm -rf "$mdir"; rm -f "$dat"; mkdir -p "$mdir"
  echo "=== V1.6 block coverage: ${name} (${top}) ==="
  if ! (cd rtl && verilator --cc --exe --main --timing --assert "${coverage_flags[@]}" \
      -CFLAGS -O0 -Wno-fatal -Wno-BLKSEQ --unroll-count 10000 \
      --top-module "$top" --Mdir "../$mdir" \
      -f "../dv/blocks/${name}/filelist.f") >"$out_root/${name}_build.log" 2>&1; then
    tail -n 60 "$out_root/${name}_build.log"; exit 1
  fi
  if ! make -s -j "$jobs" -C "$mdir" -f "V${top}.mk" >>"$out_root/${name}_build.log" 2>&1; then
    tail -n 60 "$out_root/${name}_build.log"; exit 1
  fi
  if ! "$mdir/V$top" "+verilator+coverage+file+$dat" >"$out_root/${name}_run.log" 2>&1; then
    cat "$out_root/${name}_run.log"; exit 1
  fi
  grep -h "PASS" "$out_root/${name}_run.log" || { echo "no PASS in ${name}"; exit 1; }
  rm -rf "$mdir"
done
