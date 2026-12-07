#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
STA_OUT="/tmp/nutshell_v15_sta"
SWEEP_DIR="$STA_OUT/sweep"
RPT_DIR="$ROOT_DIR/reports/v1.5/sta"
CSV_OUT="$RPT_DIR/frequency_sweep.csv"
mkdir -p "$SWEEP_DIR" "$RPT_DIR"

export PATH="/opt/Synopsys/prime/V-2023.12-SP2/bin:$PATH"

cd "$ROOT_DIR/rtl"
pt_shell -f "$ROOT_DIR/scripts/asic/pt_freq_sweep.tcl" < /dev/null > "$STA_OUT/pt_freq_sweep.log" 2>&1

{
  echo "corner,period_ns,freq_mhz,setup_crit_len_ns,setup_wns_ns,setup_tns_ns,setup_viol_paths,hold_wns_ns,hold_tns_ns,hold_viol_paths,setup_status"
  for c in ssg0p81v125c ssg0p81vm40c tt0p9v25c ffg0p99v0c ffg0p99v125c; do
    for p in 5.00 4.00 3.60 3.00; do
      f="$SWEEP_DIR/${c}_p${p}_qor.rpt"
      awk -v corner="$c" -v period="$p" '
        /max_delay\/setup/ { mode = "setup"; next }
        /min_delay\/hold/  { mode = "hold";  next }
        /Critical Path Length:/ {
          if (mode == "setup") scrit = $NF
        }
        /Critical Path Slack:/ {
          if (mode == "setup") swns = $NF
          else if (mode == "hold") hwns = $NF
        }
        /Total Negative Slack:/ {
          if (mode == "setup") stns = $NF
          else if (mode == "hold") htns = $NF
        }
        /No\. of Violating Paths:/ {
          if (mode == "setup") sviol = $NF
          else if (mode == "hold") hviol = $NF
        }
        END {
          freq = sprintf("%.1f", 1000.0 / (period + 0.0))
          status = ((swns + 0.0) >= 0.0 && (sviol + 0) == 0) ? "PASS" : "VIOLATED"
          printf "%s,%s,%s,%s,%s,%s,%s,%s,%s,%s,%s\n", corner, period, freq, scrit, swns, stns, sviol, hwns, htns, hviol, status
        }
      ' "$f"
    done
  done
} > "$CSV_OUT"

echo "=== PrimeTime 5-Corner x 4-Frequency Sweep ($CSV_OUT) ==="
cat "$CSV_OUT"
