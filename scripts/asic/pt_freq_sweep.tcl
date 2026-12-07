# Synopsys PrimeTime (V-2023.12-SP2) 5-Corner x 4-Frequency Sweep for NutShellCacheIpTop
# Also refreshes official 250 MHz (4.00 ns) signoff reports under reports/v1.5/sta/
set repo_root [file normalize [file join [pwd] ".."]]
set dc_out_dir "/tmp/nutshell_v15_dc"
set sram_db_dir "/tmp/nutshell_v15_sram_db"
set std_dir "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a"
set sweep_dir "/tmp/nutshell_v15_sta/sweep"
set rpt_dir "$repo_root/reports/v1.5/sta"
file mkdir $sweep_dir
file mkdir $rpt_dir

set corners {
  ssg0p81v125c
  ssg0p81vm40c
  tt0p9v25c
  ffg0p99v0c
  ffg0p99v125c
}

foreach c $corners {
  puts "=== PrimeTime Sweep Corner: $c ==="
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

  # Official 250 MHz (4.00 ns) full update & signoff report export
  puts "--- Corner $c | CLK_PERIOD = 4.00 ns (full) ---"
  set CLK_PERIOD 4.00
  source "$repo_root/constraints/nutshell_cache_ip.sdc"
  update_timing -full

  report_qor                                                                     > "$sweep_dir/${c}_p4.00_qor.rpt"
  report_qor                                                                     > "$rpt_dir/${c}_qor.rpt"
  report_timing -delay_type max -max_paths 15 -slack_lesser_than 100.0 -nosplit > "$rpt_dir/${c}_timing_max.rpt"
  report_timing -delay_type min -max_paths 15 -nosplit                           > "$rpt_dir/${c}_timing_min.rpt"
  check_timing                                                                   > "$rpt_dir/${c}_check_timing.rpt"
  report_constraint -all_violators -nosplit                                      > "$rpt_dir/${c}_all_violators.rpt"

  # Incremental frequency sweep across 200 / 277.8 / 333.3 MHz
  set non_clk_inputs [remove_from_collection [all_inputs] [get_ports clk]]
  foreach p {5.00 3.60 3.00} {
    puts "--- Corner $c | CLK_PERIOD = ${p} ns (incremental) ---"
    set io_delay [expr {0.20 * $p}]
    create_clock -name clk -period $p [get_ports clk]
    set_clock_uncertainty -setup 0.12 [get_clocks clk]
    set_clock_uncertainty -hold  0.05 [get_clocks clk]
    set_clock_transition  0.08 [get_clocks clk]
    set_input_delay  $io_delay -clock clk $non_clk_inputs
    set_output_delay $io_delay -clock clk [all_outputs]
    update_timing
    report_qor > "$sweep_dir/${c}_p${p}_qor.rpt"
  }
}

puts "=== PRIMETIME FREQUENCY SWEEP COMPLETE ==="
exit
