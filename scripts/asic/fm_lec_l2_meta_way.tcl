# Formality LEC Stage 1: L2MetaWayArray (TSMC 28nm HPC+)
set repo_root [file normalize [file join [file dirname [info script]] ".." ".."]]
set dc_dir  "/tmp/nutshell_v15_dc"
set fm_out  "/tmp/nutshell_v16_lec"
set rpt_dir "$repo_root/reports/v1.6/lec"
if {[info exists ::env(FM_DC_DIR)] && $::env(FM_DC_DIR) ne ""} { set dc_dir $::env(FM_DC_DIR) }
if {[info exists ::env(FM_OUT_DIR)] && $::env(FM_OUT_DIR) ne ""} { set fm_out $::env(FM_OUT_DIR) }
if {[info exists ::env(FM_RPT_DIR)] && $::env(FM_RPT_DIR) ne ""} { set rpt_dir $::env(FM_RPT_DIR) }
file mkdir $fm_out $rpt_dir

set std_db "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a/tcbn28hpcplusbwp7t40p140ssg0p81v125c.db"

set_app_var synopsys_auto_setup true
set_app_var hdlin_interface_only "false"
set_app_var verification_clock_gate_hold_mode low

set_svf "$dc_dir/l2_meta_way.svf"

# Reference design (Golden RTL)
read_sverilog -r -define {SYNTHESIS SRAM_TECH_TSMC28} [list \
  "$repo_root/rtl/common/CoherenceProtocol.sv" \
  "$repo_root/rtl/l2/L2MetaWayArray.sv"]
set_top r:/WORK/L2MetaWayArray -parameter {SETS = 512, TAG_WIDTH = 17}

# Implementation design (Mapped netlist)
read_db $std_db
read_verilog -i "$dc_dir/NutShellCacheIpTop_mapped.v"
set_top i:/WORK/L2MetaWayArray_SETS512_TAG_WIDTH17

match
report_matched_points   -status unread   > "$rpt_dir/l2_meta_way_unread.rpt"
report_unmatched_points                  > "$rpt_dir/l2_meta_way_unmatched.rpt"

set vres [verify]
report_status                            > "$rpt_dir/l2_meta_way_status.rpt"
report_failing_points                    > "$rpt_dir/l2_meta_way_failing.rpt"
report_aborted_points                    > "$rpt_dir/l2_meta_way_aborted.rpt"

if {!$vres} {
  puts "ERROR: Formality LEC FAILED for L2MetaWayArray!"
  exit 1
}
puts "=== FORMALITY STAGE 1 (L2MetaWayArray) SUCCEEDED ==="
exit
