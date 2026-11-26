// Closure100: MesiL1MissContext structural invariants, all inputs free.
module mesi_l1_miss_context_p0_closure_props (
  input logic clock,
  input logic reset,
  input logic [2:0] cpu_state_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // cpu_state_q is only assigned CPU_IDLE..CPU_ERROR (0..6): default (line 245) unreachable.
  always @(posedge clock) if (!reset) assert (cpu_state_q <= 3'd6);
endmodule

bind MesiL1MissContext mesi_l1_miss_context_p0_closure_props closure_props (.clock(clock), .reset(reset), .cpu_state_q(3'(cpu_state_q)));
