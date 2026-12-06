// fault_injection/defensive_branch_cases.svh
// Continues protocol_error_cases.svh.
// ============================================================
// 28. Remaining legal and defensive DUT branch outcomes
// ============================================================
begin : cov_remaining_dut_branches
  logic [TXN_ID_WIDTH-1:0] rdb_txn;
  logic [3:0] expected_replace_wait_state;
  integer rdb_case;

  // A GetM with only the requester in the sharer vector has no remote
  // invalidations to send, so the directory starts the transfer directly.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_S, 2'b01, 1'b0, 1'b0,
                              32'h02A0_0000, 4'h1);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1)
    $fatal(1, "GETM from sole sharer did not skip the snoop phase");
  cov_gap_reset();

  // The retry-from-L2 recovery is also valid for GetM. An owner ACK without
  // data retires the stale owner and requests the authoritative L2 line.
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h02A8_0000, 4'h2);
  cov_wait_directory_snoop(1'b1, SNOOP_INVALIDATE,
                           "GetM invalidate ACK recovery");
  rdb_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = 1'b0;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = rdb_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_DATA_M)
    $fatal(1, "GetM ACK recovery did not select the data-M grant");
  cov_gap_reset();

  // Preserve the replace FSM in each wait state for one cycle with its
  // handshake withheld. The normal eviction flow covers the accepting edge.
  for (rdb_case = 0; rdb_case < 5; rdb_case++) begin
    cov_gap_reset();
    @(negedge clock);
    case (rdb_case)
      0: begin
        expected_replace_wait_state = 4'd3; // WAIT_XFER
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
      end
      1: begin
        expected_replace_wait_state = 4'd4; // READ_REQ
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].evict_line_rd_ready = 1'b0;
      end
      2: begin
        expected_replace_wait_state = 4'd7; // WAIT_COMMIT
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
      end
      3: begin
        expected_replace_wait_state = 4'd8; // INVALIDATE
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].array_cpu_meta_write_valid = 1'b0;
        force dut.l1_cluster.cores[0].array_cpu_meta_write_ready = 1'b0;
      end
      4: begin
        expected_replace_wait_state = 4'd9; // REPLAY
        dut.l1_cluster.cores[0].replace_state_q = expected_replace_wait_state;
        force dut.l1_cluster.cores[0].ctrl_cpu_req_valid = 1'b0;
        force dut.l1_cluster.cores[0].ctrl_cpu_req_ready = 1'b0;
      end
    endcase
    @(posedge clock);
    @(negedge clock);
    if (dut.l1_cluster.cores[0].replace_state_q !== expected_replace_wait_state)
      $fatal(1, "replacement wait state advanced case=%0d state=%0d expected=%0d",
             rdb_case, dut.l1_cluster.cores[0].replace_state_q,
             expected_replace_wait_state);
    case (rdb_case)
      0: begin end
      1: release dut.l1_cluster.cores[0].evict_line_rd_ready;
      2: begin end
      3: begin
        release dut.l1_cluster.cores[0].array_cpu_meta_write_valid;
        release dut.l1_cluster.cores[0].array_cpu_meta_write_ready;
      end
      4: begin
        release dut.l1_cluster.cores[0].ctrl_cpu_req_valid;
        release dut.l1_cluster.cores[0].ctrl_cpu_req_ready;
      end
    endcase
  end
  cov_gap_reset();

  // A reserved grant opcode is routed to the secondary miss by its matching
  // transaction ID, then rejected because it does not carry refill data.
  @(negedge clock);
  force dut.l1_cluster.cores[0].sec_state_q = 3'd2; // SEC_WAIT_GRANT
  force dut.l1_cluster.cores[0].sec_grant_match = 1'b1;
  force dut.grant_valid_core[0] = 1'b1;
  force dut.grant_opcode_core[0] = grant_opcode_t'(3'b111);
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].sec_state_q;
  release dut.l1_cluster.cores[0].sec_grant_match;
  release dut.grant_valid_core[0];
  release dut.grant_opcode_core[0];
  if (!dut.l1_cluster.cores[0].sec_protocol_error_q)
    $fatal(1, "secondary miss did not reject a reserved no-data grant");
  reset = 1'b1;
  cov_gap_reset();
  $display("PASS: remaining directory, replacement, and secondary-miss branch outcomes");
