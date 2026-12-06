set_fml_appmode FPV
set_app_var fml_mode_on true
set_fml_var fml_max_time 180s

analyze -format sverilog -vcs "-sverilog +define+FORMAL \
  -F rtl/Coherence.files.f \
  dv/sva/coherence_invariants_sva.sv \
  scripts/formal_vcf/vcf_harnesses.sv"
elaborate VcfSubsystemTop -sva
create_clock clock -period 100
create_reset reset -sense high
sim_run -stable
sim_save_reset
check_fv -block
report_fv -list > reports/v1.4/formal/subsystem_swmr.rpt
exit
