set_fml_appmode FPV
set_app_var fml_mode_on true
set_fml_var fml_max_time 60s

analyze -format sverilog -vcs "-sverilog +define+FORMAL \
  rtl/common/CoherenceProtocol.sv \
  rtl/bus/apb/CachePerformanceCsr.sv \
  dv/sva/protocol_sva.sv \
  scripts/formal_vcf/vcf_harnesses.sv"
elaborate VcfApbCsrTop -sva
create_clock clock -period 100
create_reset reset -sense high
sim_run -stable
sim_save_reset
check_fv -block
report_fv -list > reports/v1.4/formal/apb_csr.rpt
exit