end

// ============================================================
// 27. SharedLineEngine error paths (force injection)
// ============================================================
begin : cov_shared_line_engine_errors

  // An unmatched high transaction ID must be rejected by the refill bank.
  cov_gap_reset();
  @(negedge clock);
  force dut.memory_refill_mshr_bank.mem_rd_data_valid    = 1'b1;
  force dut.memory_refill_mshr_bank.mem_rd_data_ready    = 1'b1;
  force mem_rd_data_txn_id = 4'hC;
  force dut.memory_refill_mshr_bank.mem_rd_data_beat_idx = 3'd0;
  force dut.memory_refill_mshr_bank.mem_rd_data          = 64'h0123_4567_89AB_CDEF;
  force dut.memory_refill_mshr_bank.mem_rd_data_last     = 1'b0;
  force dut.memory_refill_mshr_bank.mem_rd_data_error    = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      (dut.shared_line_engine.engine_state_q != 5'd15))
    $fatal(1, "unmatched high memory response ID did not enter the error state");
  release dut.memory_refill_mshr_bank.mem_rd_data_valid;
  release dut.memory_refill_mshr_bank.mem_rd_data_ready;
  release mem_rd_data_txn_id;
  release dut.memory_refill_mshr_bank.mem_rd_data_beat_idx;
  release dut.memory_refill_mshr_bank.mem_rd_data;
  release dut.memory_refill_mshr_bank.mem_rd_data_last;
  release dut.memory_refill_mshr_bank.mem_rd_data_error;
  cov_gap_reset();
  $display("PASS: unmatched high memory response ID enters the checked error state");

  // Unexpected write response (141-143)
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.mem_wr_rsp_valid  = 1'b1;
  force dut.shared_line_engine.mem_wr_rsp_ready  = 1'b1;
  force mem_wr_rsp_txn_id = 4'hC;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  release mem_wr_rsp_txn_id;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "unexpected write response did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine unexpected write rsp");

  // ENGINE_GRANT_READ: an accepted L2 miss is a protocol error (348, 353-354).
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd10; // ENGINE_GRANT_READ
  force dut.shared_line_engine.l2_line_rd_valid     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready     = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit       = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      dut.shared_line_engine.engine_state_q !== 5'd15)
    $fatal(1, "SharedLineEngine grant-read miss state=%0d protocol_error=%b",
           dut.shared_line_engine.engine_state_q,
           dut.shared_line_engine.memory_adapter_protocol_error);
  cov_gap_reset();
  $display("PASS: SharedLineEngine ENGINE_GRANT_READ l2 miss");

  // An allocation returning an illegal victim encoding must fail closed.
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_xfer_start_valid      = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready      = 1'b1;
  force dut.shared_line_engine.dir_xfer_kind             = XFER_L2_REFILL;
  force dut.shared_line_engine.l2_lookup_hit             = 1'b0;
  force dut.shared_line_engine.l2_alloc_victim_valid     = 1'b1;
  force dut.shared_line_engine.l2_alloc_victim_state     = 2'b11;
  force dut.shared_line_engine.l2_alloc_victim_sharers   = 2'b00;
  force dut.shared_line_engine.l2_alloc_victim_owner     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.shared_line_engine.dir_xfer_kind;
  release dut.shared_line_engine.l2_lookup_hit;
  release dut.shared_line_engine.l2_alloc_victim_valid;
  release dut.shared_line_engine.l2_alloc_victim_state;
  release dut.shared_line_engine.l2_alloc_victim_sharers;
  release dut.shared_line_engine.l2_alloc_victim_owner;
  if (!dut.shared_line_engine.memory_adapter_protocol_error ||
      dut.shared_line_engine.engine_state_q != 5'd15)
    $fatal(1, "SharedLineEngine illegal victim metadata did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine invalid L2 victim metadata error covered");

  // A grant accepted before the L2 read is ready must wait, then stream the
  // hit line through the grant-data handshake.
  cov_gap_reset();
  @(negedge clock);
  force dut.shared_line_engine.dir_grant_has_data = 1'b1;
  force dut.shared_line_engine.dir_grant_valid    = 1'b1;
  force dut.shared_line_engine.dir_grant_ready    = 1'b1;
  force dut.shared_line_engine.l2_line_rd_valid   = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_grant_has_data;
  release dut.shared_line_engine.dir_grant_valid;
  release dut.shared_line_engine.dir_grant_ready;
  release dut.shared_line_engine.l2_line_rd_valid;
  if (dut.shared_line_engine.engine_state_q != 5'd10)
    $fatal(1, "SharedLineEngine grant did not wait for its L2 read");

  force dut.shared_line_engine.l2_line_rd_valid = 1'b1;
  force dut.shared_line_engine.l2_line_rd_ready = 1'b1;
  force dut.shared_line_engine.l2_line_rd_hit   = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_rd_valid;
  release dut.shared_line_engine.l2_line_rd_ready;
  release dut.shared_line_engine.l2_line_rd_hit;
  if (dut.shared_line_engine.engine_state_q != 5'd11)
    $fatal(1, "SharedLineEngine L2 grant hit did not enter GRANT_STREAM");

  force dut.shared_line_engine.l2_line_data_valid = 1'b1;
  force dut.shared_line_engine.l2_line_data_ready = 1'b1;
  force dut.shared_line_engine.l2_line_data_last = 1'b0;
  @(posedge clock);
  @(negedge clock);
  if (dut.shared_line_engine.engine_state_q != 5'd11 ||
      dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "SharedLineEngine non-final grant beat did not hold GRANT_STREAM");
  force dut.shared_line_engine.l2_line_data_last = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.l2_line_data_valid;
  release dut.shared_line_engine.l2_line_data_ready;
  release dut.shared_line_engine.l2_line_data_last;
  if (dut.shared_line_engine.engine_state_q != 5'd0)
    $fatal(1, "SharedLineEngine completed grant stream did not return to IDLE");
  cov_gap_reset();
  $display("PASS: SharedLineEngine grant-read hit and data stream covered");

  // ENGINE_IDLE invalid xfer_kind (191-193)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd0;
  force dut.shared_line_engine.dir_xfer_start_valid     = 1'b1;
  force dut.shared_line_engine.dir_xfer_start_ready     = 1'b1;
  force dut.dir_xfer_kind                              = 2'd3; // invalid
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.dir_xfer_start_valid;
  release dut.shared_line_engine.dir_xfer_start_ready;
  release dut.dir_xfer_kind;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "invalid transfer kind did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine invalid xfer_kind");

  // ENGINE_VICTIM_WRITE_STREAM beat error (232-235)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd3; // VICTIM_WRITE_STREAM
  force dut.shared_line_engine.victim_expected_beat_q = 3'd1;
  force dut.shared_line_engine.mem_wr_data_valid    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_ready    = 1'b1;
  force dut.shared_line_engine.mem_wr_data_beat_idx = 3'd3;
  force dut.shared_line_engine.mem_wr_data_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.victim_expected_beat_q;
  release dut.shared_line_engine.mem_wr_data_valid;
  release dut.shared_line_engine.mem_wr_data_ready;
  release dut.shared_line_engine.mem_wr_data_beat_idx;
  release dut.shared_line_engine.mem_wr_data_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "victim write beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write beat error");

  // ENGINE_VICTIM_WRITE_WAIT_RSP wrong txn ID (246-248)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd4; // VICTIM_WRITE_WAIT_RSP
  force dut.shared_line_engine.engine_txn_q   = 4'd5;
  force dut.shared_line_engine.mem_wr_rsp_valid  = 1'b1;
  force dut.shared_line_engine.mem_wr_rsp_ready  = 1'b1;
  force mem_wr_rsp_txn_id = 4'hC; // wrong
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.engine_txn_q;
  release dut.shared_line_engine.mem_wr_rsp_valid;
  release dut.shared_line_engine.mem_wr_rsp_ready;
  release mem_wr_rsp_txn_id;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "wrong write response transaction ID did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim write rsp wrong txn ID");

  // ENGINE_VICTIM_SNOOP_WAIT snoop data beat error (276-280)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd13; // VICTIM_SNOOP_WAIT
  force dut.shared_line_engine.mem_expected_beat_q      = 3'd1;
  force dut.shared_line_engine.victim_snoop_data_to_l2  = 1'b1;
  force dut.shared_line_engine.l2_line_wr_valid         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready         = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx      = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last          = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.victim_snoop_data_to_l2;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "victim snoop data beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine victim snoop beat error");

  // ENGINE_PUTM_STREAM L2 write beat error (331-334)
  cov_gap_reset();
  @(negedge clock);
  dut.shared_line_engine.engine_state_q = 5'd7; // PUTM_STREAM
  force dut.shared_line_engine.mem_expected_beat_q = 3'd1;
  force dut.shared_line_engine.l2_line_wr_valid    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_ready    = 1'b1;
  force dut.shared_line_engine.l2_line_wr_beat_idx = 3'd3;
  force dut.shared_line_engine.l2_line_wr_last     = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.shared_line_engine.mem_expected_beat_q;
  release dut.shared_line_engine.l2_line_wr_valid;
  release dut.shared_line_engine.l2_line_wr_ready;
  release dut.shared_line_engine.l2_line_wr_beat_idx;
  release dut.shared_line_engine.l2_line_wr_last;
  if (dut.shared_line_engine.engine_state_q !== 5'd15 ||
      !dut.shared_line_engine.memory_adapter_protocol_error)
    $fatal(1, "PutM stream beat mismatch did not enter checked error state");
  cov_gap_reset();
  $display("PASS: SharedLineEngine PUTM stream beat error");

  $display("PASS: all SharedLineEngine error paths covered");
end // cov_shared_line_engine_wait_paths

// ============================================================
// 28. SharedL2DirectoryArray additional protocol errors
//     lines 337-338 and 351-352
// ============================================================
begin : cov_l2_array_errors
  cov_gap_reset();
  @(negedge clock);
  force dut.l2_array.line_wr_valid      = 1'b1;
  force dut.l2_array.line_wr_ready      = 1'b1;  // override comb (pending=0, hit=0, free=0 → normally 0)
  force dut.l2_array.line_wr_beat_idx   = 3'd0;
  force dut.l2_array.line_wr_last       = 1'b0;  // must be 0 to bypass "last-on-first-beat" branch
  force dut.l2_array.line_wr_hit        = 1'b0;
  force dut.l2_array.line_wr_free_found = 1'b0;  // triggers 337-338
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_ready;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_last;
  release dut.l2_array.line_wr_hit;
  release dut.l2_array.line_wr_free_found;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 line write without a hit or free entry did not report error");
  cov_gap_reset();

  @(negedge clock);
  force dut.l2_array.line_wr_pending_q      = 1'b1;
  force dut.l2_array.line_wr_expected_beat_q = 3'd1;
  force dut.l2_array.line_wr_valid          = 1'b1;
  force dut.l2_array.line_wr_beat_idx       = 3'd1;
  force dut.l2_array.line_wr_last           = 1'b1; // last mismatch → 351-352
  force dut.l2_array.line_wr_addr           = 32'h0300_0000;
  force dut.l2_array.line_wr_addr_q         = 32'h0300_0000;
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_pending_q;
  release dut.l2_array.line_wr_expected_beat_q;
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_last;
  release dut.l2_array.line_wr_addr;
  release dut.l2_array.line_wr_addr_q;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 line-write beat/last mismatch did not report error");
  cov_gap_reset();
  $display("PASS: SharedL2DirectoryArray protocol errors covered");
end // cov_memory_refill_mshr_capacity

// ============================================================
// 33. Simultaneous MMIO arbitration and unsolicited-response guard
// ============================================================
begin : cov_mmio_collision_and_error
  logic mmio_selected_core;

  cov_gap_reset();
  @(negedge clock);
  for (integer core = 0; core < 2; core++) begin
    cpu_req_valid[core] = 1'b1;
    cpu_req_addr[core] = 32'h3000_0020 + 32'(core) * 32'h8;
    cpu_req_write[core] = 1'b1;
    cpu_req_wmask[core] = 8'hFF;
    cpu_req_wdata[core] = 64'h0123_4567_89AB_CDEF ^ (64'(core) << 32);
  end
  #1;
  if (dut.mmio_router.mmio_candidates != 2'b11)
    $fatal(1, "simultaneous MMIO candidates=%b cluster_ready=%b",
           dut.mmio_router.mmio_candidates,
           {dut.cluster_cpu_req_ready[1], dut.cluster_cpu_req_ready[0]});
  mmio_selected_core = dut.mmio_router.mmio_select_core;
  if (cpu_req_ready[mmio_selected_core] !== 1'b1 ||
      cpu_req_ready[!mmio_selected_core] !== 1'b0)
    $fatal(1, "MMIO collision did not select exactly one core");
  @(posedge clock);
  @(negedge clock);
  if (dut.mmio_router.mmio_state_q != 2'd1 ||
      dut.mmio_router.mmio_owner_q != mmio_selected_core ||
      cpu_req_ready[!mmio_selected_core])
    $fatal(1, "MMIO collision owner was not held through request serialization");
  cpu_req_valid[0] = 1'b0;
  cpu_req_valid[1] = 1'b0;
  reset = 1'b1;
  @(posedge clock);
  @(negedge clock);
  reset = 1'b0;

  cov_gap_reset();
  @(negedge clock);
  force dut.mmio_router.mmio_resp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.mmio_router.mmio_resp_valid;
  if (!dut.mmio_protocol_error)
    $fatal(1, "MMIO unsolicited response did not latch protocol_error");
  cov_gap_reset();
  $display("PASS: MMIO simultaneous arbitration and unsolicited response guard");
end // cov_mmio_collision_and_error

// ============================================================
// 34. L1 array rejects a refill whose first beat also asserts LAST
// ============================================================
begin : cov_l1_array_first_beat_last_error
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.refill_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.refill_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.refill_line_addr = 32'h0C00_0000;
  force dut.l1_cluster.cores[0].l1_array.refill_way = 2'd0;
  force dut.l1_cluster.cores[0].l1_array.refill_beat_idx = 3'd0;
  force dut.l1_cluster.cores[0].l1_array.refill_data = 64'hA5A5_5A5A_C3C3_3C3C;
  force dut.l1_cluster.cores[0].l1_array.refill_last = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.refill_valid;
  release dut.l1_cluster.cores[0].l1_array.refill_ready;
  release dut.l1_cluster.cores[0].l1_array.refill_line_addr;
  release dut.l1_cluster.cores[0].l1_array.refill_way;
  release dut.l1_cluster.cores[0].l1_array.refill_beat_idx;
  release dut.l1_cluster.cores[0].l1_array.refill_data;
  release dut.l1_cluster.cores[0].l1_array.refill_last;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "L1 array accepted LAST on the first refill beat");
  cov_gap_reset();
  $display("PASS: L1 array rejects LAST on the first refill beat");
end // cov_l1_array_first_beat_last_error

// ============================================================
// 35. Additional DUT branch closure for directory and snoop paths
// ============================================================
begin : cov_directory_branch_closure
  logic dbr_target;
  logic [TXN_ID_WIDTH-1:0] dbr_txn;

  // A shared line with an empty sharer mask is inconsistent metadata.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_S, 2'b00, 1'b0, 1'b0,
                              32'h01A0_0000, 4'h1);
  cov_expect_directory_error(4'd1, "DIR_S with no sharers");

  // A GetM from the recorded owner must recover its authoritative line.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h01A1_0000, 4'h2);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd3 ||
      !dut.directory_controller.contexts[0].context_i.snoop_response_must_be_data_q ||
      dut.directory_controller.contexts[0].context_i.current_target_q != 1'b0)
    $fatal(1, "owner-self GetM did not request owner data before granting");

  // A stale Upgrade from a core absent from the S sharer set is rejected.
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h01A2_0000, 4'h3);
  cov_expect_directory_error(4'd3, "Upgrade from a non-sharer");

  // An Upgrade from the current U owner is a metadata-only grant.
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h01A3_0000, 4'h4);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_M ||
      dut.directory_controller.contexts[0].context_i.protocol_error)
    $fatal(1, "owner-self Upgrade did not proceed to a metadata commit");

  // PutS from a core absent from the S sharer set is rejected.
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h01A4_0000, 4'h5);
  cov_expect_directory_error(4'd5, "PutS from a non-sharer");

  // A missing SnoopRead line recovers GetS data from L2 and grants E.
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b1, 1'b0,
                              32'h01A5_0000, 4'h6);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "GetS retry from L2");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_DATA_E ||
      dut.directory_controller.contexts[0].context_i.protocol_error)
    $fatal(1, "GetS ACK recovery state=%0d grant=%0d error=%b",
           dut.directory_controller.contexts[0].context_i.state_q,
           dut.directory_controller.contexts[0].context_i.grant_opcode_q,
           dut.directory_controller.contexts[0].context_i.protocol_error);

  // A late invalid response is detected after its Directory context moved on.
  cov_gap_reset();
  @(negedge clock);
  force dut.directory_controller.contexts[0].context_i.late_rsp_q = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_ready = 1'b1;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.late_rsp_q;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_ready;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  if (!dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.protocol_error_code != 4'd12)
    $fatal(1, "late non-data snoop response did not report protocol error 12");
  cov_gap_reset();
  $display("PASS: Directory inconsistent metadata, owner recovery, stale request, and late response branches");
