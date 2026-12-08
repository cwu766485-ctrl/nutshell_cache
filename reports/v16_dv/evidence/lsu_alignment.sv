module lsu_alignment_obligation (
  input logic clock, reset,
  input logic request_valid,
  input logic [2:0] request_offset,
  input logic [2:0] pending_offset, controller_response_offset,
  input logic [2:0] hit_offset, secondary_offset, early_offset
);
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb begin
    // Aligned LSU requests are an external assumption under review.
    if (request_valid) assume (request_offset == 3'b000);
    if (reset_seen)
      assert ({pending_offset, controller_response_offset,
               hit_offset, secondary_offset, early_offset} == '0);
  end
endmodule

`define BIND_CORE_ALIGNMENT(C) \
bind DualL1MesiCluster lsu_alignment_obligation word_alignment_``C ( \
  .clock(clock), .reset(reset), \
  .request_valid(cpu_req_valid[C]), .request_offset(cpu_req_addr[C][2:0]), \
  .pending_offset(cores[C].pending_cpu_addr_q[2:0]), \
  .controller_response_offset(cores[C].ctrl_resp_addr[2:0]), \
  .hit_offset(cores[C].hit_resp_addr_q[2:0]), \
  .secondary_offset(cores[C].sec_addr_q[2:0]), \
  .early_offset(cores[C].early_resp_addr_q[2:0]) \
);

`BIND_CORE_ALIGNMENT(0)
`BIND_CORE_ALIGNMENT(1)
`undef BIND_CORE_ALIGNMENT
