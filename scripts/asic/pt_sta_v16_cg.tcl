# Synopsys PrimeTime (V-2023.12-SP2) Multi-Corner STA Signoff Script for V1.6 Clock-Gated Netlist
set repo_root [file normalize [file join [file dirname [info script]] ".." ".."]]
set dc_out_dir "/tmp/nutshell_v16_dc_cg"
set sram_db_dir "/tmp/nutshell_v15_sram_db"
set std_dir "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a"
set rpt_dir "$repo_root/reports/v1.6/sta_cg"
file mkdir $rpt_dir

set sta_clk_period 4.00
if {[info exists ::env(STA_CLK_PERIOD)] && $::env(STA_CLK_PERIOD) ne ""} {
  set sta_clk_period $::env(STA_CLK_PERIOD)
}
puts "=== PrimeTime V1.6 CG Signoff Target: CLK_PERIOD = ${sta_clk_period} ns ==="

set corners {
  ssg0p81v125c
  ssg0p81vm40c
  tt0p9v25c
  ffg0p99v0c
  ffg0p99v125c
}

foreach c $corners {
  puts "=== PrimeTime STA Corner: $c ==="
  if {[sizeof_collection [get_designs -quiet *]] > 0} {
    remove_design -all
  }
  set std_db  "${std_dir}/tcbn28hpcplusbwp7t40p140${c}.db"
  set sram_db "${sram_db_dir}/TS1N28HPCPL2SVTB4096X64M4MWBASO_${c}.db"

  set_app_var target_library $std_db
  set_app_var link_library   [list * $std_db $sram_db]

  read_verilog "$dc_out_dir/NutShellCacheIpTop_mapped.v"
  current_design NutShellCacheIpTop
  link_design NutShellCacheIpTop

  set CLK_PERIOD $sta_clk_period
  source "$repo_root/constraints/nutshell_cache_ip.sdc"
  update_timing -full

  report_qor                                              > "$rpt_dir/${c}_qor.rpt"
  report_timing -delay_type max -max_paths 15 -slack_lesser_than 100.0 -nosplit > "$rpt_dir/${c}_timing_max.rpt"
  report_timing -delay_type min -max_paths 15 -nosplit    > "$rpt_dir/${c}_timing_min.rpt"
  check_timing                                            > "$rpt_dir/${c}_check_timing.rpt"
  report_constraint -all_violators -nosplit               > "$rpt_dir/${c}_all_violators.rpt"
}

puts "=== V1.6 CG PRIMETIME MULTI-CORNER STA COMPLETE ==="
exit
