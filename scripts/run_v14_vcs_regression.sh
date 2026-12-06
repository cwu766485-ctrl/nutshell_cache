#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="${ROOT_DIR}/reports/v1.4/dv"
WORK_DIR="/tmp/nutshell_v14_vcs"
PDK_SRAM_DIR="${PDK_SRAM_DIR:-/home/ray/pdk/TSMC28/sram/TSMCHOME/sram/Front_End/verilog/tsn28hpcpl2spsrammacros_180a}"
TSMC28_4096X64="${PDK_SRAM_DIR}/TS1N28HPCPL2SVTB4096X64M4MWBASO/TS1N28HPCPL2SVTB4096X64M4MWBASO_tt0p9v25c.v"

mkdir -p "${REPORT_DIR}" "${WORK_DIR}"
SUMMARY_CSV="${REPORT_DIR}/vcs_regression_summary.csv"
echo "suite,case_name,status,log_path" > "${SUMMARY_CSV}"

PASS_COUNT=0
FAIL_COUNT=0

record_result() {
  local suite="$1"
  local name="$2"
  local status="$3"
  local log="$4"
  echo "${suite},${name},${status},${log}" >> "${SUMMARY_CSV}"
  if [[ "${status}" == "PASS" ]]; then
    PASS_COUNT=$((PASS_COUNT + 1))
    echo "[PASS] ${suite} :: ${name}"
  else
    FAIL_COUNT=$((FAIL_COUNT + 1))
    echo "[FAIL] ${suite} :: ${name} (see ${log})"
  fi
}

run_vcs_sim() {
  local suite="$1"
  local name="$2"
  shift 2
  local build_dir="${WORK_DIR}/${name}"
  local log_file="${REPORT_DIR}/${name}.log"
  mkdir -p "${build_dir}"
  cd "${ROOT_DIR}/rtl"
  if vcs -full64 -sverilog -assert svaext -timescale=1ns/1ps "$@" \
      -Mdir="${build_dir}/csrc" -o "${build_dir}/simv" > "${build_dir}/compile.log" 2>&1; then
    if "${build_dir}/simv" -no_save > "${log_file}" 2>&1; then
      if grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${log_file}"; then
        record_result "${suite}" "${name}" "FAIL" "${log_file}"
        return 1
      fi
      record_result "${suite}" "${name}" "PASS" "${log_file}"
      return 0
    else
      record_result "${suite}" "${name}" "FAIL" "${log_file}"
      return 1
    fi
  else
    cp "${build_dir}/compile.log" "${log_file}"
    record_result "${suite}" "${name}" "FAIL_COMPILE" "${log_file}"
    return 1
  fi
}

echo "=== V1.4 VCS + SVA Full Regression ==="

# 1. Block-level testbenches (11 blocks)
run_vcs_sim "block" "sram_sp_wrapper_tsmc28" +define+TEST_TSMC28 +define+UNIT_DELAY +notimingchecks +nospecify \
  -f ../dv/blocks/sram_sp_wrapper/filelist.f "${TSMC28_4096X64}"
run_vcs_sim "block" "mesi_l1_array" -f ../dv/blocks/mesi_l1_array/filelist.f
run_vcs_sim "block" "shared_l2_directory_array" -f ../dv/blocks/shared_l2_directory_array/filelist.f
run_vcs_sim "block" "mesi_l1_controller" -f ../dv/blocks/mesi_l1_controller/filelist.f
run_vcs_sim "block" "mesi_l1_snoop_arbiter" -f ../dv/blocks/mesi_l1_snoop_arbiter/filelist.f
run_vcs_sim "block" "directory_controller" -f ../dv/blocks/directory_controller/filelist.f
run_vcs_sim "block" "directory_mshr_bank" -f ../dv/blocks/directory_mshr_bank/filelist.f
run_vcs_sim "block" "shared_line_engine" -f ../dv/blocks/shared_line_engine/filelist.f
run_vcs_sim "block" "coherence_request_arbiter" -f ../dv/blocks/coherence_request_arbiter/filelist.f
run_vcs_sim "block" "dual_l1_mesi_cluster" -f ../dv/blocks/dual_l1_mesi_cluster/filelist.f
run_vcs_sim "block" "cache_bus_blocks" -f ../dv/blocks/bus_blocks/filelist.f

