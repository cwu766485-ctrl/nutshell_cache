# Formality LEC Stage 3: NutShellCacheIpTop (Compositional Top-Level LEC)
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

set_svf [list "$dc_dir/l1_array.svf" "$dc_dir/NutShellCacheIpTop.svf"]

read_db $std_db
read_db $sram_db

# Reference design (Golden RTL)
set rtl_files {}
foreach fl [list "$repo_root/rtl/sram/sram_tsmc28.f" "$repo_root/rtl/NutShellCacheIp.files.f"] {
  set fp [open $fl r]
  while {[gets $fp line] >= 0} {
    set line [string trim $line]
    if {$line ne "" && ![string match "#*" $line]} {
      lappend rtl_files "$repo_root/rtl/$line"
    }
  }
  close $fp
}

read_sverilog -r -define {SYNTHESIS SRAM_TECH_TSMC28} $rtl_files
set_top r:/WORK/NutShellCacheIpTop

# Implementation design (Mapped netlist)
read_verilog -i "$dc_dir/NutShellCacheIpTop_mapped.v"
set_top i:/WORK/NutShellCacheIpTop

# Black-box the already-proven Stage 1 L2MetaWayArray (8x) for compositional verification
set_black_box r:/WORK/L2MetaWayArray_SETS512_TAG_WIDTH17
set_black_box i:/WORK/L2MetaWayArray_SETS512_TAG_WIDTH17

match
report_black_boxes                       > "$rpt_dir/top_black_boxes.rpt"
report_unmatched_points                  > "$rpt_dir/top_unmatched.rpt"

set vres [verify]
report_status                            > "$rpt_dir/top_status.rpt"
report_failing_points                    > "$rpt_dir/top_failing.rpt"
report_aborted_points                    > "$rpt_dir/top_aborted.rpt"

if {!$vres} {
  analyze_points -all                    > "$rpt_dir/top_analyze.rpt"
  puts "ERROR: Formality LEC FAILED for NutShellCacheIpTop!"
  exit 1
}
puts "=== FORMALITY STAGE 3 (NutShellCacheIpTop) SUCCEEDED ==="
exit
