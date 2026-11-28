// Closure100: in REPLACE_CHECK the primary MSHR entry is always valid and
// active (a replacement is only started for a coherence miss, which always
// allocates entry 0). All cluster inputs free; MesiL1Array cut.
module cluster_replace_check_props (
  input logic clock, input logic reset,
  input logic [3:0] replace_state_q [0:1],
  input logic mshr0_valid [0:1], input logic mshr0_active [0:1]
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  always @(posedge clock) if (!reset && !init_q) begin
    assert (replace_state_q[0] != 4'd1 || (mshr0_valid[0] && mshr0_active[0]));
    assert (replace_state_q[1] != 4'd1 || (mshr0_valid[1] && mshr0_active[1]));
  end
endmodule
bind DualL1MesiCluster cluster_replace_check_props replace_check_props (
  .clock(clock), .reset(reset),
  .replace_state_q('{4'(cores[0].replace_state_q), 4'(cores[1].replace_state_q)}),
  .mshr0_valid('{cores[0].l1_mshr_valid_q[0], cores[1].l1_mshr_valid_q[0]}),
  .mshr0_active('{cores[0].l1_mshr_active_q[0], cores[1].l1_mshr_active_q[0]}));
