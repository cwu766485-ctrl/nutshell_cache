# Stage 2 (V1.6 Clock-Gated): Bottom-Up Synthesis of MesiL1Array (TSMC 28nm HPC+)
set repo_root [file normalize [file join [file dirname [info script]] ".." ".."]]
set dc_out_dir "/tmp/nutshell_v16_dc_cg"
set rpt_dir    "$repo_root/reports/v1.6/dc_cg"
file mkdir $dc_out_dir $rpt_dir

set_host_options -max_cores 2

set std_db  "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a/tcbn28hpcplusbwp7t40p140ssg0p81v125c.db"
set sram_db "/tmp/nutshell_v15_sram_db/TS1N28HPCPL2SVTB4096X64M4MWBASO_ssg0p81v125c.db"

set_app_var target_library $std_db
set_app_var link_library   [list * $std_db $sram_db]
set_app_var search_path    [list . $repo_root/rtl]

set_svf "$dc_out_dir/l1_array.svf"
define_design_lib WORK_L1 -path "$dc_out_dir/WORK_L1"

analyze -library WORK_L1 -format sverilog -define {SYNTHESIS SRAM_TECH_TSMC28} [list \
  common/CoherenceProtocol.sv \
  sram/SramSpTsmc28.sv \
  sram/SramSpWrapper.sv \
  l1/MesiL1Array.sv]

elaborate MesiL1Array -library WORK_L1 -parameters "SETS=128,WAYS=4,TAG_WIDTH=19"
puts "INFO: Stage 2 CG current_design = [get_object_name [current_design]]"

if {[link] == 0} {
  puts "ERROR: MesiL1Array link failed!"
  exit 1
}

create_clock -name clk -period 2.00 [get_ports clock]
set_ideal_network      [get_ports {clock reset}]
set_dont_touch_network [get_ports {clock reset}]
set_clock_uncertainty -setup 0.12 [get_clocks clk]
set_clock_uncertainty -hold  0.05 [get_clocks clk]
set_clock_transition  0.08 [get_clocks clk]
set non_clk_in [remove_from_collection [all_inputs] [get_ports clock]]
set_input_delay  0.40 -clock clk $non_clk_in
set_output_delay 0.40 -clock clk [all_outputs]
set_max_fanout 32 [current_design]

set_clock_gating_style \
  -sequential_cell latch \
  -positive_edge_logic {integrated} \
  -control_point before \
  -minimum_bitwidth 8 \
  -max_fanout 32

compile_ultra -gate_clock -no_autoungroup

report_qor                    > "$rpt_dir/l1_array_qor.rpt"
report_area -nosplit          > "$rpt_dir/l1_array_area.rpt"
report_clock_gating -nosplit  > "$rpt_dir/l1_array_cg.rpt"
write -format ddc -hierarchy -output "$dc_out_dir/l1_array_mapped.ddc"
set_svf -off

puts "=== STAGE 2 CG (L1 ARRAY) COMPLETE ==="
exit