end // cov_directory_branch_closure

// ============================================================
// 36. L1 S-state snoop and array defensive paths
// ============================================================
begin : cov_l1_snoop_and_array_branch_closure
  logic [31:0] line_addr;
  logic [63:0] store_data;
  logic [63:0] store_rd_result;
  logic [1:0] array_way;

  // An S-state SnoopRead acknowledges without returning owner data.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_READ;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "S-state SnoopRead did not produce an ACK without data");

  // A line removed between the tag lookup and array-read handshake falls back
  // to a no-data response. The two snoop opcodes retain their distinct ACKs.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_READ;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_E;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd2)
    $fatal(1, "E-state SnoopRead did not enter SNP_READ_LINE");
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd2)
    $fatal(1, "SNP_READ_LINE did not wait for the array read handshake");
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "SnoopRead array miss did not return a no-data ACK");

  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = SNOOP_INVALIDATE;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_E;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit = 1'b0;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_ready;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_rd_hit;
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd1 ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_opcode_q != SNOOP_RSP_INV_ACK ||
      dut.l1_cluster.cores[0].l1_controller.snoop_rsp_has_data_q)
    $fatal(1, "Invalidate array miss did not return a no-data INV_ACK");

  // An accepted store to an invalid array way is rejected.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = 32'h0C10_0040;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = 2'd0;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = 64'h0123_4567_89AB_CDEF;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_ready;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "store to an invalid L1 way did not report protocol_error");

  // Allocate a clean line through the real CPU/refill path, then store through
  // the CPU interface so the array sees a valid E-state line and a real write.
  cov_gap_reset();
  line_addr = 32'h0C20_0040;
  store_data = 64'hA55A_33CC_9669_F00F;
  cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, store_rd_result);
  if (dut.l1_cluster.cores[0].l1_array.state_array[1][0] != MESI_E)
    $fatal(1, "single-core read refill did not allocate MESI_E");
  if (store_rd_result !== dut.l1_cluster.cores[0].l1_array.u_data_sram.g_beh.u_sram.mem[{7'd1, 2'd0, 3'd0}])
    $fatal(1, "refilled E line data did not match the CPU response");

  // Exercise the array's E->M store path using the allocated way from the
  // completed real refill. The CPU controller's separate metadata commit is
  // intentionally idle so the array-side permission-consumption condition is
  // observed directly.
  array_way = dut.l1_cluster.cores[0].l1_array.cpu_lookup_way;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_lookup_hit || array_way != 2'd0)
    $fatal(1, "refilled line was not visible in the expected L1 way");
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = array_way;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = store_data;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_store_ready)
    $fatal(1, "L1 E-state array store was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  if (dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_M ||
      dut.l1_cluster.cores[0].l1_array.u_data_sram.g_beh.u_sram.mem[{7'd1, array_way, 3'd0}] != store_data ||
      dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "E-state array store failed: state=%0d data=%h expected=%h protocol_error=%0b",
           dut.l1_cluster.cores[0].l1_array.state_array[1][array_way],
           dut.l1_cluster.cores[0].l1_array.u_data_sram.g_beh.u_sram.mem[{7'd1, array_way, 3'd0}],
           store_data,
           dut.l1_cluster.cores[0].l1_array.protocol_error);

  // A same-line invalidate has metadata-port priority over the E->M update.
  cov_gap_reset();
  line_addr = 32'h0C20_2040;
  cpu_access(0, line_addr, 1'b0, 8'h00, 64'b0, store_rd_result);
  array_way = dut.l1_cluster.cores[0].l1_array.cpu_lookup_way;
  if (!dut.l1_cluster.cores[0].l1_array.cpu_lookup_hit ||
      dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_E)
    $fatal(1, "second real refill did not allocate an E-state line");
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.cpu_store_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_way = array_way;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wmask = 8'hFF;
  force dut.l1_cluster.cores[0].l1_array.cpu_store_wdata = store_data;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = line_addr;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_I;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.cpu_store_valid;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_addr;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_way;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wmask;
  release dut.l1_cluster.cores[0].l1_array.cpu_store_wdata;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (dut.l1_cluster.cores[0].l1_array.valid_array[1][array_way] ||
      dut.l1_cluster.cores[0].l1_array.state_array[1][array_way] != MESI_I ||
      dut.l1_cluster.cores[0].l1_array.u_data_sram.g_beh.u_sram.mem[{7'd1, array_way, 3'd0}] != store_data ||
      dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "same-line invalidate did not retain priority over E->M store");

  // A non-I snoop metadata write to a missing line is a protocol error.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0C30_0040;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "non-I metadata write to a missing snoop line was not rejected");

  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr = 32'h0C30_1040;
  force dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state = MESI_I;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_valid;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_ready;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_line_addr;
  release dut.l1_cluster.cores[0].l1_array.snoop_meta_write_state;
  if (dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "MESI_I metadata update to a missing snoop line raised protocol_error");

  // A replacement read requires a resident victim. A line-read miss on that
  // interface is rejected by the array's defensive protocol check.
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_array.line_rd_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_array.line_rd_addr = 32'h0C30_2040;
  force dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok = 1'b0;
  if (!dut.l1_cluster.cores[0].l1_array.line_rd_ready)
    $fatal(1, "empty-array replacement read setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_array.line_rd_valid;
  release dut.l1_cluster.cores[0].l1_array.line_rd_addr;
  release dut.l1_cluster.cores[0].l1_array.line_rd_miss_ok;
  if (!dut.l1_cluster.cores[0].l1_array.protocol_error)
    $fatal(1, "L1 array accepted a missing replacement-victim read");

  cov_gap_reset();
  begin : cov_protocol_error_post_reset_recovery
    logic [63:0] rec_wr_ignored;
    logic [63:0] rec_val;
    cpu_access(1, 32'h0C40_0010, 1'b1, 8'hFF, 64'h55AA_CC33_DEAD_BEEF, rec_wr_ignored);
    cpu_access(0, 32'h0C40_0010, 1'b0, 8'h00, 64'h0, rec_val);
    if (rec_val !== 64'h55AA_CC33_DEAD_BEEF ||
        mmio_protocol_error || (|l1_controller_protocol_error) ||
        (|l1_array_protocol_error) || directory_protocol_error ||
        l2_protocol_error || memory_adapter_protocol_error)
      $fatal(1, "post-protocol-error reset recovery failed: data=%016x err=%b%b%b%b%b%b",
             rec_val, mmio_protocol_error, |l1_controller_protocol_error,
             |l1_array_protocol_error, directory_protocol_error,
             l2_protocol_error, memory_adapter_protocol_error);
  end
  $display("PASS: L1 snoop ACK/race, invalid store, E-to-M store, and metadata error paths");
end
