// Closure100: MesiL1SnoopEngine structural invariants, all inputs free.
module mesi_l1_snoop_engine_closure_props (
  input logic clock,
  input logic reset,
  input logic [2:0] snoop_state_q,
  input logic snoop_state_change_q
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // snoop_state_q is only assigned SNP_IDLE..SNP_ERROR (0..5): default (line 200) unreachable.
  always @(posedge clock) if (!reset) assert (snoop_state_q <= 3'd5);
  // READ_LINE is entered only with state_change_q=1 and SEND_DATA only from READ_LINE on a
  // hit (which keeps it); so at the last data beat state_change_q=1 and the else at line 175
  // is unreachable.
  always @(posedge clock) if (!reset && (snoop_state_q == 3'd2 || snoop_state_q == 3'd3))
    assert (snoop_state_change_q);
endmodule

bind MesiL1SnoopEngine mesi_l1_snoop_engine_closure_props closure_props (.clock(clock), .reset(reset), .snoop_state_q(3'(snoop_state_q)), .snoop_state_change_q(snoop_state_change_q));
