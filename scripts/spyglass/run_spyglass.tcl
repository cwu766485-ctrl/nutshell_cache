# Synopsys SpyGlass V-2023.12-SP1 Lint / CDC / RDC Runner for NutShell Cache IP V1.4
set repo_root [file normalize [file join [pwd] ".."]]
set gw_root "$env(SPYGLASS_HOME)/GuideWare/2023.12/block/rtl_handoff"
set rpt_dir "$repo_root/reports/v1.4/spyglass"
file mkdir $rpt_dir

# Reuse a single project for NutShellCacheIpTop so SpyGlass synthesizes the
# L1/L2 metadata arrays once across all 5 Lint/CDC/RDC goals.
new_project "$repo_root/.sg_proj_ip" -force
set_option enableSV yes
set_option language_mode mixed
set_option top NutShellCacheIpTop
set_option define {SYNTHESIS}
set_option stop {SramSpWrapper}
set_option mthresh 131072
set_option allow_module_override yes

read_file -type sourcelist "$repo_root/rtl/sram/sram_behavioral.f"
read_file -type sourcelist "$repo_root/rtl/NutShellCacheIp.files.f"
read_file -type sgdc "$repo_root/scripts/spyglass/nutshell_cache_ip.sgdc"
read_file -type awl  "$repo_root/scripts/spyglass/nutshell_cache_ip.awl"

current_methodology $gw_root

foreach {goal_rel rpt_name} {
  "lint/lint_rtl"             "lint_rtl"
  "cdc/cdc_setup_check"       "cdc_setup_check"
  "cdc/cdc_verify_struct"     "cdc_verify_struct"
  "cdc/clock_reset_integrity" "clock_reset_integrity"
  "rdc/rdc_verify_struct"     "rdc_verify_struct"
} {
  current_goal $goal_rel -top NutShellCacheIpTop
  run_goal
  write_report moresimple > "$rpt_dir/${rpt_name}_moresimple.rpt"
  write_report summary    > "$rpt_dir/${rpt_name}_summary.rpt"
}
close_project -force

# Dedicated lint pass on the SRAM wrapper & backends (Behavioral + FPGA BRAM)
new_project "$repo_root/.sg_proj_sram_lint" -force
set_option enableSV yes
set_option language_mode mixed
set_option top SramSpWrapper
set_option param {SramSpWrapper.DEPTH=16}

read_file -type verilog "$repo_root/rtl/sram/SramSpBehavioral.sv"
read_file -type verilog "$repo_root/rtl/sram/SramSpFpgaBram.sv"
read_file -type verilog "$repo_root/rtl/sram/SramSpWrapper.sv"

current_methodology $gw_root
current_goal lint/lint_rtl -top SramSpWrapper
run_goal
write_report moresimple > "$rpt_dir/sram_wrapper_lint_moresimple.rpt"
write_report summary    > "$rpt_dir/sram_wrapper_lint_summary.rpt"
close_project -force

exit
