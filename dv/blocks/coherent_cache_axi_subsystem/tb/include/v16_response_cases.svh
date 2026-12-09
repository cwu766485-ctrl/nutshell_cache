  task automatic expect_v16_held_response(input int core, input logic [31:0] address,
      input logic write_response, input logic [63:0] expected, input bit cancel);
    logic [TXN_ID_WIDTH-1:0] tid;
    do @(posedge clock); while (!cpu_resp_valid[core]);
    tid = cpu_resp_txn_id[core];
    repeat (5) begin
      if (!cpu_resp_valid[core] || cpu_resp_ready[core] ||
          {cpu_resp_addr[core], cpu_resp_write[core], cpu_resp_txn_id[core], cpu_resp_rdata[core]}
               !== {address, write_response, tid, expected})
        $fatal(1, "Core %0d response did not hold the expected word at %h", core, address);
      @(posedge clock);
    end
    @(negedge clock);
    if (cancel) begin
      reset_axi_case();
      cpu_resp_ready[core] = 1'b1;
    end else begin
      cpu_resp_ready[core] = 1'b1;
      @(posedge clock);
      if (!cpu_resp_valid[core] ||
          {cpu_resp_addr[core], cpu_resp_write[core], cpu_resp_txn_id[core], cpu_resp_rdata[core]}
               !== {address, write_response, tid, expected})
        $fatal(1, "Core %0d held response changed at acceptance", core);
      @(posedge clock);
      if (cpu_resp_valid[core])
        $fatal(1, "Core %0d single request completed twice", core);
    end
  endtask

  task automatic check_v16_response_hold(input int core, input logic [2:0] byte_offset);
    logic [31:0] warm, primary, secondary;
    localparam logic [63:0] DATA = 64'h84ad_2123_5721_efdc;
    int baseline_ar;
    warm = 32'h0120_0080 | 32'(byte_offset);
    primary = 32'h0120_0100 | 32'(byte_offset);
    secondary = 32'h0120_0180 | 32'(byte_offset);
    reset_axi_case();
    cpu_access(core, 1'b0, warm, '0, 1'b1, cold_word(warm));
    repeat (24) @(negedge clock);
    baseline_ar = accepted_ar_count_q;
    cpu_access(core, 1'b0, warm, '0, 1'b1, cold_word(warm));
    if (cpu_latency_samples_q[core][cpu_latency_count_q[core]-1] != 1)
      $fatal(1, "Core %0d unstalled warm load latency changed", core);

    @(negedge clock);
    cpu_resp_ready[core] = 1'b0;
    issue_cpu_request(core, 1'b1, warm, DATA);
    expect_v16_held_response(core, warm, 1'b1, cold_word(warm), 1'b0);
    cpu_access(core, 1'b0, warm, '0, 1'b1, DATA);
    cpu_access(core, 1'b1, warm, DATA, 1'b0, '0);
    if (cpu_latency_samples_q[core][cpu_latency_count_q[core]-1] != 1)
      $fatal(1, "Core %0d unstalled M-hit store latency changed", core);
    if (accepted_ar_count_q != baseline_ar) $fatal(1, "Warm store unexpectedly refilled");

    for (int mode = 0; mode < 2; mode++) begin
      logic [31:0] first_addr, second_addr;
      logic [TXN_ID_WIDTH-1:0] first_id;
      // Prime the secondary in the peer so it can finish while the
      // primary remains blocked on memory.
      if (mode == 1) begin
        cpu_access(1-core, 1'b0, secondary, '0, 1'b1, cold_word(secondary));
        repeat (24) @(negedge clock);
      end
      @(negedge clock);
      cpu_resp_ready[core] = 1'b0;
      hold_read_responses = 1'b1;
      baseline_ar = accepted_ar_count_q;
      issue_cpu_request(core, 1'b0, primary + 32'(mode * 512), '0);
      wait_for_ar_count(baseline_ar + 1);
      issue_cpu_request(core, 1'b0, mode == 0 ? warm : secondary, '0);
      do @(negedge clock); while (!cpu_resp_valid[core]);
      if (cpu_resp_addr[core] != (mode == 0 ? warm : secondary))
        $fatal(1, "The alternate source did not bypass the cold request");
      @(negedge clock);
      hold_read_responses = 1'b0;
      do @(posedge clock); while (!cpu_resp_valid[core]);
      first_addr = cpu_resp_addr[core];
      first_id = cpu_resp_txn_id[core];
      if (mode == 0 && first_addr != warm) $fatal(1, "Expected held HUM source");
      if (mode == 1 && first_addr != secondary) $fatal(1, "Expected secondary before early restart");
      second_addr = primary + 32'(mode * 512);
      for (int cycle = 0; cycle < 150; cycle++) begin
        if (!cpu_resp_valid[core] || cpu_resp_write[core] ||
            {cpu_resp_addr[core], cpu_resp_txn_id[core], cpu_resp_rdata[core]}
              !== {first_addr, first_id, mode == 0 ? DATA : cold_word(first_addr)})
          $fatal(1, "Core %0d selected response changed with two requests pending", core);
        @(posedge clock);
      end
      if (core == 0 ? !dut.cache_core.l1_cluster.cores[0].early_resp_valid_q :
                      !dut.cache_core.l1_cluster.cores[1].early_resp_valid_q)
        $fatal(1, "Core %0d early response did not contend with held source", core);
      @(negedge clock);
      cpu_resp_ready[core] = 1'b1;
      @(posedge clock);
      if (!cpu_resp_valid[core] || cpu_resp_addr[core] != first_addr ||
          cpu_resp_txn_id[core] != first_id)
        $fatal(1, "Held response did not retire first");
      @(posedge clock);
      if (!cpu_resp_valid[core] || cpu_resp_write[core] || cpu_resp_addr[core] != second_addr ||
          cpu_resp_rdata[core] != cold_word(second_addr) || cpu_resp_txn_id[core] == first_id)
        $fatal(1, "Early restart lost its payload or ID while waiting");
      repeat (4) begin
        @(posedge clock);
        if (cpu_resp_valid[core]) $fatal(1, "Response retired twice");
      end
    end

    @(negedge clock);
    cpu_resp_ready[core] = 1'b0;
    issue_cpu_request(core, 1'b1, warm, ~DATA);
    expect_v16_held_response(core, warm, 1'b1, DATA, 1'b1);
    cpu_access(core, 1'b0, warm, '0, 1'b1, cold_word(warm));
    if (fatal_error) $fatal(1, "Response hold scenario entered fail-stop");
    $display("PASS: Core %0d store payload, response competition, reset and warm read latency", core);
  endtask
