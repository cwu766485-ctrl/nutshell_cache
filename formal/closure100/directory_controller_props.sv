// Closure100: DirectoryController structural invariants, all inputs free.
module directory_controller_closure_props (
  input logic clock,
  input logic reset,
  input logic [3:0] state_q,
  input logic [3:0] snoop_resume_q,
  input logic [1:0] pending_targets_q,
  input logic current_target_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // state_q is only assigned DIR_IDLE..DIR_ERROR (0..9): default (line 527) unreachable.
  always @(posedge clock) if (!reset) assert (state_q <= 4'd9);
  // state_q is also loaded from snoop_resume_q (line 504), which is only ever
  // assigned DIR_COMMIT or DIR_START_XFER.
  always @(posedge clock) if (!reset) assert (snoop_resume_q == 4'd5 || snoop_resume_q == 4'd1);
  // Two cores: a Snoop target set is a single core bit (core_bit(owner) or
  // sharers & ~requester), and in DIR_WAIT_SNOOP it is at most the current
  // target. Hence targets_after_current is always empty and the 'more
  // targets remain' arm (DIR_SEND_SNOOP) after a response is unreachable.
  always @(posedge clock) if (!reset) assert (pending_targets_q != 2'b11);
  always @(posedge clock) if (!reset && state_q == 4'd4)
    assert ((pending_targets_q & (current_target_q ? 2'b01 : 2'b10)) == 2'b00);
endmodule

bind DirectoryController directory_controller_closure_props closure_props (.clock(clock), .reset(reset), .state_q(4'(state_q)), .snoop_resume_q(4'(snoop_resume_q)),
  .pending_targets_q(pending_targets_q), .current_target_q(current_target_q));
