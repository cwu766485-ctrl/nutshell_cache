# Formality LEC Stage 2: MesiL1Array (TSMC 28nm HPC+, with SRAM Black Box)
set repo_root [file normalize [file join [file dirname [info script]] ".." ".."]]
set dc_dir  "/tmp/nutshell_v15_dc"
set fm_out  "/tmp/nutshell_v16_lec"
set rpt_dir "$repo_root/reports/v1.6/lec"
if {[info exists ::env(FM_DC_DIR)] && $::env(FM_DC_DIR) ne ""} { set dc_dir $::env(FM_DC_DIR) }
if {[info exists ::env(FM_OUT_DIR)] && $::env(FM_OUT_DIR) ne ""} { set fm_out $::env(FM_OUT_DIR) }
if {[info exists ::env(FM_RPT_DIR)] && $::env(FM_RPT_DIR) ne ""} { set rpt_dir $::env(FM_RPT_DIR) }
file mkdir $fm_out $rpt_dir

set std_db  "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a/tcbn28hpcplusbwp7t40p140ssg0p81v125c.db"
set sram_db "/tmp/nutshell_v15_sram_db/TS1N28HPCPL2SVTB4096X64M4MWBASO_ssg0p81v125c.db"

set_app_var synopsys_auto_setup true
set_app_var verification_clock_gate_hold_mode low

set_svf "$dc_dir/l1_array.svf"

# Read technology & SRAM libraries (shared across r and i)
read_db $std_db
read_db $sram_db

# Reference design (Golden RTL)
read_sverilog -r -define {SYNTHESIS SRAM_TECH_TSMC28} [list \
  "$repo_root/rtl/common/CoherenceProtocol.sv" \
  "$repo_root/rtl/sram/SramSpTsmc28.sv" \
  "$repo_root/rtl/sram/SramSpWrapper.sv" \
  "$repo_root/rtl/l1/MesiL1Array.sv"]
set_top r:/WORK/MesiL1Array -parameter {SETS = 128, WAYS = 4, TAG_WIDTH = 19}

# Implementation design (Mapped netlist)
read_verilog -i "$dc_dir/NutShellCacheIpTop_mapped.v"
set_top i:/WORK/MesiL1Array_SETS128_WAYS4_TAG_WIDTH19

match
report_black_boxes                       > "$rpt_dir/l1_array_black_boxes.rpt"
report_unmatched_points                  > "$rpt_dir/l1_array_unmatched.rpt"

set vres [verify]
report_status                            > "$rpt_dir/l1_array_status.rpt"
report_failing_points                    > "$rpt_dir/l1_array_failing.rpt"
report_aborted_points                    > "$rpt_dir/l1_array_aborted.rpt"

if {!$vres} {
  puts "ERROR: Formality LEC FAILED for MesiL1Array!"
  exit 1
}
puts "=== FORMALITY STAGE 2 (MesiL1Array) SUCCEEDED ==="
exit
