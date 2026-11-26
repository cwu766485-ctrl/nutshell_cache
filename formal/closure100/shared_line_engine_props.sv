// Closure100: SharedLineEngine structural invariants, all inputs free.
module shared_line_engine_closure_props (
  input logic clock,
  input logic reset,
  input logic [4:0] engine_state_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // Every assignment to engine_state_q is a named constant 0..15
  // (ENGINE_IDLE..ENGINE_ERROR), so the case default (line 366) is unreachable.
  always @(posedge clock) if (!reset) assert (engine_state_q <= 5'd15);
endmodule

bind SharedLineEngine shared_line_engine_closure_props closure_props (.clock(clock), .reset(reset), .engine_state_q(5'(engine_state_q)));
