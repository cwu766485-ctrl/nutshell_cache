set_fml_appmode FPV
set_app_var fml_mode_on true
set_fml_var fml_max_time 60s

analyze -format sverilog -vcs "-sverilog +define+FORMAL \
  rtl/common/CoherenceProtocol.sv \
  rtl/interconnect/CoherenceRequestArbiterCore.sv \
  scripts/formal_vcf/vcf_harnesses.sv"
elaborate VcfReqArbTop -sva
create_clock clock -period 100
create_reset reset -sense high
sim_run -stable
sim_save_reset
check_fv -block
report_fv -list > reports/v1.4/formal/arbiter_req.rpt
exit
