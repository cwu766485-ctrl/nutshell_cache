# Stage 3: Top-Level Integration & Control Synthesis of NutShellCacheIpTop (TSMC 28nm HPC+)
set repo_root [file normalize [file join [pwd] ".."]]
set dc_out_dir "/tmp/nutshell_v15_dc"
set rpt_dir    "$repo_root/reports/v1.5/dc"
file mkdir $dc_out_dir
file mkdir $rpt_dir

set_host_options -max_cores 2

set std_db  "/home/ray/pdk/TSMC28/standard_cell_rvt/TSMCHOME/digital/Front_End/timing_power_noise/NLDM/tcbn28hpcplusbwp7t40p140_180a/tcbn28hpcplusbwp7t40p140ssg0p81v125c.db"
set sram_db "/tmp/nutshell_v15_sram_db/TS1N28HPCPL2SVTB4096X64M4MWBASO_ssg0p81v125c.db"

set_app_var target_library $std_db
set_app_var link_library   [list * $std_db $sram_db]
set_app_var search_path    [list . $repo_root/rtl]

set_svf "$dc_out_dir/NutShellCacheIpTop.svf"

set rtl_files {}
foreach fl [list "$repo_root/rtl/sram/sram_tsmc28.f" "$repo_root/rtl/NutShellCacheIp.files.f"] {
  set fp [open $fl r]
  while {[gets $fp line] >= 0} {
    set line [string trim $line]
    if {$line ne "" && ![string match "#*" $line]} {
      lappend rtl_files $line
    }
  }
  close $fp
}

define_design_lib WORK -path "$dc_out_dir/WORK"
analyze -format sverilog -define {SYNTHESIS SRAM_TECH_TSMC28} $rtl_files
elaborate NutShellCacheIpTop

# Swap in pre-synthesized bottom-up array DDCs
set l2m_target [lindex [get_object_name [get_designs L2MetaWayArray*]] 0]
set l1_target  [lindex [get_object_name [get_designs MesiL1Array*]] 0]
puts "INFO: Top elaborated L2MetaWayArray as: $l2m_target"
puts "INFO: Top elaborated MesiL1Array as:    $l1_target"
remove_design -hierarchy $l2m_target
remove_design -hierarchy $l1_target
set stale_bw1 [get_designs -quiet {*BYTE_WRITE1*}]
if {[sizeof_collection $stale_bw1] > 0} {
  remove_design $stale_bw1
}
read_ddc "$dc_out_dir/l2_meta_way_mapped.ddc"
set l2m_loaded [lindex [get_object_name [get_designs L2MetaWayArray*]] 0]
if {$l2m_loaded ne $l2m_target} {
  rename_design $l2m_loaded $l2m_target
}
read_ddc "$dc_out_dir/l1_array_mapped.ddc"
set l1_loaded [lindex [get_object_name [get_designs MesiL1Array*]] 0]
if {$l1_loaded ne $l1_target} {
  rename_design $l1_loaded $l1_target
}

current_design NutShellCacheIpTop
if {[link] == 0} {
  puts "ERROR: Top-level link failed!"
  exit 1
}

set_dont_touch [get_designs [list $l2m_target $l1_target]]

check_design > "$rpt_dir/check_design_pre.rpt"

# Apply top-level SDC timing constraints
set CLK_PERIOD 3.00
source "$repo_root/constraints/nutshell_cache_ip.sdc"

# Synthesize all control, coherence, cluster, directory, MSHR, AXI4, APB3 & MMIO logic
compile_ultra -no_autoungroup

remove_attribute [get_designs [list $l2m_target $l1_target]] dont_touch

# Export reports
report_qor                                   > "$rpt_dir/qor.rpt"
report_area -hierarchy -nosplit              > "$rpt_dir/area_hier.rpt"
report_area -nosplit                         > "$rpt_dir/area.rpt"
report_timing -delay_type max -max_paths 20 -nosplit > "$rpt_dir/timing_max.rpt"
report_timing -delay_type min -max_paths 10 -nosplit > "$rpt_dir/timing_min.rpt"
report_power -hierarchy -nosplit             > "$rpt_dir/power.rpt"
report_reference -nosplit                    > "$rpt_dir/reference.rpt"
check_design                                 > "$rpt_dir/check_design_post.rpt"
check_timing                                 > "$rpt_dir/check_timing.rpt"

# Export netlist, DDC & SDC outside git repo (NDA-safe)
change_names -rules verilog -hierarchy
write -format verilog -hierarchy -output "$dc_out_dir/NutShellCacheIpTop_mapped.v"
write -format ddc     -hierarchy -output "$dc_out_dir/NutShellCacheIpTop_mapped.ddc"
write_sdc -nosplit                       "$dc_out_dir/NutShellCacheIpTop_mapped.sdc"
set_svf -off

puts "=== STAGE 3 (TOP SYNTHESIS) COMPLETE ==="
exit
