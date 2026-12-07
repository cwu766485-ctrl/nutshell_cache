# Stage 1: Bottom-Up Synthesis of ONE L2MetaWayArray slice (TSMC 28nm HPC+)
# Compiled once (~12.3k FFs) and linked 8x inside SharedL2DirectoryArray.
set repo_root [file normalize [file join [pwd] ".."]]
set dc_out_dir "/tmp/nutshell_v15_dc"
set rpt_dir    "$repo_root/reports/v1.5/dc"
file mkdir $dc_out_dir
file mkdir $rpt_dir

set_host_options -max_cores 1

set std_db  "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a/tcbn28hpcplusbwp7t40p140ssg0p81v125c.db"
set sram_db "/tmp/nutshell_v15_sram_db/TS1N28HPCPL2SVTB4096X64M4MWBASO_ssg0p81v125c.db"

set_app_var target_library $std_db
set_app_var link_library   [list * $std_db $sram_db]
set_app_var search_path    [list . $repo_root/rtl]

set_svf "$dc_out_dir/l2_meta_way.svf"
define_design_lib WORK_L2M -path "$dc_out_dir/WORK_L2M"

analyze -library WORK_L2M -format sverilog -define {SYNTHESIS SRAM_TECH_TSMC28} [list \
  common/CoherenceProtocol.sv \
  l2/L2MetaWayArray.sv]

elaborate L2MetaWayArray -library WORK_L2M -parameters "SETS=512,TAG_WIDTH=17"
puts "INFO: Stage 1 current_design = [get_object_name [current_design]]"

if {[link] == 0} {
  puts "ERROR: L2MetaWayArray link failed!"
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

compile_ultra -no_autoungroup

report_qor            > "$rpt_dir/l2_meta_way_qor.rpt"
report_area -nosplit  > "$rpt_dir/l2_meta_way_area.rpt"
write -format ddc -hierarchy -output "$dc_out_dir/l2_meta_way_mapped.ddc"
set_svf -off

puts "=== STAGE 1 (L2 META WAY) COMPLETE ==="
exit
