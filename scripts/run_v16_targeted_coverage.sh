#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/env.sh
export PYTHONPATH="$PWD"
out=reports/v16_dv/run
mkdir -p "$out"
exec 9>"$out/.targeted-lock"
flock 9
ulimit -c 0
jobs="${1:-2}"
rm -f "$out/targeted-run.tsv" "$out/targeted.json"
fingerprint=$(python3 -m dv.coverage.v16_release --fingerprint)
flags=(--binary --timing --assert --coverage-line --coverage-branch --coverage-toggle --coverage-fsm -j "$jobs" -CFLAGS -O0 -Wno-fatal -Wno-BLKSEQ --unroll-count 10000)
build() {
    local block="$1" top="$2" label="$3"
    (cd rtl && verilator "${flags[@]}" --top-module "$top" --Mdir "../$out/${label}_obj" \
        -f "../dv/blocks/$block/filelist.f") > "$out/$label-build.log" 2>&1
}
run_scope() {
    local top="$1" build_label="$2" scope="$3"
    shift 3
    local dat="$out/$scope.dat"
    local rc=0
    rm -f "$dat" "$out/$scope.info"
    "$out/${build_label}_obj/V$top" "$@" "+verilator+coverage+file+$dat" > "$out/$scope.log" 2>&1 || rc=$?
    if (( rc == 0 )); then
        verilator_coverage --filter-type line --write-info "$out/$scope.info" "$dat"
    else
        tail -12 "$out/$scope.log"
    fi
    printf '%s\t%s\t%s\n' "$scope" "$top" "$rc" >> "$out/targeted-run.tsv"
}
build coherent_cache_axi_subsystem CoherentCacheAxiSubsystem_tb axi
for scope in v16_response_hold v16_counter_boundary v16_axi_decerr v16_secondary_grant_fault v16_fault_status v16_replacement_fault v16_core1_stale_put v16_checked_addresses v16_secondary_writeback; do
    run_scope CoherentCacheAxiSubsystem_tb axi "$scope" "+$scope"
done
for seed in 6699 24301 12648430 195936478 219540062; do
    run_scope CoherentCacheAxiSubsystem_tb axi "axi_seed_$seed" "+seed=$seed"
done
run_scope CoherentCacheAxiSubsystem_tb axi axi_existing_directed +coverage_directed
build shared_line_engine SharedLineEngine_tb engine-targeted
run_scope SharedLineEngine_tb engine-targeted shared_line_engine
yosys -Q -s formal/v16_engine_grant_disabled.ys > "$out/engine-grant-disabled.log"
python3 -m dv.coverage.v16_release --attest-targeted "$fingerprint"
awk -F '\t' '$3 != 0 { failure=1 } END { exit failure }' "$out/targeted-run.tsv"
