// Compatibility aggregator for the subsystem scenario sequence.
// Cases are separated by verification scope under this directory.
`include "include/legal/coherence_cases.svh"
`include "include/legal/mshr_cases.svh"
`include "include/legal/replacement_cases.svh"
`include "include/legal/eviction_race_cases.svh"
`include "include/legal/backpressure_cases.svh"
// Each of these blocks becomes one C++ coroutine under Verilator. One block around all
// of them needed over 9 GB to compile, so every file has its own.
`ifndef COHERENCE_NATURAL_ONLY_BUILD
if (!$test$plusargs("natural_only")) begin : cov_directory_cases
`include "include/whitebox/directory_cases.svh"
end
if (!$test$plusargs("natural_only")) begin : cov_internal_interface_cases
`include "include/whitebox/internal_interface_cases.svh"
end
if (!$test$plusargs("natural_only")) begin : cov_illegal_state_cases
`include "include/fault_injection/illegal_state_cases.svh"
end
if (!$test$plusargs("natural_only")) begin : cov_protocol_error_cases
`include "include/fault_injection/protocol_error_cases.svh"
end
if (!$test$plusargs("natural_only")) begin : cov_defensive_branch_cases
`include "include/fault_injection/defensive_branch_cases.svh"
end
if (!$test$plusargs("natural_only")) begin : cov_reset_in_state_cases
`include "include/reset/reset_in_state_cases.svh"
end
`endif
