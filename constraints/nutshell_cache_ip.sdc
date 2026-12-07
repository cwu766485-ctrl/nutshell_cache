# SDC Timing Constraints for NutShellCacheIpTop (TSMC 28nm HPC+, V1.5)
# Target frequency: DC synthesis 333.3 MHz (3.00 ns); 5-corner PT signoff overridable via CLK_PERIOD (e.g. 4.00 ns / 250 MHz)

if {![info exists CLK_PERIOD]} {
  set CLK_PERIOD 3.00
}

set IO_DELAY [expr {0.20 * $CLK_PERIOD}]

create_clock -name clk -period $CLK_PERIOD [get_ports clk]

set is_pt [expr {[info exists ::synopsys_program_name] && $::synopsys_program_name eq "pt_shell"}]

set_ideal_network     [get_ports {clk rst_n}]
if {!$is_pt} {
  set_dont_touch_network [get_ports {clk rst_n}]
}

set reset_nets [get_nets -quiet {reset_sync u_subsystem/reset}]
if {[sizeof_collection $reset_nets] > 0} {
  if {!$is_pt} {
    set_ideal_network      $reset_nets
    set_dont_touch_network $reset_nets
  } else {
    set_ideal_network -no_propagate $reset_nets
  }
}

set_clock_uncertainty -setup 0.12 [get_clocks clk]
set_clock_uncertainty -hold  0.05 [get_clocks clk]
set_clock_transition  0.08 [get_clocks clk]

set non_clk_inputs [remove_from_collection [all_inputs] [get_ports clk]]
set_input_delay  $IO_DELAY -clock clk $non_clk_inputs
set_output_delay $IO_DELAY -clock clk [all_outputs]

set_input_transition 0.10 $non_clk_inputs
set_load 0.05 [all_outputs]

set_max_fanout 32 [current_design]
set_max_transition 0.25 [current_design]
