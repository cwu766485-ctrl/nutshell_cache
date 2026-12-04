  // Random legal traffic through LineMemoryAxi4Adapter: up to four reads and
  // four writes in flight, all 16 IDs, full-range line addresses, random
  // backpressure, out-of-order R and B, and OKAY/EXOKAY/SLVERR/DECERR
  // responses. Every beat is checked against a per-ID model.
  function automatic logic [63:0] line_word(input logic [31:0] addr, input integer beat);
    return {~addr, addr} ^ (64'h0101_0101_0101_0101 * 64'(beat + 1));
  endfunction

  task automatic test_random_outstanding(input integer reads, input integer writes);
    logic rd_active [0:15], rd_issued [0:15], rd_drain [0:15];
    logic [31:0] rd_addr [0:15];
    integer rd_beat [0:15];
    logic wr_active [0:15], wr_w_done [0:15];
    logic [31:0] wr_addr [0:15];
    integer wr_fill [0:15];
    logic [3:0] ar_queue [$], aw_queue [$], w_queue [$];
    integer rd_started, rd_done, wr_started, wr_done, w_beat, cycle, rd_errors, wr_errors;
    logic [3:0] pick;
    logic rd_req_fire, ar_fire, r_fire, line_r_fire;
    logic wr_req_fire, wr_data_fire, aw_fire, w_fire, b_fire;
    rd_active = '{default: 1'b0}; rd_issued = '{default: 1'b0}; rd_drain = '{default: 1'b0};
    wr_active = '{default: 1'b0}; wr_w_done = '{default: 1'b0};
    rd_beat = '{default: 0}; wr_fill = '{default: 0};
    rd_started = 0; rd_done = 0; wr_started = 0; wr_done = 0; w_beat = 0;
    rd_errors = 0; wr_errors = 0;
    for (cycle = 0; (rd_done < reads) || (wr_done < writes); cycle++) begin
      if (cycle > 200 * (reads + writes))
        $fatal(1, "random adapter traffic hung: reads %0d/%0d writes %0d/%0d",
               rd_done, reads, wr_done, writes);
      @(negedge clock);
      // Each VALID stays up with a stable payload until its handshake.
      if (!line_rd_req_valid && (rd_started < reads) && ($urandom_range(3) != 0)) begin
        pick = 4'($urandom);
        if (!rd_active[pick]) begin
          line_rd_req_valid = 1'b1; line_rd_req_id = pick;
          line_rd_req_addr = {26'($urandom), 6'b0};
        end
      end
      if (!axi_rvalid) begin
        pick = 4'($urandom);
        if (rd_active[pick] && rd_issued[pick]) begin
          axi_rvalid = 1'b1; axi_rid = pick;
          axi_rdata = line_word(rd_addr[pick], rd_beat[pick]);
          axi_rlast = (rd_beat[pick] == 7);
          axi_rresp = ($urandom_range(31) == 0) ? 2'($urandom_range(3)) : 2'b00;
        end
      end
      if (!line_wr_req_valid && (wr_started < writes) && ($urandom_range(3) != 0)) begin
        pick = 4'($urandom);
        if (!wr_active[pick]) begin
          line_wr_req_valid = 1'b1; line_wr_req_id = pick;
          line_wr_req_addr = {26'($urandom), 6'b0};
        end
      end
      if (!line_wr_data_valid) begin
        pick = 4'($urandom);
        if (wr_active[pick] && (wr_fill[pick] < 8)) begin
          line_wr_data_valid = 1'b1; line_wr_data_id = pick;
          line_wr_data_beat = 3'(wr_fill[pick]);
          line_wr_data = line_word(wr_addr[pick], wr_fill[pick]);
          line_wr_data_last = (wr_fill[pick] == 7);
        end
      end
      if (!axi_bvalid) begin
        pick = 4'($urandom);
        if (wr_active[pick] && wr_w_done[pick]) begin
          axi_bvalid = 1'b1; axi_bid = pick;
          axi_bresp = ($urandom_range(3) == 0) ? 2'($urandom_range(3)) : 2'b00;
        end
      end
      // Address channels stall long enough for all four slots to fill.
      axi_arready = ($urandom_range(7) == 0); axi_awready = ($urandom_range(7) == 0);
      axi_wready = ($urandom_range(2) != 0);
      line_rd_data_ready = ($urandom_range(3) != 0);
      line_wr_rsp_ready = ($urandom_range(3) != 0);
      #1;
      rd_req_fire = line_rd_req_valid && line_rd_req_ready;
      ar_fire = axi_arvalid && axi_arready;
      r_fire = axi_rvalid && axi_rready;
      line_r_fire = line_rd_data_valid && line_rd_data_ready;
      wr_req_fire = line_wr_req_valid && line_wr_req_ready;
      wr_data_fire = line_wr_data_valid && line_wr_data_ready;
      aw_fire = axi_awvalid && axi_awready;
      w_fire = axi_wvalid && axi_wready;
      b_fire = axi_bvalid && axi_bready;
      if (ar_fire && ((ar_queue.size() == 0) || (axi_arid != ar_queue[0]) ||
                      (axi_araddr != rd_addr[axi_arid])))
        $fatal(1, "random AR id=%0d addr=%08x is not the oldest request", axi_arid, axi_araddr);
      if (line_rd_data_valid != (axi_rvalid && !rd_drain[axi_rid]))
        $fatal(1, "random R beat was dropped or invented, id=%0d", axi_rid);
      if (line_rd_data_valid &&
          ((line_rd_data_id != axi_rid) || (line_rd_data_beat != 3'(rd_beat[axi_rid])) ||
           (line_rd_data != line_word(rd_addr[axi_rid], rd_beat[axi_rid])) ||
           (line_rd_data_error != (axi_rresp != 2'b00)) ||
           (line_rd_data_last != ((rd_beat[axi_rid] == 7) || (axi_rresp != 2'b00)))))
        $fatal(1, "random read data mismatch id=%0d beat=%0d", axi_rid, rd_beat[axi_rid]);
      if (line_r_fire != (r_fire && !rd_drain[axi_rid]))
        $fatal(1, "random R handshake differs between AXI and line side");
      if (aw_fire && ((aw_queue.size() == 0) || (axi_awid != aw_queue[0]) ||
                      (axi_awaddr != wr_addr[axi_awid])))
        $fatal(1, "random AW id=%0d addr=%08x is not the oldest request", axi_awid, axi_awaddr);
      if (w_fire && ((w_queue.size() == 0) ||
                     (axi_wdata != line_word(wr_addr[w_queue[0]], w_beat)) ||
                     (axi_wlast != (w_beat == 7))))
        $fatal(1, "random W beat %0d mismatch", w_beat);
      if (line_wr_rsp_valid != axi_bvalid)
        $fatal(1, "random B response was dropped or invented, id=%0d", axi_bid);
      if (b_fire && ((line_wr_rsp_id != axi_bid) || (line_wr_rsp_error != (axi_bresp != 2'b00))))
        $fatal(1, "random B response mismatch id=%0d", axi_bid);
      tick();
      if (rd_req_fire) begin
        rd_active[line_rd_req_id] = 1'b1; rd_issued[line_rd_req_id] = 1'b0;
        rd_drain[line_rd_req_id] = 1'b0; rd_beat[line_rd_req_id] = 0;
        rd_addr[line_rd_req_id] = line_rd_req_addr;
        ar_queue.push_back(line_rd_req_id);
        rd_started++; line_rd_req_valid = 1'b0;
      end
      if (ar_fire) rd_issued[ar_queue.pop_front()] = 1'b1;
      if (r_fire) begin
        // After an error beat the rest of the AXI burst is drained silently.
        if (!rd_drain[axi_rid] && (axi_rresp != 2'b00)) begin
          rd_drain[axi_rid] = 1'b1; rd_errors++;
        end
        rd_beat[axi_rid]++;
        if (rd_beat[axi_rid] == 8) begin rd_active[axi_rid] = 1'b0; rd_done++; end
        axi_rvalid = 1'b0;
      end
      if (wr_req_fire) begin
        wr_active[line_wr_req_id] = 1'b1; wr_w_done[line_wr_req_id] = 1'b0;
        wr_fill[line_wr_req_id] = 0; wr_addr[line_wr_req_id] = line_wr_req_addr;
        aw_queue.push_back(line_wr_req_id); w_queue.push_back(line_wr_req_id);
        wr_started++; line_wr_req_valid = 1'b0;
      end
      if (wr_data_fire) begin wr_fill[line_wr_data_id]++; line_wr_data_valid = 1'b0; end
      if (aw_fire) void'(aw_queue.pop_front());
      if (w_fire) begin
        w_beat++;
        if (w_beat == 8) begin wr_w_done[w_queue.pop_front()] = 1'b1; w_beat = 0; end
      end
      if (b_fire) begin
        if (axi_bresp != 2'b00) wr_errors++;
        wr_active[axi_bid] = 1'b0; wr_done++; axi_bvalid = 1'b0;
      end
    end
    @(negedge clock);
    axi_arready = 1'b0; axi_awready = 1'b0; axi_wready = 1'b0;
    line_rd_data_ready = 1'b0; line_wr_rsp_ready = 1'b0; axi_rresp = 2'b00; axi_bresp = 2'b00;
    if (adapter_protocol_error)
      $fatal(1, "legal random traffic raised adapter protocol_error");
    if ((rd_errors == 0) || (wr_errors == 0))
      $fatal(1, "random traffic exercised no error responses");
    $display("PASS: random outstanding AXI traffic, %0d reads %0d writes, %0d/%0d error responses",
             reads, writes, rd_errors, wr_errors);
  endtask

  // Counter values are preset, as in the wrap test, because reaching the high
  // bits by counting takes 2^32 events. Reads go through APB.
  task automatic test_csr_read_data_bits;
    logic [31:0] value [0:5];
    for (integer round = 0; round < 32; round++) begin
      foreach (value[i]) value[i] = $urandom;
      @(negedge clock);
      csr.hit_count_q = value[0];
      csr.miss_count_q = value[1];
      csr.snoop_count_q = value[2];
      csr.dirty_writeback_count_q = value[3];
      csr.access_cycle_count_q = value[4];
      csr.completed_access_count_q = value[5];
      apb_read(32'h00, value[0]);
      apb_read(32'h04, value[1]);
      apb_read(32'h08, value[2]);
      apb_read(32'h0c, value[3]);
      apb_read(32'h14, value[4]);
      apb_read(32'h18, value[5]);
    end
    $display("PASS: APB returns every bit of every performance counter");
  endtask
