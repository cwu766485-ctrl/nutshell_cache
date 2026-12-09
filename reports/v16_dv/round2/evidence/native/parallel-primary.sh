#!/usr/bin/env bash
set -euo pipefail
source scripts/env.sh
run=reports/v16_dv/run/round2
out="$run/native-primary"
bin=reports/coherence/obj_dir/VCoherentCacheSubsystem_tb
pids=()
mkdir -p "$out"
for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do
  (stdbuf -oL "$bin" "+seed=$seed" "+verilator+coverage+file+$out/seed_$seed.dat" > "$out/seed_$seed.log" 2>&1) &
  pids+=("$!")
done
(stdbuf -oL "$bin" +l2_multisnoop_only "+verilator+coverage+file+$out/multisnoop.dat" > "$out/multisnoop.log" 2>&1) &
pids+=("$!")
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
if (( status )); then exit "$status"; fi
if [[ -s "$run/native-presmoke.dat" && -s "$run/native-presmoke.log" ]] &&
    grep -Fq "PASS: dual-L1 MESI directed, backpressure, reset, concurrency, and random regression" "$run/native-presmoke.log"; then
  cp "$run/native-presmoke.dat" "$out/smoke.dat"
  cp "$run/native-presmoke.log" "$out/smoke.log"
else
  stdbuf -oL "$bin" "+verilator+coverage+file+$out/smoke.dat" > "$out/smoke.log" 2>&1
fi
verilator_coverage --write "$out/coverage.dat" "$out/smoke.dat" "$out/multisnoop.dat" "$out"/seed_*.dat
verilator_coverage --filter-type line --write-info "$out/coverage_line.info" "$out/coverage.dat"
sed '/^BRDA:/d; /^BRF:/d; /^BRH:/d' "$out/coverage_line.info" > "$out/coverage.info"
printf '%s\n' 'Seven checked main-subsystem runs merged'
