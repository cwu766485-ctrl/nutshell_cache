// Closure100: MesiL1MissContext structural invariants, all inputs free.
module mesi_l1_miss_context_p1_closure_props (
  input logic clock,
  input logic reset,
  input logic [2:0] cpu_state_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  always @(posedge clock) if (!reset) assert (cpu_state_q <= 3'd6);
endmodule

bind MesiL1MissContext mesi_l1_miss_context_p1_closure_props closure_props (.clock(clock), .reset(reset), .cpu_state_q(3'(cpu_state_q)));