# 2a. Subsystem legal traffic WITH SVA bound in (+natural_only)
SUBSYS_SVA_DIR="${WORK_DIR}/coherent_cache_subsystem_sva"
mkdir -p "${SUBSYS_SVA_DIR}"
cd "${ROOT_DIR}/rtl"
if vcs -full64 -sverilog -assert svaext -ignore initializer_driver_checks -timescale=1ns/1ps \
    +define+COHERENCE_NATURAL_ONLY_BUILD \
    -f ../dv/blocks/coherent_cache_subsystem/filelist.f \
    ../dv/sva/coherence_invariants_sva.sv \
    ../dv/sva/l1_cluster_sva.sv \
    ../dv/sva/protocol_sva.sv \
    ../dv/sva/coherence_sva_binds.sv \
    -Mdir="${SUBSYS_SVA_DIR}/csrc" -o "${SUBSYS_SVA_DIR}/simv" > "${SUBSYS_SVA_DIR}/compile.log" 2>&1; then
  for arg_name in "natural_smoke:+natural_only" \
      "natural_seed_00000001:+natural_only +seed=00000001" \
      "natural_seed_00001234:+natural_only +seed=00001234" \
      "natural_seed_5EEDC0DE:+natural_only +seed=5EEDC0DE" \
      "natural_seed_DEADBEEF:+natural_only +seed=DEADBEEF" \
      "natural_seed_2468ACE0:+natural_only +seed=2468ACE0"; do
    cname="${arg_name%%:*}"
    cflag="${arg_name#*:}"
    clog="${REPORT_DIR}/subsystem_${cname}.log"
    if "${SUBSYS_SVA_DIR}/simv" -no_save ${cflag} > "${clog}" 2>&1 && \
       ! grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${clog}"; then
      record_result "subsystem_sva" "${cname}" "PASS" "${clog}"
    else
      record_result "subsystem_sva" "${cname}" "FAIL" "${clog}"
    fi
  done
else
  cp "${SUBSYS_SVA_DIR}/compile.log" "${REPORT_DIR}/subsystem_sva_compile.log"
  record_result "subsystem_sva" "compile" "FAIL_COMPILE" "${REPORT_DIR}/subsystem_sva_compile.log"
fi

# 2b. Subsystem directed L2 multisnoop victim test (non-forced)
SUBSYS_DIR="${WORK_DIR}/coherent_cache_subsystem"
mkdir -p "${SUBSYS_DIR}"
cd "${ROOT_DIR}/rtl"
if vcs -full64 -sverilog -assert svaext -ignore initializer_driver_checks -timescale=1ns/1ps \
    +define+COHERENCE_NATURAL_ONLY_BUILD \
    -f ../dv/blocks/coherent_cache_subsystem/filelist.f \
    -Mdir="${SUBSYS_DIR}/csrc" -o "${SUBSYS_DIR}/simv" > "${SUBSYS_DIR}/compile.log" 2>&1; then
  for arg_name in "multisnoop:+l2_multisnoop_only"; do
    cname="${arg_name%%:*}"
    cflag="${arg_name#*:}"
    clog="${REPORT_DIR}/subsystem_${cname}.log"
    if "${SUBSYS_DIR}/simv" -no_save ${cflag} > "${clog}" 2>&1 && \
       ! grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${clog}"; then
      record_result "subsystem_directed" "${cname}" "PASS" "${clog}"
    else
      record_result "subsystem_directed" "${cname}" "FAIL" "${clog}"
    fi
  done
else
  cp "${SUBSYS_DIR}/compile.log" "${REPORT_DIR}/subsystem_compile.log"
  record_result "subsystem_directed" "compile" "FAIL_COMPILE" "${REPORT_DIR}/subsystem_compile.log"
fi

