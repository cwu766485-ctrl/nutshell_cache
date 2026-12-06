// Standard SVA Formal Harnesses for Synopsys VC Formal (no Yosys-only $initstate/anyconst).

module VcfReqArbTop (
  input logic       clock,
  input logic       reset,
  input logic [1:0] in_valid,
  input logic       out_ready,
  input logic [5:0] in_opcode_flat,
  input logic [63:0] in_line_addr_flat,
  input logic [7:0] in_txn_id_flat
);
  logic [1:0]  in_ready;
  logic        out_valid;
  logic        out_src_id;
  logic [2:0]  out_opcode;
  logic [31:0] out_line_addr;
  logic [3:0]  out_txn_id;

  CoherenceRequestArbiterCore #(.TXN_ID_WIDTH(4)) dut (
    .clock(clock), .reset(reset),
    .in_valid(in_valid), .in_ready(in_ready),
    .in_opcode_flat(in_opcode_flat),
    .in_line_addr_flat(in_line_addr_flat),
    .in_txn_id_flat(in_txn_id_flat),
    .out_valid(out_valid), .out_ready(out_ready),
    .out_src_id(out_src_id), .out_opcode(out_opcode),
    .out_line_addr(out_line_addr), .out_txn_id(out_txn_id)
  );

  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  m_hold0: assume property (in_valid[0] && !in_ready[0] |=> in_valid[0]);
  m_hold1: assume property (in_valid[1] && !in_ready[1] |=> in_valid[1]);

  a_no_dual_ready:   assert property (!(in_ready[0] && in_ready[1]));
  a_valid_match:     assert property (out_valid == (|in_valid));
  a_ready_0_implies: assert property (in_ready[0] |-> (in_valid[0] && out_ready && !out_src_id));
  a_ready_1_implies: assert property (in_ready[1] |-> (in_valid[1] && out_ready &&  out_src_id));
  a_rr_fairness:     assert property (
    ((in_valid == 2'b11) && out_ready) |=>
    (((in_valid == 2'b11) && out_ready) -> (out_src_id != $past(out_src_id)))
  );
endmodule

module VcfSnoopArbTop (
  input logic        clock,
  input logic        cpu_idle,
  input logic        cpu_snoop_lock,
  input logic [31:0] cpu_req_addr,
  input logic        cpu_req_valid,
  input logic [31:0] cpu_active_addr,
  input logic        snoop_idle,
  input logic [31:0] snoop_req_addr,
  input logic        snoop_valid,
  input logic [31:0] snoop_active_addr
);
  logic cpu_req_ready;
  logic snoop_ready;

  MesiL1SnoopArbiter dut (.*);

  default clocking cb @(posedge clock); endclocking

  a_cpu_needs_idle:   assert property (cpu_req_ready |-> cpu_idle);
  a_snoop_needs_idle: assert property (snoop_ready |-> snoop_idle);
  a_same_line_snoop_wins: assert property (
    (cpu_idle && snoop_idle && cpu_req_valid && snoop_valid &&
     (cpu_req_addr[31:6] == snoop_req_addr[31:6])) |->
    (!cpu_req_ready && snoop_ready)
  );
  a_diff_line_both_ready: assert property (
    (cpu_idle && snoop_idle && cpu_req_valid && snoop_valid &&
     (cpu_req_addr[31:6] != snoop_req_addr[31:6])) |->
    (cpu_req_ready && snoop_ready)
  );
  a_cpu_lock_blocks_same_snoop: assert property (
    (!cpu_idle && cpu_snoop_lock && snoop_idle && snoop_valid &&
     (cpu_active_addr[31:6] == snoop_req_addr[31:6])) |->
    (!snoop_ready)
  );
endmodule

module VcfAxi4Top (
  input logic        clock,
  input logic        reset,
  input logic        line_rd_req_valid,
  input logic [31:0] line_rd_req_addr,
  input logic [2:0]  line_rd_req_id,
  input logic        line_rd_data_ready,
  input logic        line_wr_req_valid,
  input logic [31:0] line_wr_req_addr,
  input logic [2:0]  line_wr_req_id,
  input logic        line_wr_data_valid,
  input logic [2:0]  line_wr_data_id,
  input logic [2:0]  line_wr_data_beat,
  input logic [63:0] line_wr_data,
  input logic        line_wr_data_last,
  input logic        line_wr_rsp_ready,
  input logic        axi_arready,
  input logic [2:0]  axi_rid,
  input logic [63:0] axi_rdata,
  input logic        axi_rlast,
  input logic        axi_rvalid,
  input logic        axi_awready,
  input logic        axi_wready,
  input logic [2:0]  axi_bid,
  input logic        axi_bvalid
);
  logic        line_rd_req_ready, line_rd_data_valid, line_rd_data_last, line_rd_data_error;
  logic [2:0]  line_rd_data_id, line_rd_data_beat;
  logic [63:0] line_rd_data;
  logic        line_wr_req_ready, line_wr_data_ready, line_wr_rsp_valid, line_wr_rsp_error;
  logic [2:0]  line_wr_rsp_id;
  logic        protocol_error;
  logic [2:0]  axi_arid, axi_awid;
  logic [31:0] axi_araddr, axi_awaddr;
  logic [7:0]  axi_arlen, axi_awlen, axi_wstrb;
  logic [2:0]  axi_arsize, axi_arprot, axi_awsize, axi_awprot;
  logic [1:0]  axi_arburst, axi_awburst;
  logic        axi_arlock, axi_arvalid, axi_rready, axi_awlock, axi_awvalid, axi_wlast, axi_wvalid, axi_bready;
  logic [3:0]  axi_arcache, axi_awcache;
  logic [63:0] axi_wdata;

  LineMemoryAxi4Adapter #(.ID_WIDTH(3), .MAX_OUTSTANDING(4)) dut (
    .clock(clock), .reset(reset),
    .line_rd_req_valid(line_rd_req_valid), .line_rd_req_ready(line_rd_req_ready),
    .line_rd_req_addr(line_rd_req_addr), .line_rd_req_id(line_rd_req_id),
    .line_rd_data_valid(line_rd_data_valid), .line_rd_data_ready(line_rd_data_ready),
    .line_rd_data_id(line_rd_data_id), .line_rd_data_beat(line_rd_data_beat),
    .line_rd_data(line_rd_data), .line_rd_data_last(line_rd_data_last),
    .line_rd_data_error(line_rd_data_error),
    .line_wr_req_valid(line_wr_req_valid), .line_wr_req_ready(line_wr_req_ready),
    .line_wr_req_addr(line_wr_req_addr), .line_wr_req_id(line_wr_req_id),
    .line_wr_data_valid(line_wr_data_valid), .line_wr_data_ready(line_wr_data_ready),
    .line_wr_data_id(line_wr_data_id), .line_wr_data_beat(line_wr_data_beat),
    .line_wr_data(line_wr_data), .line_wr_data_last(line_wr_data_last),
    .line_wr_rsp_valid(line_wr_rsp_valid), .line_wr_rsp_ready(line_wr_rsp_ready),
    .line_wr_rsp_id(line_wr_rsp_id), .line_wr_rsp_error(line_wr_rsp_error),
    .protocol_error(protocol_error),
    .axi_arid(axi_arid), .axi_araddr(axi_araddr), .axi_arlen(axi_arlen),
    .axi_arsize(axi_arsize), .axi_arburst(axi_arburst), .axi_arlock(axi_arlock),
    .axi_arcache(axi_arcache), .axi_arprot(axi_arprot),
    .axi_arvalid(axi_arvalid), .axi_arready(axi_arready),
    .axi_rid(axi_rid), .axi_rdata(axi_rdata), .axi_rresp(2'b00),
    .axi_rlast(axi_rlast), .axi_rvalid(axi_rvalid), .axi_rready(axi_rready),
    .axi_awid(axi_awid), .axi_awaddr(axi_awaddr), .axi_awlen(axi_awlen),
    .axi_awsize(axi_awsize), .axi_awburst(axi_awburst), .axi_awlock(axi_awlock),
    .axi_awcache(axi_awcache), .axi_awprot(axi_awprot),
    .axi_awvalid(axi_awvalid), .axi_awready(axi_awready),
    .axi_wdata(axi_wdata), .axi_wstrb(axi_wstrb), .axi_wlast(axi_wlast),
    .axi_wvalid(axi_wvalid), .axi_wready(axi_wready),
    .axi_bid(axi_bid), .axi_bresp(2'b00),
    .axi_bvalid(axi_bvalid), .axi_bready(axi_bready)
  );

  Axi4MasterSva #(.ID_WIDTH(3), .MAX_OUTSTANDING(4)) u_sva (
    .clock(clock), .reset(reset),
    .arid(axi_arid), .araddr(axi_araddr), .arlen(axi_arlen),
    .arsize(axi_arsize), .arburst(axi_arburst),
    .arvalid(axi_arvalid), .arready(axi_arready),
    .rvalid(axi_rvalid), .rready(axi_rready), .rlast(axi_rlast),
    .awid(axi_awid), .awaddr(axi_awaddr), .awlen(axi_awlen),
    .awsize(axi_awsize), .awburst(axi_awburst),
    .awvalid(axi_awvalid), .awready(axi_awready),
    .wdata(axi_wdata), .wstrb(axi_wstrb), .wlast(axi_wlast),
    .wvalid(axi_wvalid), .wready(axi_wready),
    .bvalid(axi_bvalid), .bready(axi_bready)
  );

  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  // Ready/valid stability assumptions on cache-side producers
  m_rd_hold: assume property (
    line_rd_req_valid && !line_rd_req_ready |=>
    line_rd_req_valid && $stable(line_rd_req_addr) && $stable(line_rd_req_id)
  );
  m_wr_hold: assume property (
    line_wr_req_valid && !line_wr_req_ready |=>
    line_wr_req_valid && $stable(line_wr_req_addr) && $stable(line_wr_req_id)
  );
  // AXI4 slave responses only arrive for outstanding AXI bursts
  m_axi_r_only_when_outstanding: assume property (
    axi_rvalid |-> (u_sva.rd_out_q > 4'd0)
  );
  m_axi_b_only_when_outstanding: assume property (
    axi_bvalid |-> (u_sva.wr_out_q > 4'd0)
  );
endmodule

module VcfSubsystemTop (
  input logic       clock,
  input logic       reset,
  input logic       req_valid_in [0:1],
  input logic       req_write_in [0:1],
  input logic [1:0] req_line_sel [0:1],
  input logic       resp_ready_in [0:1],
  input logic       mem_stall
);
  import coherence_protocol_pkg::*;
  localparam int L1_SETS = 2;
  localparam int L2_SETS = 2;
  localparam int L1_TAG_W = 26 - $clog2(L1_SETS);
  localparam int L2_TAG_W = 26 - $clog2(L2_SETS);
  localparam int TXN_W = 3;

  logic [31:0] req_addr_in [0:1];
  logic        cpu_req_valid [0:1], cpu_req_ready [0:1], cpu_req_write [0:1];
  logic [31:0] cpu_req_addr [0:1];
  logic [7:0]  cpu_req_wmask [0:1];
  logic [63:0] cpu_req_wdata [0:1];
  logic        cpu_resp_valid [0:1], cpu_resp_ready [0:1], cpu_resp_write [0:1];
  logic [31:0] cpu_resp_addr [0:1];
  logic [63:0] cpu_resp_rdata [0:1];
  logic [TXN_W-1:0] cpu_resp_txn_id [0:1];

  logic        mmio_req_valid, mmio_req_write, mmio_resp_ready;
  logic [31:0] mmio_req_addr;
  logic [2:0]  mmio_req_size;
  logic [7:0]  mmio_req_wmask;
  logic [63:0] mmio_req_wdata;

  logic        mem_rd_req_valid, mem_rd_req_ready;
  logic [31:0] mem_rd_req_addr;
  logic [TXN_W-1:0] mem_rd_req_txn_id;
  logic        mem_rd_data_valid, mem_rd_data_ready, mem_rd_data_last;
  logic [TXN_W-1:0] mem_rd_data_txn_id;
  logic [2:0]  mem_rd_data_beat_idx;
  logic [63:0] mem_rd_data;
  logic        mem_wr_req_valid, mem_wr_req_ready;
  logic [31:0] mem_wr_req_addr;
  logic [TXN_W-1:0] mem_wr_req_txn_id;
  logic        mem_wr_data_valid, mem_wr_data_ready, mem_wr_data_last;
  logic [TXN_W-1:0] mem_wr_data_txn_id;
  logic [2:0]  mem_wr_data_beat_idx;
  logic [63:0] mem_wr_data;
  logic        mem_wr_rsp_valid, mem_wr_rsp_ready;
  logic [TXN_W-1:0] mem_wr_rsp_txn_id;

  logic [1:0]  l1_ctrl_err, l1_arr_err;
  logic        dir_err, l2_err, mem_proto_err, mem_err, fatal_err, mmio_err;

  for (genvar c = 0; c < 2; c++) begin : g_cpu
    assign req_addr_in[c] = (req_line_sel[c] == 2'd0) ? 32'h8000_0000 :
                            (req_line_sel[c] == 2'd1) ? 32'h8000_0080 :
                            (req_line_sel[c] == 2'd2) ? 32'h8000_0100 :
                                                        32'h8000_0040;
    logic        hold_valid_q;
    logic [31:0] hold_addr_q;
    logic        hold_write_q;
    always_ff @(posedge clock) begin
      if (reset) begin
        hold_valid_q <= 1'b0; hold_addr_q <= '0; hold_write_q <= 1'b0;
      end else if (cpu_req_valid[c] && !cpu_req_ready[c]) begin
        hold_valid_q <= 1'b1; hold_addr_q <= cpu_req_addr[c];
        hold_write_q <= cpu_req_write[c];
      end else begin
        hold_valid_q <= 1'b0;
      end
    end
    assign cpu_req_valid[c] = !reset && (hold_valid_q || req_valid_in[c]);
    assign cpu_req_addr[c]  = hold_valid_q ? hold_addr_q : req_addr_in[c];
    assign cpu_req_write[c] = hold_valid_q ? hold_write_q : req_write_in[c];
    assign cpu_req_wmask[c] = 8'hFF;
    assign cpu_req_wdata[c] = 64'hA5A5_0000_0000_0001;
    assign cpu_resp_ready[c] = resp_ready_in[c];
  end

  // Deterministic 1-transaction memory responder
  logic        rd_busy_q, wr_busy_q, wr_rsp_q;
  logic [TXN_W-1:0] rd_id_q, wr_id_q;
  logic [31:0] rd_addr_q;
  logic [2:0]  rd_beat_q;
  assign mem_rd_req_ready  = !reset && !rd_busy_q && !mem_stall;
  assign mem_rd_data_valid = !reset && rd_busy_q && !mem_stall;
  assign mem_rd_data_txn_id   = rd_id_q;
  assign mem_rd_data_beat_idx = rd_beat_q;
  assign mem_rd_data       = {rd_addr_q[31:6], 3'b0, rd_beat_q, 32'hCAFE_0000};
  assign mem_rd_data_last  = (rd_beat_q == 3'd7);
  assign mem_wr_req_ready  = !reset && !wr_busy_q && !wr_rsp_q && !mem_stall;
  assign mem_wr_data_ready = !reset && wr_busy_q && !mem_stall;
  assign mem_wr_rsp_valid  = !reset && wr_rsp_q && !mem_stall;
  assign mem_wr_rsp_txn_id = wr_id_q;

  always_ff @(posedge clock) begin
    if (reset) begin
      rd_busy_q <= 1'b0; rd_id_q <= '0; rd_addr_q <= '0; rd_beat_q <= '0;
      wr_busy_q <= 1'b0; wr_id_q <= '0; wr_rsp_q <= 1'b0;
    end else begin
      if (mem_rd_req_valid && mem_rd_req_ready) begin
        rd_busy_q <= 1'b1; rd_id_q <= mem_rd_req_txn_id;
        rd_addr_q <= mem_rd_req_addr; rd_beat_q <= 3'd0;
      end else if (mem_rd_data_valid && mem_rd_data_ready) begin
        if (mem_rd_data_last) rd_busy_q <= 1'b0;
        else rd_beat_q <= rd_beat_q + 3'd1;
      end
      if (mem_wr_req_valid && mem_wr_req_ready) begin
        wr_busy_q <= 1'b1; wr_id_q <= mem_wr_req_txn_id;
      end else if (mem_wr_data_valid && mem_wr_data_ready && mem_wr_data_last) begin
        wr_busy_q <= 1'b0; wr_rsp_q <= 1'b1;
      end else if (mem_wr_rsp_valid && mem_wr_rsp_ready) begin
        wr_rsp_q <= 1'b0;
      end
    end
  end

  CoherentCacheSubsystem #(
    .TXN_ID_WIDTH(TXN_W), .NUM_MSHRS(4),
    .L1_SETS(L1_SETS), .L2_SETS(L2_SETS)
  ) dut (
    .clock(clock), .reset(reset), .external_fatal_error(1'b0),
    .cpu_req_valid(cpu_req_valid), .cpu_req_ready(cpu_req_ready),
    .cpu_req_addr(cpu_req_addr), .cpu_req_write(cpu_req_write),
    .cpu_req_wmask(cpu_req_wmask), .cpu_req_wdata(cpu_req_wdata),
    .cpu_resp_valid(cpu_resp_valid), .cpu_resp_ready(cpu_resp_ready),
    .cpu_resp_addr(cpu_resp_addr), .cpu_resp_write(cpu_resp_write),
    .cpu_resp_rdata(cpu_resp_rdata), .cpu_resp_txn_id(cpu_resp_txn_id),
    .mmio_req_valid(mmio_req_valid), .mmio_req_ready(1'b1),
    .mmio_req_addr(mmio_req_addr), .mmio_req_size(mmio_req_size),
    .mmio_req_write(mmio_req_write), .mmio_req_wmask(mmio_req_wmask),
    .mmio_req_wdata(mmio_req_wdata), .mmio_resp_valid(1'b0),
    .mmio_resp_ready(mmio_resp_ready), .mmio_resp_rdata(64'b0),
    .mem_rd_req_valid(mem_rd_req_valid), .mem_rd_req_ready(mem_rd_req_ready),
    .mem_rd_req_addr(mem_rd_req_addr), .mem_rd_req_txn_id(mem_rd_req_txn_id),
    .mem_rd_data_valid(mem_rd_data_valid), .mem_rd_data_ready(mem_rd_data_ready),
    .mem_rd_data_txn_id(mem_rd_data_txn_id), .mem_rd_data_beat_idx(mem_rd_data_beat_idx),
    .mem_rd_data(mem_rd_data), .mem_rd_data_last(mem_rd_data_last), .mem_rd_data_error(1'b0),
    .mem_wr_req_valid(mem_wr_req_valid), .mem_wr_req_ready(mem_wr_req_ready),
    .mem_wr_req_addr(mem_wr_req_addr), .mem_wr_req_txn_id(mem_wr_req_txn_id),
    .mem_wr_data_valid(mem_wr_data_valid), .mem_wr_data_ready(mem_wr_data_ready),
    .mem_wr_data_txn_id(mem_wr_data_txn_id), .mem_wr_data_beat_idx(mem_wr_data_beat_idx),
    .mem_wr_data(mem_wr_data), .mem_wr_data_last(mem_wr_data_last),
    .mem_wr_rsp_valid(mem_wr_rsp_valid), .mem_wr_rsp_ready(mem_wr_rsp_ready),
    .mem_wr_rsp_txn_id(mem_wr_rsp_txn_id), .mem_wr_rsp_error(1'b0),
    .l2_victim_valid(), .l2_victim_addr(), .l2_victim_dir_state(),
    .l2_victim_sharers(), .l2_victim_owner_id(), .l2_victim_dirty(),
    .l1_victim_valid(), .l1_victim_addr(), .l1_victim_state(),
    .l1_controller_protocol_error(l1_ctrl_err), .l1_array_protocol_error(l1_arr_err),
    .directory_protocol_error(dir_err), .directory_protocol_error_code(),
    .l2_protocol_error(l2_err), .memory_adapter_protocol_error(mem_proto_err),
    .memory_adapter_error(mem_err), .fatal_error(fatal_err),
    .mmio_protocol_error(mmio_err),
    .perf_hit_event(), .perf_miss_event(), .perf_snoop_event(),
    .perf_dirty_writeback_event(), .perf_inflight(), .perf_access_complete_event(),
    .perf_l2_refill_hit_event(), .perf_l2_refill_miss_event(),
    .metadata_commit_valid(), .metadata_commit_line_addr(),
    .metadata_commit_state(), .metadata_commit_is_snoop(),
    .monitor_snoop_accept_valid(), .monitor_snoop_accept_addr(),
    .monitor_snoop_accept_opcode(), .monitor_snoop_accept_txn_id(),
    .monitor_victim_snoop_accept_valid(), .monitor_victim_snoop_accept_core(),
    .monitor_victim_snoop_accept_addr(),
    .monitor_snoop_rsp_valid(), .monitor_snoop_rsp_ready(),
    .monitor_snoop_rsp_txn_id(), .monitor_snoop_rsp_opcode(),
    .monitor_dir_snoop_target(), .monitor_dir_snoop_txn_id(),
    .monitor_dir_snoop_rsp_valid(), .monitor_dir_snoop_rsp_ready(),
    .monitor_dir_snoop_rsp_opcode(),
    .monitor_dir_commit_valid(), .monitor_dir_commit_addr(),
    .monitor_dir_commit_state(), .monitor_dir_commit_sharers(),
    .monitor_dir_commit_owner(),
    .monitor_owner_data_valid(), .monitor_owner_data_core(),
    .monitor_owner_data_addr(), .monitor_owner_data_beat_idx(),
    .monitor_owner_data(), .monitor_owner_data_last(),
    .monitor_dir_lookup_conflict_valid(), .monitor_dir_lookup_conflict_incoming_addr(),
    .monitor_dir_lookup_conflict_active_addr(), .monitor_dir_lookup_conflict_is_transfer(),
    .monitor_dir_transfer_grant_conflict_valid(),
    .monitor_dir_transfer_grant_conflict_lookup_addr(),
    .monitor_dir_transfer_grant_conflict_grant_addr(),
    .monitor_dir_req_accept_valid(), .monitor_dir_req_accept_addr(),
    .monitor_dir_req_accept_src_id(), .monitor_dir_req_accept_opcode(),
    .monitor_dir_req_accept_txn_id(),
    .monitor_l2_lookup_valid(), .monitor_l2_lookup_addr(), .monitor_l2_lookup_hit(),
    .monitor_dir_grant_accept_valid(), .monitor_dir_grant_accept_addr(),
    .monitor_dir_grant_accept_dst(), .monitor_dir_grant_accept_opcode(),
    .monitor_dir_grant_accept_txn_id(),
    .monitor_l2_fill_active(), .monitor_l2_line_wr_valid(),
    .monitor_l2_line_wr_ready(), .monitor_l2_line_wr_addr(),
    .monitor_l2_line_wr_beat(), .monitor_dir_snoop_data_to_l2(),
    .monitor_dir_snoop_valid(), .monitor_snoop_set_conflict(),
    .monitor_engine_state(), .monitor_engine_addr(), .monitor_victim_addr(),
    .monitor_victim_pending_targets(), .monitor_victim_target(),
    .monitor_snoop_offer_valid(), .monitor_snoop_offer_ready(),
    .monitor_mem_mshr_valid(), .monitor_directory_active_contexts(),
    .monitor_dir_req_live_valid(), .monitor_dir_req_live_ready(),
    .monitor_dir_req_live_addr(),
    .monitor_dir_xfer_live_valid(), .monitor_dir_xfer_live_ready(),
    .monitor_cpu_state(), .monitor_l1_snoop_state(),
    .monitor_cpu_active_addr(), .monitor_l1_replace_state()
  );

  CoherenceInvariantsSva #(
    .L1_SETS(L1_SETS), .L1_WAYS(4), .L1_TAG_WIDTH(L1_TAG_W),
    .L2_SETS(L2_SETS), .L2_WAYS(8), .L2_TAG_WIDTH(L2_TAG_W)
  ) u_invariants (
    .clock(clock), .reset(reset),
    .l1_valid_0(dut.l1_cluster.cores[0].l1_array.valid_array),
    .l1_tag_0(dut.l1_cluster.cores[0].l1_array.tag_array),
    .l1_state_0(dut.l1_cluster.cores[0].l1_array.state_array),
    .l1_valid_1(dut.l1_cluster.cores[1].l1_array.valid_array),
    .l1_tag_1(dut.l1_cluster.cores[1].l1_array.tag_array),
    .l1_state_1(dut.l1_cluster.cores[1].l1_array.state_array),
    .l2_valid(dut.l2_array.valid_array),
    .l2_tag(dut.l2_array.tag_array),
    .l2_dir_state(dut.l2_array.dir_state_array),
    .l2_sharers(dut.l2_array.sharer_array),
    .l2_owner(dut.l2_array.owner_array),
    .replace_busy_0(dut.l1_cluster.cores[0].replace_state_q != '0),
    .replace_busy_1(dut.l1_cluster.cores[1].replace_state_q != '0),
    .replace_line_addr_0(dut.l1_cluster.cores[0].replace_line_addr_q),
    .replace_line_addr_1(dut.l1_cluster.cores[1].replace_line_addr_q),
    .snoop_busy_0(dut.l1_cluster.cores[0].controller_snoop_state != 3'd0),
    .snoop_busy_1(dut.l1_cluster.cores[1].controller_snoop_state != 3'd0),
    .snoop_line_addr_0(dut.l1_cluster.cores[0].l1_controller.snoop_addr_q),
    .snoop_line_addr_1(dut.l1_cluster.cores[1].l1_controller.snoop_addr_q)
  );

  default clocking cb @(posedge clock); endclocking
  default disable iff (reset);

  a_no_fatal_error: assert property (!fatal_err);
endmodule

module VcfApbCsrTop (
  input  logic        clock,
  input  logic        reset,
  input  logic [1:0]  hit_event,
  input  logic [1:0]  miss_event,
  input  logic [1:0]  snoop_event,
  input  logic        dirty_writeback_event,
  input  logic [1:0]  cache_inflight,
  input  logic [1:0]  access_complete_event,
  input  logic [4:0]  error_status,
  input  logic        apb_psel,
  input  logic        apb_penable,
  input  logic        apb_pwrite,
  input  logic [31:0] apb_paddr
);
  logic        apb_pready, apb_pslverr;
  logic [31:0] apb_prdata;

  CachePerformanceCsr dut (.*);
  ApbSlaveSva u_sva (
    .clock(clock), .reset(reset),
    .psel(apb_psel), .penable(apb_penable), .pwrite(apb_pwrite),
    .paddr(apb_paddr), .pready(apb_pready), .prdata(apb_prdata),
    .pslverr(apb_pslverr)
  );
endmodule
