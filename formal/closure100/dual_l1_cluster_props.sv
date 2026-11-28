// Closure100: DualL1MesiCluster MSHR capture invariant. All cluster inputs
// are free and every MesiL1Array instance is a cutpoint (free outputs), so
// the result holds for any array behaviour.
module dual_l1_cluster_closure_props (
  input logic clock,
  input logic reset,
  input logic [7:0] hit_write_s_ok
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  // An MSHR entry marked as a hit is always an S-state store (Upgrade): only
  // l1_mshr_needs_coherence = !hit || (write && S) requests are captured.
  // The secondary miss context takes entry 1 as its request, so its read-hit,
  // M-write-hit and E-write-hit arms (MesiL1MissContext.sv lines 155-166) are
  // unreachable in that instance.
  always @(posedge clock) if (!reset && !init_q) assert (&hit_write_s_ok);
endmodule

bind DualL1MesiCluster dual_l1_cluster_closure_props closure_props (
  .clock(clock), .reset(reset),
  .hit_write_s_ok({
    (!cores[0].l1_mshr_hit_q[0] || (cores[0].l1_mshr_write_q[0] && cores[0].l1_mshr_state_q[0] == coherence_protocol_pkg::MESI_S)),
    (!cores[0].l1_mshr_hit_q[1] || (cores[0].l1_mshr_write_q[1] && cores[0].l1_mshr_state_q[1] == coherence_protocol_pkg::MESI_S)),
    (!cores[1].l1_mshr_hit_q[0] || (cores[1].l1_mshr_write_q[0] && cores[1].l1_mshr_state_q[0] == coherence_protocol_pkg::MESI_S)),
    (!cores[1].l1_mshr_hit_q[1] || (cores[1].l1_mshr_write_q[1] && cores[1].l1_mshr_state_q[1] == coherence_protocol_pkg::MESI_S)),
    4'hF}));
