# Synopsys PrimeTime PX (V-2023.12-SP2) Averaged Power Analysis Script
set repo_root [file normalize [file join [file dirname [info script]] ".." ".."]]

set netlist_path "/tmp/nutshell_v15_dc/NutShellCacheIpTop_mapped.v"
set saif_dir     "/tmp/nutshell_v16_saif/baseline"
set rpt_dir      "$repo_root/reports/v1.6/power"
set corner       "tt0p9v25c"
set clk_period   4.00
set workloads    {idle l1_read_hit l1_write_hit l1_miss_l2_hit dram_refill dirty_writeback mesi_ping_pong mixed_random}

if {[info exists ::env(PX_NETLIST)]    && $::env(PX_NETLIST) ne ""}    { set netlist_path $::env(PX_NETLIST) }
if {[info exists ::env(PX_SAIF_DIR)]   && $::env(PX_SAIF_DIR) ne ""}   { set saif_dir     $::env(PX_SAIF_DIR) }
if {[info exists ::env(PX_RPT_DIR)]    && $::env(PX_RPT_DIR) ne ""}    { set rpt_dir      $::env(PX_RPT_DIR) }
if {[info exists ::env(PX_CORNER)]     && $::env(PX_CORNER) ne ""}     { set corner       $::env(PX_CORNER) }
if {[info exists ::env(PX_CLK_PERIOD)] && $::env(PX_CLK_PERIOD) ne ""} { set clk_period   $::env(PX_CLK_PERIOD) }
if {[info exists ::env(PX_WORKLOADS)]  && $::env(PX_WORKLOADS) ne ""}  { set workloads    [split $::env(PX_WORKLOADS) " "] }

file mkdir $rpt_dir

set std_dir     "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a"
set sram_db_dir "/tmp/nutshell_v15_sram_db"
set std_db      "${std_dir}/tcbn28hpcplusbwp7t40p140${corner}.db"
set sram_db     "${sram_db_dir}/TS1N28HPCPL2SVTB4096X64M4MWBASO_${corner}.db"

set_app_var power_enable_analysis true
set_app_var power_analysis_mode averaged
set_app_var target_library $std_db
set_app_var link_library   [list * $std_db $sram_db]

read_verilog $netlist_path
current_design NutShellCacheIpTop
link_design NutShellCacheIpTop

set CLK_PERIOD $clk_period
source "$repo_root/constraints/nutshell_cache_ip.sdc"
update_timing -full

foreach wl $workloads {
  set saif_file "$saif_dir/${wl}.saif"
  if {![file exists $saif_file]} {
    puts "ERROR: Missing SAIF file: $saif_file"
    exit 1
  }
  puts "=== PrimeTime PX: corner=$corner workload=$wl ==="
  reset_switching_activity
  read_saif $saif_file -strip_path "V16PowerWorkload_tb/dut"
  report_switching_activity > "$rpt_dir/${corner}_${wl}_saif_audit.rpt"
  update_power
  report_power -nosplit > "$rpt_dir/${corner}_${wl}_power.rpt"
  report_power -hierarchy -nosplit > "$rpt_dir/${corner}_${wl}_power_hier.rpt"
  catch {report_clock_gate_savings > "$rpt_dir/${corner}_${wl}_cg_savings.rpt"}
}

puts "=== PRIMETIME PX COMPLETE (corner=$corner) ==="
exit
