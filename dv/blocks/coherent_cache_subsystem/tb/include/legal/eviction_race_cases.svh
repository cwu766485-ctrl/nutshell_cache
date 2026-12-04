// legal/eviction_race_cases.svh
// CPU traffic only. An L2 eviction races a request for the same line from the
// L1 that holds it; both races hung or fail-stopped the v1.3 RTL. The skew
// between the two CPU requests is swept, and each scenario must observe its
// race at least once, so it cannot pass by missing the window.

// ============================================================
// L2 victim eviction versus the owner L1's PutM of the same line
// ============================================================
begin : legal_l2_victim_vs_putm
  integer race_skew;
  integer stale_putm_seen;
  stale_putm_seen = 0;
  for (race_skew = -8; race_skew < 40; race_skew++) begin
    logic [31:0] victim_line;
    logic [63:0] ignored_data;
    logic both_done;
    evict_race_fill_l2(32'h0A00_0800, victim_line);
    // Core0 owns the next L2 victim in M, as the oldest way of its L1 set.
    // The last line filled sits one L2 way below the victim: reading it from
    // Core1's E copy moves the L2 pointer back to the victim. The other two
    // lines use the same L1 set but different L2 sets.
    cpu_access(0, victim_line + 32'd16, 1'b1, 8'hFF,
               64'hD1E7_0000_0000_0000 | 64'(race_skew + 8), ignored_data);
    expect_reference_word(0, 32'h0A00_0800 + (32'd7 << 15));
    for (int way = 1; way < 3; way++)
      expect_reference_word(0, victim_line ^ (32'(way) << 13));
    evict_race_check_victim(victim_line);
    both_done = 1'b0;
    fork
      begin
        // Core0 replaces the dirty line (PutM); Core1 misses in the full L2
        // set, so the engine evicts the same line.
        evict_race_pair(race_skew, (victim_line ^ 32'h0000_2000) + 32'h0100_0000,
                        1'b0, 64'b0, 32'h0A00_0800 + (32'd8 << 15));
        both_done = 1'b1;
      end
      while (!both_done) begin
        @(negedge clock);
        if (dut.l1_cluster.cores[0].put_stale_q) stale_putm_seen++;
      end
    join
    expect_reference_word(1, victim_line + 32'd16);
    expect_reference_word(0, victim_line + 32'd16);
    if (fatal_error) $fatal(1, "L2 victim versus PutM raised an error, skew=%0d", race_skew);
  end
  if (stale_putm_seen == 0)
    $fatal(1, "no skew made the L2 eviction overtake the owner's PutM");
  $display("PASS: L2 victim eviction overtakes the owner's PutM without deadlock or data loss");
end // legal_l2_victim_vs_putm

// ============================================================
// L2 victim eviction versus a queued Upgrade of the same line
// ============================================================
begin : legal_l2_victim_vs_upgrade
  integer race_skew;
  integer stale_upgrade_seen;
  stale_upgrade_seen = 0;
  for (race_skew = -8; race_skew < 40; race_skew++) begin
    logic [31:0] victim_line;
    logic both_done;
    evict_race_fill_l2(32'h0B00_0840, victim_line);
    expect_reference_word(0, victim_line + 32'd24);
    expect_reference_word(1, victim_line + 32'd24);
    // Sharing the line one way below moves the L2 pointer back to the victim.
    expect_reference_word(0, 32'h0B00_0840 + (32'd7 << 15));
    evict_race_check_victim(victim_line);
    both_done = 1'b0;
    fork
      begin
        // Core0 stores to its S copy (Upgrade); Core1's miss evicts the line.
        evict_race_pair(-race_skew, victim_line + 32'd24, 1'b1,
                        64'h5EED_0000_0000_0000 | 64'(race_skew + 8),
                        32'h0B00_0840 + (32'd8 << 15));
        both_done = 1'b1;
      end
      while (!both_done) begin
        @(negedge clock);
        if (dut.monitor_dir_req_accept_valid &&
            (dut.monitor_dir_req_accept_opcode == REQ_UPGRADE) &&
            (dut.directory_controller.lookup_dir_state == DIR_I))
          stale_upgrade_seen++;
      end
    join
    expect_reference_word(1, victim_line + 32'd24);
    expect_reference_word(0, victim_line + 32'd24);
    if (fatal_error) $fatal(1, "L2 victim versus Upgrade raised an error, skew=%0d", race_skew);
  end
  if (stale_upgrade_seen == 0)
    $fatal(1, "no skew made the L2 eviction overtake a queued Upgrade");
  $display("PASS: an Upgrade overtaken by an L2 victim eviction completes as GetM");
end // legal_l2_victim_vs_upgrade
