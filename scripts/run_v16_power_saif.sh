#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NETLIST_MODE="${NETLIST_MODE:-gls}"
NETLIST_PATH="${NETLIST_PATH:-/tmp/nutshell_v15_dc/NutShellCacheIpTop_mapped.v}"
SAIF_OUT_DIR="${SAIF_OUT_DIR:-/tmp/nutshell_v16_saif/baseline}"
BUILD_DIR="${BUILD_DIR:-/tmp/nutshell_v16_vcs_${NETLIST_MODE}}"
STATS_CSV="${STATS_CSV:-$ROOT_DIR/reports/v1.6/power/workload_stats.csv}"

STD_V="/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/verilog/tcbn28hpcplusbwp7t40p140_110a/tcbn28hpcplusbwp7t40p140.v"
SRAM_V="/home/ray/pdk/TSMC28/sram/TSMCHOME/sram/Front_End/verilog/tsn28hpcpl2spsrammacros_180a/TS1N28HPCPL2SVTB4096X64M4MWBASO/TS1N28HPCPL2SVTB4096X64M4MWBASO_tt0p9v25c.v"

export PATH="/opt/Synopsys/vcs/V-2023.12-SP1/bin:/opt/Synopsys/prime/V-2023.12-SP2/bin:$PATH"

mkdir -p "$SAIF_OUT_DIR" "$BUILD_DIR" "$(dirname "$STATS_CSV")"

echo "=== Compiling V16PowerWorkload_tb (mode=$NETLIST_MODE) ==="
cd "$ROOT_DIR/rtl"
if [[ "$NETLIST_MODE" == "gls" ]]; then
  vcs -full64 -sverilog -timescale=1ns/1ps \
    +delay_mode_zero +notimingchecks +nospecify +define+UNIT_DELAY +define+NO_TCHK \
    +vcs+initreg+random \
    common/CoherenceProtocol.sv \
    "$STD_V" \
    "$SRAM_V" \
    "$NETLIST_PATH" \
    ../dv/blocks/v16_power_workloads/tb/V16PowerWorkload_tb.sv \
    -top V16PowerWorkload_tb \
    -Mdir="$BUILD_DIR/csrc" \
    -o "$BUILD_DIR/simv_pwr" \
    > "$BUILD_DIR/compile.log" 2>&1
else
  vcs -full64 -sverilog -timescale=1ns/1ps \
    +define+SRAM_TECH_TSMC28 +define+UNIT_DELAY +notimingchecks +nospecify \
    -f ../dv/blocks/v16_power_workloads/filelist.f \
    "$SRAM_V" \
    -top V16PowerWorkload_tb \
    -Mdir="$BUILD_DIR/csrc" \
    -o "$BUILD_DIR/simv_pwr" \
    > "$BUILD_DIR/compile.log" 2>&1
fi

echo "workload,cycles,hits,misses,snoops,dirty_wb,inflight_cycles,completed_ops,axi_ar,axi_aw" > "$STATS_CSV"

WORKLOADS=(
  idle
  l1_read_hit
  l1_write_hit
  l1_miss_l2_hit
  dram_refill
  dirty_writeback
  mesi_ping_pong
  mixed_random
)

for wl in "${WORKLOADS[@]}"; do
  echo "=== Running workload: $wl ==="
  log_file="$BUILD_DIR/${wl}.log"
  saif_file="$SAIF_OUT_DIR/${wl}.saif"
  extra_args=""
  if [[ "$wl" == "l1_read_hit" && "$NETLIST_MODE" == "gls" ]]; then
    extra_args="+vcd=$SAIF_OUT_DIR/l1_read_hit_sample.vcd"
  fi
  "$BUILD_DIR/simv_pwr" -no_save +vcs+initreg+0 +workload="$wl" +saif="$saif_file" $extra_args > "$log_file" 2>&1
  grep -q "PASS workload=$wl" "$log_file"
  grep "WORKLOAD_STAT," "$log_file" | sed 's/^WORKLOAD_STAT,//' >> "$STATS_CSV"
  if [[ ! -s "$saif_file" ]]; then
    echo "ERROR: Empty SAIF file $saif_file" >&2
    exit 1
  fi
done

if [[ -s "$SAIF_OUT_DIR/l1_read_hit_sample.vcd" ]]; then
  echo "=== Cross-checking VCD -> SAIF via vcd2saif ==="
  vcd2saif -input "$SAIF_OUT_DIR/l1_read_hit_sample.vcd" -output "$SAIF_OUT_DIR/l1_read_hit_vcd2saif.saif" > "$BUILD_DIR/vcd2saif.log" 2>&1
fi

echo "=== All 8 SAIF workloads PASS ==="
cat "$STATS_CSV"
