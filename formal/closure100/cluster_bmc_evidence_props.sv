// Closure100 bounded evidence (BMC, not a proof) for two structural waivers;
// all cluster inputs free, MesiL1Array cut, cpu_store_ready assumed 1 (it is
// the constant assignment in MesiL1Array.sv).
module cluster_bmc_evidence_props (
  input logic clock, input logic reset, input logic array_store_ready,
  input logic ctrl_commit_pending, input logic ctrl_snapshot_needed,
  input logic hit_id_collision
);
  logic init_q = 1'b1;
  always @(posedge clock) init_q <= 1'b0;
  always @* if (init_q) assume (reset);
  always @* assume (array_store_ready);
  always @(posedge clock) if (!reset && !init_q) begin
    // W-CLU-COMMIT-SNAPSHOT: a primary store commit only occurs together with
    // the response snapshot (the first CPU_RESP cycle).
    assert (!ctrl_commit_pending || ctrl_snapshot_needed);
    // W-CLU-HIT-ID: a bypass hit ID never equals the active miss ID.
    assert (!hit_id_collision);
  end
endmodule
bind DualL1MesiCluster cluster_bmc_evidence_props bmc_evidence_props (
  .clock(clock), .reset(reset), .array_store_ready(cores[0].array_store_ready),
  .ctrl_commit_pending(cores[0].ctrl_mshr_store_commit_pending),
  .ctrl_snapshot_needed(cores[0].ctrl_resp_snapshot_needed),
  .hit_id_collision(cores[0].hit_alloc_txn_id == cores[0].ctrl_resp_txn_id));
