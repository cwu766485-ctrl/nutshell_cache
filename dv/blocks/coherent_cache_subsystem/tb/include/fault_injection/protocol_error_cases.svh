// fault_injection/protocol_error_cases.svh
// Fault injection scenarios; defensive_branch_cases.svh continues them.

 // cov_snp_meta_write

// ============================================================
// --- Force-injection tests (6-18) ---
// Each block:
//   (a) asserts reset
//   (b) forces a register to an invalid / error-triggering value
//   (c) releases reset so the DUT starts with that value
//   (d) waits one cycle for the FSM default/error branch to fire
//   (e) verifies the error was latched
//   (f) resets again for the next test
//
// Forcing AFTER reset-de-assert keeps invariant checkers from
// seeing the bad state longer than necessary.
// ============================================================

// 6. DualL1MesiCluster REPLACE_CHECK (dead state) + inner default
//    Covers lines 662-679.
//    Force replace_state_q[core 0] to REPLACE_CHECK (4'd1) with
//    replace_state_int forced to each of MESI_S, MESI_E, MESI_M,
//    and MESI_I (inner default).  request_needs_replace is forced
//    to 1 by overriding lookup_hit to 0 and replace_valid to 1.
begin : cov_replace_check
  integer rc_cycle;
  logic [3:0] expected_replace_state;

  for (rc_cycle = 0; rc_cycle < 4; rc_cycle++) begin : rc_cases
    cov_gap_reset();
    case (rc_cycle)
      0, 1: expected_replace_state = 4'd11; // REPLACE_EARLY_INV
      2: expected_replace_state = 4'd2;     // REPLACE_SEND_PUT
      default: expected_replace_state = 4'd10; // REPLACE_ERROR
    endcase
    @(negedge clock);
    // Deposit the dead REPLACE_CHECK value so its clocked branch can update it.
    dut.l1_cluster.cores[0].replace_state_q = 4'd1;
    // Force request_needs_replace conditions: !lookup_hit && replace_valid
    force dut.l1_cluster.cores[0].lookup_hit = 1'b0;
    force dut.l1_cluster.replace_valid[0]    = 1'b1;
    // Force replace_state_int to cycle through MESI_S(1)/MESI_E(2)/MESI_M(3)/MESI_I(0)
    case (rc_cycle)
      0: force dut.l1_cluster.cores[0].replace_state_int = 2'b01; // MESI_S
      1: force dut.l1_cluster.cores[0].replace_state_int = 2'b10; // MESI_E
      2: force dut.l1_cluster.cores[0].replace_state_int = 2'b11; // MESI_M
      3: force dut.l1_cluster.cores[0].replace_state_int = 2'b00; // MESI_I → default
    endcase
    @(posedge clock);
    @(negedge clock);
    release dut.l1_cluster.cores[0].lookup_hit;
    release dut.l1_cluster.replace_valid[0];
    release dut.l1_cluster.cores[0].replace_state_int;
    if (dut.l1_cluster.cores[0].replace_state_q !== expected_replace_state ||
        dut.l1_cluster.cores[0].replace_protocol_error_q !== (rc_cycle == 3))
      $fatal(1, "REPLACE_CHECK victim state=%0d error=%b case=%0d expected_state=%0d",
             dut.l1_cluster.cores[0].replace_state_q,
             dut.l1_cluster.cores[0].replace_protocol_error_q,
             rc_cycle, expected_replace_state);
    cov_gap_reset();
  end
  $display("PASS: DualL1MesiCluster REPLACE_CHECK force-injection covered (all 4 inner cases)");
end // cov_dir_fsm_default

