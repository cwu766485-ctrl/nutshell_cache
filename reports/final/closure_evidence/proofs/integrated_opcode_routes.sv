module integrated_opcode_routes (
  input logic clock, reset, req_valid,
  input coherence_protocol_pkg::request_opcode_t req_opcode,
  input logic [1:0] primary_grant_valid,
  input coherence_protocol_pkg::grant_opcode_t primary_grant_opcode [0:1],
  input logic [1:0] request_valid_by_core,
  input coherence_protocol_pkg::request_opcode_t request_opcode_by_core [0:1]
);
  import coherence_protocol_pkg::*;
  logic reset_seen = 1'b0;
  always @(posedge clock)
    if (reset) reset_seen <= 1'b1;

  always_comb if (reset_seen && req_valid)
    assert (req_opcode <= REQ_PUTM);

  for (genvar core = 0; core < 2; core++) begin
    always_comb begin
      if (primary_grant_valid[core])
        assert (primary_grant_opcode[core] != GRANT_PUT_ACK);
      if (reset_seen && request_valid_by_core[core])
        assert (request_opcode_by_core[core] <= REQ_PUTM);
    end
  end
endmodule

bind DualL1MesiCluster integrated_opcode_routes check_protocol_routes (
  .clock(clock), .reset(reset), .req_valid(dir_req_valid), .req_opcode(dir_req_opcode),
  .primary_grant_valid({cores[1].ctrl_grant_valid, cores[0].ctrl_grant_valid}),
  .primary_grant_opcode('{cores[0].ctrl_grant_opcode, cores[1].ctrl_grant_opcode}),
  .request_valid_by_core(arb_req_valid), .request_opcode_by_core(arb_req_opcode)
);

module snoop_opcode_width (
  input logic [1:0] snoop_opcode
);
  import coherence_protocol_pkg::*;
  always_comb assert (snoop_opcode == SNOOP_READ || snoop_opcode == SNOOP_INVALIDATE);
endmodule

bind MesiL1Controller snoop_opcode_width check_snoop_type (.snoop_opcode(snoop_opcode));
