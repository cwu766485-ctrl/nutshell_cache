// Closure100: DirectoryController structural invariants, all inputs free.
module directory_controller_closure_props (
  input logic clock,
  input logic reset,
  input logic [3:0] state_q,
  input logic [3:0] snoop_resume_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // state_q is only assigned DIR_IDLE..DIR_ERROR (0..9): default (line 527) unreachable.
  always @(posedge clock) if (!reset) assert (state_q <= 4'd9);
  // state_q is also loaded from snoop_resume_q (line 504), which is only ever
  // assigned DIR_COMMIT or DIR_START_XFER.
  always @(posedge clock) if (!reset) assert (snoop_resume_q == 4'd5 || snoop_resume_q == 4'd1);
endmodule

bind DirectoryController directory_controller_closure_props closure_props (.clock(clock), .reset(reset), .state_q(4'(state_q)), .snoop_resume_q(4'(snoop_resume_q)));
