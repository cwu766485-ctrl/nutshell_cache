#!/usr/bin/env bash
set -euo pipefail
source scripts/env.sh
out=reports/v16_dv/run/round2/native-natural
mkdir -p "$out"
bin=reports/coherence/fsm_obj_dir/VCoherentCacheSubsystem_tb
while [[ ! -x "$bin" ]]; do sleep 5; done
pids=()
for seed in 00000001 00001234 5EEDC0DE DEADBEEF 2468ACE0; do
  (stdbuf -oL "$bin" +natural_only "+seed=$seed" "+verilator+coverage+file+$out/seed_$seed.dat" > "$out/seed_$seed.log" 2>&1) &
  pids+=("$!")
done
(stdbuf -oL "$bin" +natural_only "+verilator+coverage+file+$out/smoke.dat" > "$out/smoke.log" 2>&1) &
pids+=("$!")
(stdbuf -oL "$bin" "+verilator+coverage+file+$out/fsm_clean.dat" > "$out/fsm_clean.log" 2>&1) &
pids+=("$!")
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
if (( status )); then exit "$status"; fi
verilator_coverage --write "$out/natural.dat" "$out/smoke.dat" "$out"/seed_*.dat
verilator_coverage --filter-type line --write-info "$out/natural_line.info" "$out/natural.dat"
printf '%s\n' 'Six natural-only runs merged and separate native FSM stimulus completed'