// 13. DirectoryController REQ_GETS/GETM/PUTM with invalid lookup_dir_state
//     The GETS/GETM defaults and PUTM's invalid-metadata guard report errors.
begin : cov_dir_lookup_invalid
  // --- REQ_GETS with invalid lookup (lines 259-262) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0110_0000, 4'h1);
  cov_expect_directory_error(4'd2, "GETS with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_GETS invalid lookup_dir_state covered");

  // --- REQ_GETM with invalid lookup (lines 320-323) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0120_0000, 4'h2);
  cov_expect_directory_error(4'd2, "GETM with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_GETM invalid lookup_dir_state covered");

  // --- REQ_PUTM with invalid lookup metadata (lines 448-451) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTM, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0130_0000, 4'h3);
  cov_expect_directory_error(4'd7, "PUTM with invalid directory state");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTM invalid lookup metadata covered");
end // cov_dir_lookup_invalid

// The case default handles opcodes outside the protocol enum. An invalid
// directory-state encoding with a valid opcode takes that opcode's own guard.
begin : cov_dir_invalid_opcode
  cov_gap_reset();
  cov_issue_directory_request(request_opcode_t'(3'b111), DIR_I,
                              2'b00, 1'b0, 1'b0, 32'h0138_0000, 4'hC);
  cov_expect_directory_error(4'd2, "unknown request opcode");
  cov_gap_reset();
  $display("PASS: DirectoryController invalid request opcode default covered");
end // cov_directory_error_context_toggle

// 14. DirectoryController REQ_PUTS on E-owner (lines 405-418)
//     Force req_opcode to REQ_PUTS (3'd2) while lookup shows DIR_U
//     with the requesting core as owner.
begin : cov_dir_puts_on_e
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_U, 2'b00, 1'b0, 1'b0,
                              32'h0140_0000, 4'h4);
  cov_expect_directory_error(4'd5, "PUTS from an exclusive owner");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTS-on-E owner error path covered");
end // cov_dir_puts_on_e

// REQ_PUTS from a non-owner while metadata is DIR_U is a stale Put: the
// snapshot is committed unchanged. A PutS to DIR_I is an idempotent retirement and commits a PUT_ACK.
begin : cov_dir_puts_owner_and_invalid_line
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTS, DIR_U, 2'b00, 1'b1, 1'b0,
                              32'h0148_0000, 4'hD);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.next_dir_state_q != DIR_U ||
      !dut.directory_controller.contexts[0].context_i.next_owner_q ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_PUT_ACK)
    $fatal(1, "stale PutS did not keep the other core's ownership");
  cov_gap_reset();

  cov_issue_directory_request(REQ_PUTS, DIR_I, 2'b00, 1'b0, 1'b0,
                              32'h0149_0000, 4'hE);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_PUT_ACK ||
      dut.directory_controller.contexts[0].context_i.grant_has_data_q)
    $fatal(1, "PUTS against DIR_I did not enter the checked PUT_ACK commit path");
  cov_gap_reset();

  cov_issue_directory_request(REQ_PUTS, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h014A_0000, 4'hF);
  cov_expect_directory_error(4'd5, "PUTS with invalid directory state");
  cov_gap_reset();

  // A PutM whose line is absent or owned by the other core is stale as well.
  cov_issue_directory_request(REQ_PUTM, DIR_U, 2'b00, 1'b1, 1'b0,
                              32'h014B_0000, 4'h1);
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd5 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.next_dir_state_q != DIR_U ||
      !dut.directory_controller.contexts[0].context_i.next_owner_q)
    $fatal(1, "stale PutM did not keep the other core's ownership");
  cov_gap_reset();
  $display("PASS: DirectoryController stale PUTS and DIR_I commit covered");
end // cov_dir_puts_owner_and_invalid_line

// 15. DirectoryController REQ_PUTE with wrong dir_state (lines 430-435)
//     E-owner PutE is legal only when dir_state==DIR_U or DIR_I.
//     Force l2_lookup_state = DIR_S (1) during PutE acceptance.
begin : cov_dir_pute_wrong_state
  cov_gap_reset();
  cov_issue_directory_request(REQ_PUTE, DIR_S, 2'b01, 1'b0, 1'b0,
                              32'h0150_0000, 4'h5);
  cov_expect_directory_error(4'd6, "PUTE with shared directory metadata");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_PUTE wrong dir_state covered");
end // cov_dir_pute_invalid_line

// 16. DirectoryController wrong snoop response opcodes (lines 515-531)
//     (a) SNOOP_READ: undefined RSP (2'b11) triggers error path (515-519)
//     (b) SNOOP_INV+must_be_data: undefined RSP triggers error path (520-525)
//     (c) SNOOP_INV+!must_be_data: RSP_ACK (not INV_ACK) triggers error (526-531)
//     Recovery path (494-505) is covered by test #26.
begin : cov_dir_bad_snoop_rsp
  logic dbr_target;
  logic [TXN_ID_WIDTH-1:0] dbr_txn;

  // --- (a) SNOOP_READ + undefined RSP → error (515-519) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0160_0000, 4'h6);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "SnoopRead invalid response");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = 2'b11;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  cov_expect_directory_error(4'd8, "SnoopRead invalid response");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_READ error path (515-519) covered");

  // --- (b) SNOOP_INV+must_be_data + undefined RSP → error (520-525) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0170_0000, 4'h7);
  cov_wait_directory_snoop(1'b1, SNOOP_INVALIDATE, "Invalidate data response");
  dbr_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  dbr_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = dbr_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = dbr_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = 2'b11;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  cov_expect_directory_error(4'd10, "Invalidate expected-data invalid response");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_INV must_be_data error (520-525) covered");

  // --- (c) SNOOP_INV+!must_be_data: RSP_ACK (not INV_ACK) → error (526-531) ---
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETM, DIR_S, 2'b01, 1'b0, 1'b1,
                              32'h0180_0000, 4'h8);
  cov_wait_directory_snoop(1'b0, SNOOP_INVALIDATE, "Invalidate ACK mismatch");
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
  cov_expect_directory_error(4'd11, "Invalidate ACK mismatch");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_INV !must_be_data error (526-531) covered");
end // cov_dir_bad_snoop_rsp

// 17. SharedL2DirectoryArray protocol_error (lines 337-338, 351-352)
//     line 337: !line_wr_hit && !line_wr_free_found → force no-room scenario
//     line 351: line_wr_addr change mid-burst OR last-beat mismatch
begin : cov_l2_protocol_error
  logic [31:0] l2_branch_addr;

  cov_gap_reset();
  l2_branch_addr = 32'h0D40_0040;
  // A U entry cannot carry sharers. Exercise the malformed metadata interface
  // and confirm the array rejects it without synthesizing an internal error.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_U;
  force dut.l2_array.dir_write_sharers = 2'b01;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 rejected-metadata setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 accepted a DIR_U metadata entry with sharers");
  cov_gap_reset();

  // An accepted invalidation of a live directory entry must be rejected.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_U;
  force dut.l2_array.dir_write_sharers = 2'b00;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 live-entry setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  force dut.l2_array.entry_invalidate_valid = 1'b1;
  force dut.l2_array.entry_invalidate_line_addr = l2_branch_addr;
  #1;
  if (!dut.l2_array.entry_invalidate_ready)
    $fatal(1, "L2 live-entry invalidation was not accepted");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.entry_invalidate_valid;
  release dut.l2_array.entry_invalidate_line_addr;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 invalidated a directory entry before it reached DIR_I");
  cov_gap_reset();

  // DIR_I with no sharers or owner is the required state before invalidation.
  // Clearing an absent line (a stale Put commit) is dropped, so the entry is
  // created as owned first and then cleared, as in a real eviction.
  @(negedge clock);
  force dut.l2_array.dir_write_valid = 1'b1;
  force dut.l2_array.dir_write_line_addr = l2_branch_addr;
  force dut.l2_array.dir_write_state = DIR_I;
  force dut.l2_array.dir_write_sharers = 2'b00;
  force dut.l2_array.dir_write_owner_id = 1'b0;
  #1;
  if (!dut.l2_array.dir_write_ready)
    $fatal(1, "L2 absent-line DIR_I write was not ready");
  @(posedge clock);
  @(negedge clock);
  if (dut.l2_array.protocol_error ||
      dut.l2_array.valid_array[l2_branch_addr[6 +: 9]][7])
    $fatal(1, "L2 allocated an entry for an absent-line DIR_I write");
  force dut.l2_array.dir_write_state = DIR_U;
  @(posedge clock);
  @(negedge clock);
  if (!dut.l2_array.valid_array[l2_branch_addr[6 +: 9]][7])
    $fatal(1, "L2 did not allocate the owned entry to clear");
  force dut.l2_array.dir_write_state = DIR_I;
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.dir_write_valid;
  release dut.l2_array.dir_write_line_addr;
  release dut.l2_array.dir_write_state;
  release dut.l2_array.dir_write_sharers;
  release dut.l2_array.dir_write_owner_id;
  force dut.l2_array.entry_invalidate_valid = 1'b1;
  force dut.l2_array.entry_invalidate_line_addr = l2_branch_addr;
  #1;
  if (!dut.l2_array.entry_invalidate_ready)
    $fatal(1, "L2 DIR_I invalidation was not accepted");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.entry_invalidate_valid;
  release dut.l2_array.entry_invalidate_line_addr;
  if (dut.l2_array.protocol_error ||
      dut.l2_array.valid_array[l2_branch_addr[6 +: 9]][7])
    $fatal(1, "L2 did not invalidate a clean DIR_I entry");
  cov_gap_reset();

  // The first accepted beat cannot also terminate a full-line refill.
  @(negedge clock);
  force dut.l2_array.line_wr_valid = 1'b1;
  force dut.l2_array.line_wr_addr = l2_branch_addr;
  force dut.l2_array.line_wr_dirty = 1'b0;
  force dut.l2_array.line_wr_beat_idx = 3'd0;
  force dut.l2_array.line_wr_data = 64'hA5A5_5A5A_C3C3_3C3C;
  force dut.l2_array.line_wr_last = 1'b1;
  #1;
  if (!dut.l2_array.line_wr_ready)
    $fatal(1, "L2 first-beat-LAST setup was not ready");
  @(posedge clock);
  @(negedge clock);
  release dut.l2_array.line_wr_valid;
  release dut.l2_array.line_wr_addr;
  release dut.l2_array.line_wr_dirty;
  release dut.l2_array.line_wr_beat_idx;
  release dut.l2_array.line_wr_data;
  release dut.l2_array.line_wr_last;
  if (!dut.l2_array.protocol_error)
    $fatal(1, "L2 array accepted LAST on the first line-write beat");
  cov_gap_reset();
  $display("PASS: SharedL2DirectoryArray rejects malformed writes and invalidations");
end // cov_l2_protocol_error

// 18. MesiL1Controller snoop beat order error (lines 438-441)
//     Force snoop_array_beat_idx to wrong value mid-stream.
begin : cov_snoop_beat_error
  integer sbe_wait;
  logic [63:0] sbe_rd;

  cov_gap_reset();
  // Get core 0 to M-state so it will respond with 8 data beats on a snoop
  cpu_access(0, 32'h0190_0000, 1'b1, 8'hFF, 64'hDEAD, sbe_rd);
  @(negedge clock);
  force dut.snoop_data_ready_core[0] = 1'b0;
  // Core 1 reads → triggers SNOOP_READ on core 0, which must stream data
  cpu_issue_only(1, 32'h0190_0000, 1'b0, 8'h00, 64'b0);
  // Wait for snoop data to start streaming (SNP_SEND_DATA)
  for (sbe_wait = 0; sbe_wait < 400; sbe_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q == 3'd3 /*SNP_SEND_DATA*/)
      break;
  end
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd3)
    $fatal(1, "snoop_beat_error: did not reach SNP_SEND_DATA");
  // Keep the first beat at index zero. The first transfer establishes the
  // expected next index, then the repeated index triggers the order check.
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx = 3'd0;
  force dut.l1_cluster.cores[0].l1_controller.snoop_array_data_valid = 1'b1;
  release dut.snoop_data_ready_core[0];
  for (sbe_wait = 0; sbe_wait < 4; sbe_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q == 3'd5 /*SNP_ERROR*/)
      break;
  end
  if (dut.l1_cluster.cores[0].l1_controller.snoop_state_q != 3'd5 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "snoop_beat_error: malformed beat did not latch SNP_ERROR");
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_beat_idx;
  release dut.l1_cluster.cores[0].l1_controller.snoop_array_data_valid;
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop beat order error force-injection covered");
end // cov_snoop_beat_error

// ============================================================
// 19. MesiL1Controller CPU hit on MESI_I (lines 261-263)
// ============================================================
begin : cov_cpu_hit_mesi_i
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.cpu_req_hit        = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state = 2'b00; // MESI_I
  cpu_req_valid[0] = 1'b1;
  cpu_req_addr[0]  = 32'h0200_0000;
  cpu_req_write[0] = 1'b0;
  #1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.cpu_req_hit;
  release dut.l1_cluster.cores[0].l1_controller.cpu_req_line_state;
  cpu_req_valid[0] = 1'b0;
  if (!dut.l1_cluster.cores[0].l1_controller.protocol_error ||
      dut.l1_cluster.cores[0].controller_cpu_state != 3'd6)
    $fatal(1, "MESI_I reported as a hit did not enter the checked CPU_ERROR state");
  cov_gap_reset();
  $display("PASS: MesiL1Controller CPU hit on MESI_I covered");
end

// ============================================================
// 20. MesiL1Controller GRANT_PUT_ACK in CPU_WAIT_GRANT (lines 294-296)
// ============================================================
begin : cov_grant_put_ack_in_wait
  integer gpw_wait;
  logic [TXN_ID_WIDTH-1:0] gpw_txn;
  cov_gap_reset();
  stall_mem_rd_req = 1'b1;
  cpu_issue_only(0, 32'h0210_0000, 1'b0, 8'h00, 64'b0);
  for (gpw_wait = 0; gpw_wait < 200; gpw_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd2)
    $fatal(1, "grant_put_ack: core 0 did not reach CPU_WAIT_GRANT");
  @(negedge clock);
  gpw_txn = dut.l1_cluster.cores[0].l1_controller.cpu_txn_q;
  force dut.l1_cluster.cores[0].l1_controller.grant_valid  = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.grant_opcode = GRANT_PUT_ACK;
  force dut.l1_cluster.cores[0].l1_controller.grant_txn_id = gpw_txn;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.grant_valid;
  release dut.l1_cluster.cores[0].l1_controller.grant_opcode;
  release dut.l1_cluster.cores[0].l1_controller.grant_txn_id;
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd6 ||
      !dut.l1_cluster.cores[0].l1_controller.protocol_error)
    $fatal(1, "grant_put_ack: state=%0d error=%b opcode=%0d valid=%b ready=%b",
           dut.l1_cluster.cores[0].controller_cpu_state,
           dut.l1_cluster.cores[0].l1_controller.protocol_error,
           dut.l1_cluster.cores[0].l1_controller.grant_opcode,
           dut.l1_cluster.cores[0].l1_controller.grant_valid,
           dut.l1_cluster.cores[0].l1_controller.grant_ready);
  stall_mem_rd_req = 1'b0;
  cov_gap_reset();
  $display("PASS: MesiL1Controller GRANT_PUT_ACK in CPU_WAIT_GRANT covered");
end

// ============================================================
// 21. MesiL1Controller malformed refill beat (lines 317-321)
// ============================================================
begin : cov_malformed_refill
  integer mrf_wait;
  cov_gap_reset();
  stall_mem_rd_req = 1'b1;
  cpu_issue_only(0, 32'h0220_0000, 1'b0, 8'h00, 64'b0);
  for (mrf_wait = 0; mrf_wait < 200; mrf_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd2) break;
  end
  stall_mem_rd_req = 1'b0;
  for (mrf_wait = 0; mrf_wait < 400; mrf_wait++) begin
    @(posedge clock);
    if (dut.l1_cluster.cores[0].controller_cpu_state == 3'd3 &&
        dut.l1_cluster.cores[0].l1_controller.refill_count_q != 3'd0) break;
  end
  if (dut.l1_cluster.cores[0].controller_cpu_state != 3'd3)
    $fatal(1, "malformed_refill: did not reach CPU_REFILL with count>0");
  @(negedge clock);
  force dut.grant_data_beat_idx_core[0] = 3'd0;  // wrong order
  force dut.grant_data_valid_core[0]    = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.grant_data_beat_idx_core[0];
  release dut.grant_data_valid_core[0];
  cov_gap_reset();
  $display("PASS: MesiL1Controller malformed refill beat covered");
end

// ============================================================
// 23. MesiL1Controller snoop unknown opcode (lines 403-404)
// ============================================================
begin : cov_snoop_unknown_opcode
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.cores[0].l1_controller.snoop_valid = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_opcode = 2'b11;
  force dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit = 1'b1;
  force dut.l1_cluster.cores[0].l1_controller.snoop_line_state = MESI_S;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.cores[0].l1_controller.snoop_valid;
  release dut.l1_cluster.cores[0].l1_controller.snoop_opcode;
  release dut.l1_cluster.cores[0].l1_controller.snoop_tag_hit;
  release dut.l1_cluster.cores[0].l1_controller.snoop_line_state;
  if (!dut.l1_cluster.cores[0].l1_controller.protocol_error ||
      dut.l1_cluster.cores[0].controller_snoop_state != 3'd0)
    $fatal(1, "snoop_unknown_opcode: reserved opcode did not latch protocol_error");
  cov_gap_reset();
  $display("PASS: MesiL1Controller snoop unknown opcode covered");
end

// ============================================================
// 24. DualL1MesiCluster inner replace error at accept (lines 626-628)
// ============================================================
begin : cov_replace_accept_error
  cov_gap_reset();
  @(negedge clock);
  force dut.l1_cluster.replace_valid[0]  = 1'b1;
  force dut.l1_cluster.cores[0].lookup_hit        = 1'b0;
  force dut.l1_cluster.cores[0].replace_state_int = 2'b00; // MESI_I → inner default
  cpu_req_valid[0] = 1'b1;
  cpu_req_addr[0]  = 32'h0250_0000;
  cpu_req_write[0] = 1'b0;
  #1;
  @(posedge clock);
  @(negedge clock);
  release dut.l1_cluster.replace_valid[0];
  release dut.l1_cluster.cores[0].lookup_hit;
  release dut.l1_cluster.cores[0].replace_state_int;
  cpu_req_valid[0] = 1'b0;
  if (!dut.l1_cluster.cores[0].replace_protocol_error_q ||
      dut.l1_cluster.cores[0].replace_state_q != 4'd10)
    $fatal(1, "invalid replacement victim did not enter REPLACE_ERROR");
  cov_gap_reset();
  $display("PASS: DualL1MesiCluster inner replace error (626-628) covered");
end

// ============================================================
// 25. DirectoryController REQ_UPGRADE errors (lines 374-386)
// ============================================================
begin : cov_dir_upgrade_errors
  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, DIR_I, 2'b00, 1'b0, 1'b0,
                              32'h0260_0000, 4'h9);
  // Legal stale Upgrade (L2-victim eviction won the race): served as GetM.
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      dut.directory_controller.contexts[0].context_i.grant_opcode_q != GRANT_DATA_M ||
      !dut.directory_controller.contexts[0].context_i.grant_has_data_q)
    $fatal(1, "stale Upgrade on DIR_I was not recovered as a refill with DataM");
  cov_gap_reset();
  $display("PASS: DirectoryController stale REQ_UPGRADE + DIR_I refill path covered");

  cov_gap_reset();
  cov_issue_directory_request(REQ_UPGRADE, 2'd3, 2'b00, 1'b0, 1'b0,
                              32'h0270_0000, 4'hA);
  cov_expect_directory_error(4'd2, "UPGRADE with invalid lookup encoding");
  cov_gap_reset();
  $display("PASS: DirectoryController REQ_UPGRADE invalid dir_state covered");
end

// ============================================================
// 26. DirectoryController ACK recovery (lines 494-505)
//     SNOOP_READ → RSP_ACK triggers retry-from-L2 path
// ============================================================
begin : cov_dir_snoop_ack_recovery
  logic sar_target;
  logic [TXN_ID_WIDTH-1:0] sar_txn;
  cov_gap_reset();
  cov_issue_directory_request(REQ_GETS, DIR_U, 2'b00, 1'b0, 1'b1,
                              32'h0280_0000, 4'hB);
  cov_wait_directory_snoop(1'b1, SNOOP_READ, "SnoopRead ACK recovery");
  sar_target = dut.directory_controller.contexts[0].context_i.current_target_q;
  sar_txn = dut.directory_controller.contexts[0].context_i.txn_id_q;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id = sar_target;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id = sar_txn;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode = SNOOP_RSP_ACK;
  force dut.directory_controller.contexts[0].context_i.snoop_rsp_valid = 1'b1;
  @(posedge clock);
  @(negedge clock);
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_src_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_txn_id;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_opcode;
  release dut.directory_controller.contexts[0].context_i.snoop_rsp_valid;
  if (dut.directory_controller.contexts[0].context_i.state_q != 4'd1 ||
      dut.directory_controller.contexts[0].context_i.protocol_error ||
      !dut.directory_controller.contexts[0].context_i.line_xfer_start_valid)
    $fatal(1, "SnoopRead ACK did not enter retry-from-L2 recovery");
  cov_gap_reset();
  $display("PASS: DirectoryController SNOOP_READ ACK recovery (494-505) covered");
end
