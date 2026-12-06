set_fml_appmode FPV
set_app_var fml_mode_on true
set_fml_var fml_max_time 120s

analyze -format sverilog -vcs "-sverilog +define+FORMAL \
  rtl/common/CoherenceProtocol.sv \
  rtl/bus/axi/LineMemoryAxi4Adapter.sv \
  dv/sva/protocol_sva.sv \
  scripts/formal_vcf/vcf_harnesses.sv"
elaborate VcfAxi4Top -sva
create_clock clock -period 100
create_reset reset -sense high
sim_run -stable
sim_save_reset
check_fv -block
report_fv -list > reports/v1.4/formal/axi4_adapter.rpt
exit