# 3. AXI Subsystem + SVA regression
AXI_DIR="${WORK_DIR}/coherent_cache_axi_subsystem"
mkdir -p "${AXI_DIR}"
cd "${ROOT_DIR}/rtl"
if vcs -full64 -sverilog -assert svaext -timescale=1ns/1ps \
    -f ../dv/blocks/coherent_cache_axi_subsystem/filelist.f \
    ../dv/sva/coherence_invariants_sva.sv \
    ../dv/sva/l1_cluster_sva.sv \
    ../dv/sva/protocol_sva.sv \
    ../dv/sva/coherence_sva_binds.sv \
    -Mdir="${AXI_DIR}/csrc" -o "${AXI_DIR}/simv" > "${AXI_DIR}/compile.log" 2>&1; then
  for seed in 6699 24301 12648430 195936478 219540062; do
    clog="${REPORT_DIR}/axi_seed_${seed}.log"
    if "${AXI_DIR}/simv" -no_save +seed="${seed}" > "${clog}" 2>&1 && \
       ! grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${clog}"; then
      record_result "axi_sva" "seed_${seed}" "PASS" "${clog}"
    else
      record_result "axi_sva" "seed_${seed}" "FAIL" "${clog}"
    fi
  done
  for mode in stall_r stall_b stall_rb; do
    clog="${REPORT_DIR}/axi_${mode}.log"
    if "${AXI_DIR}/simv" -no_save +seed=6699 "+${mode}" > "${clog}" 2>&1 && \
       ! grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${clog}"; then
      record_result "axi_sva" "${mode}" "PASS" "${clog}"
    else
      record_result "axi_sva" "${mode}" "FAIL" "${clog}"
    fi
  done
else
  cp "${AXI_DIR}/compile.log" "${REPORT_DIR}/axi_compile.log"
  record_result "axi_sva" "compile" "FAIL_COMPILE" "${REPORT_DIR}/axi_compile.log"
fi

# AXI coverage_directed (injects protocol errors, run without SVA)
AXI_DIR_COV="${WORK_DIR}/coherent_cache_axi_cov"
mkdir -p "${AXI_DIR_COV}"
cd "${ROOT_DIR}/rtl"
if vcs -full64 -sverilog -assert svaext -timescale=1ns/1ps \
    -f ../dv/blocks/coherent_cache_axi_subsystem/filelist.f \
    -Mdir="${AXI_DIR_COV}/csrc" -o "${AXI_DIR_COV}/simv" > "${AXI_DIR_COV}/compile.log" 2>&1; then
  clog="${REPORT_DIR}/axi_coverage_directed.log"
  if "${AXI_DIR_COV}/simv" -no_save +coverage_directed > "${clog}" 2>&1 && \
     ! grep -qE "Fatal|\$fatal|Assertion.*failed|^Error:" "${clog}"; then
    record_result "axi_directed" "coverage_directed" "PASS" "${clog}"
  else
    record_result "axi_directed" "coverage_directed" "FAIL" "${clog}"
  fi
else
  cp "${AXI_DIR_COV}/compile.log" "${REPORT_DIR}/axi_cov_compile.log"
  record_result "axi_directed" "compile" "FAIL_COMPILE" "${REPORT_DIR}/axi_cov_compile.log"
fi

# 4. Canonical NutShellCacheIpTop + SVA across all 3 SRAM backends
run_vcs_sim "ip_top_sva" "iptop_behavioral" -f ../dv/blocks/nutshell_cache_ip_top/filelist.f
run_vcs_sim "ip_top_sva" "iptop_fpga_bram" +define+SRAM_TECH_FPGA_BRAM \
  sram/SramSpFpgaBram.sv -f ../dv/blocks/nutshell_cache_ip_top/filelist.f
run_vcs_sim "ip_top_sva" "iptop_tsmc28_macro" +define+SRAM_TECH_TSMC28 +define+UNIT_DELAY +notimingchecks +nospecify \
  sram/SramSpTsmc28.sv -f ../dv/blocks/nutshell_cache_ip_top/filelist.f "${TSMC28_4096X64}"

echo "======================================="
echo "V1.4 VCS Regression Summary: PASS=${PASS_COUNT}, FAIL=${FAIL_COUNT}"
echo "Summary CSV: ${SUMMARY_CSV}"
if [[ "${FAIL_COUNT}" -ne 0 ]]; then
  exit 1
fi
