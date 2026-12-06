#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
REPORT_DIR="${ROOT_DIR}/reports/v1.4/formal"
mkdir -p "${REPORT_DIR}"

export VC_STATIC_HOME="${VC_FORMAL_HOME:-/opt/Synopsys/vc_formal/V-2023.12-SP2}"

cd "${ROOT_DIR}"

for target in arbiter_req arbiter_snoop apb_csr axi4_adapter subsystem_swmr; do
  echo "=== VC Formal: ${target} ==="
  rm -rf "/tmp/vcf_work_${target}"
  mkdir -p "/tmp/vcf_work_${target}"
  (cd "${ROOT_DIR}" && vc_static_shell -batch \
    -f "scripts/formal_vcf/${target}.tcl" < /dev/null > "${REPORT_DIR}/${target}_vc.log" 2>&1) || true
  if [[ -f "${REPORT_DIR}/${target}.rpt" ]]; then
    echo "--- ${target}.rpt ---"
    grep -E "proven|falsified|inconclusive|vacuous|covered|Property Summary|Total" "${REPORT_DIR}/${target}.rpt" | head -n 30 || cat "${REPORT_DIR}/${target}.rpt" | head -n 30
  else
    echo "[WARN] ${target}.rpt not generated; check ${REPORT_DIR}/${target}_vc.log"
    tail -n 20 "${REPORT_DIR}/${target}_vc.log"
  fi
done
