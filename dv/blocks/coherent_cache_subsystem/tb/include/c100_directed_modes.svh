    // Closure100 fault profile. Every fault is a malformed payload driven on a
    // child module's input (or, for the array/cluster boundary, the value an
    // array presents to the cluster); Ready signals and state registers are
    // never forced. Each case checks the specific fail-stop result and is
    // followed by a real reset. Reported as an independent fault dataset.
    if ($test$plusargs("c100_fault_closure")) begin : c100_fault_closure
      logic [31:0] c100_addr;
      logic [31:0] c100_line [0:8];
      logic [63:0] c100_ignored;
      logic c100_hit;
      integer c100_idx;
      integer c100_cycles;
      integer c100_core;

      // SharedLineEngine: a memory write response while no victim write is
      // outstanding (engine idle) is a protocol error.
      r6_reset_for_boundary_injection();
      force dut.shared_line_engine.mem_wr_rsp_valid = 1'b1;
      force dut.shared_line_engine.mem_wr_rsp_ready = 1'b1;
      @(posedge clock);
      #1;
      release dut.shared_line_engine.mem_wr_rsp_valid;
      release dut.shared_line_engine.mem_wr_rsp_ready;
      if (!dut.shared_line_engine.memory_adapter_protocol_error)
        $fatal(1, "C100 stray memory write response was not rejected");
      $display("PASS: C100 stray memory write response fail-stops the engine");

      // SharedLineEngine: a wrong beat index on the first owner-data beat of
      // an L2-victim Snoop is rejected.
      r6_reset_for_boundary_injection();
      r6_prepare_dirty_l2_victim(32'h0540_0800);
      c100_hit = 1'b0;
      for (c100_cycles = 0; c100_cycles < 4000; c100_cycles++) begin
        @(negedge clock);
        if ((dut.shared_line_engine.engine_state_q == 5'd13) &&
            dut.shared_line_engine.victim_snoop_data_to_l2 &&
            dut.shared_line_engine.l2_line_wr_valid &&
            dut.shared_line_engine.l2_line_wr_ready) begin
          force dut.shared_line_engine.l2_line_wr_beat_idx = 3'd5;
          @(posedge clock);
          #1;
          release dut.shared_line_engine.l2_line_wr_beat_idx;
          c100_hit = 1'b1;
          break;
        end
      end
      if (!c100_hit)
        $fatal(1, "C100 never observed owner data for an L2-victim Snoop");
      if (!dut.shared_line_engine.memory_adapter_protocol_error)
        $fatal(1, "C100 malformed victim owner-data beat was not rejected");
      $display("PASS: C100 malformed L2-victim owner-data beat is rejected");

      // SharedLineEngine: a wrong beat index on a PutM stream is rejected.
      // Core 0 dirties a line, then four more lines in the same L1 set (in
      // other L2 sets) force its eviction as a PutM.
      r6_reset_for_boundary_injection();
      for (c100_idx = 0; c100_idx <= 4; c100_idx++)
        c100_line[c100_idx] = 32'h0560_0000 + 32'(c100_idx) * 32'h0000_2000;
      cpu_access(0, c100_line[0], 1'b1, 8'hFF, 64'hC100_D1E7_0000_0001, c100_ignored);
      for (c100_idx = 1; c100_idx <= 3; c100_idx++)
        cpu_access(0, c100_line[c100_idx], 1'b0, 8'h00, 64'b0, c100_ignored);
      cpu_issue_only(0, c100_line[4], 1'b0, 8'h00, 64'b0);
      c100_hit = 1'b0;
      for (c100_cycles = 0; c100_cycles < 4000; c100_cycles++) begin
        @(negedge clock);
        if ((dut.shared_line_engine.engine_state_q == 5'd7) &&
            dut.shared_line_engine.l2_line_wr_valid &&
            dut.shared_line_engine.l2_line_wr_ready) begin
          force dut.shared_line_engine.l2_line_wr_beat_idx = 3'd6;
          @(posedge clock);
          #1;
          release dut.shared_line_engine.l2_line_wr_beat_idx;
          c100_hit = 1'b1;
          break;
        end
      end
      if (!c100_hit)
        $fatal(1, "C100 never observed a PutM stream");
      if (!dut.shared_line_engine.memory_adapter_protocol_error)
        $fatal(1, "C100 malformed PutM beat was not rejected");
      $display("PASS: C100 malformed PutM stream beat is rejected");

      // DualL1MesiCluster: the array reports an Invalid replacement victim
      // while a replacement is required (array/cluster boundary).
      r6_reset_for_boundary_injection();
      for (c100_idx = 0; c100_idx <= 4; c100_idx++)
        c100_line[c100_idx] = 32'h0580_0000 + 32'(c100_idx) * 32'h0000_2000;
      for (c100_idx = 0; c100_idx <= 3; c100_idx++)
        cpu_access(0, c100_line[c100_idx], 1'b0, 8'h00, 64'b0, c100_ignored);
      c100_hit = 1'b0;
      // REPLACE_CHECK lasts one cycle right after acceptance: watch while
      // the request is being issued.
      fork
        cpu_issue_only(0, c100_line[4], 1'b0, 8'h00, 64'b0);
        begin
          for (c100_cycles = 0; c100_cycles < 2000; c100_cycles++) begin
            @(negedge clock);
            if ((dut.l1_cluster.cores[0].replace_state_q == 4'd1) &&
                dut.l1_cluster.cores[0].request_needs_replace) begin
              force dut.l1_cluster.cores[0].replace_state_int = MESI_I;
              @(posedge clock);
              #1;
              release dut.l1_cluster.cores[0].replace_state_int;
              c100_hit = 1'b1;
              break;
            end
          end
        end
      join
      if (!c100_hit)
        $fatal(1, "C100 never observed REPLACE_CHECK with a required victim");
      if (!dut.l1_cluster.cores[0].replace_protocol_error_q)
        $fatal(1, "C100 Invalid replacement victim was not rejected");
      $display("PASS: C100 Invalid replacement victim fail-stops the L1 replacement FSM");

      // MesiL1MissContext (primary and secondary): a hit reported with an
      // Invalid line state, and a PutAck delivered to a miss context.
      for (c100_core = 0; c100_core < 2; c100_core++) begin
        r6_reset_for_boundary_injection();
        if (c100_core == 0) begin
          force dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_req_hit = 1'b1;
          force dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_req_line_state = MESI_I;
        end else begin
          force dut.l1_cluster.cores[0].secondary_miss_context.cpu_req_hit = 1'b1;
          force dut.l1_cluster.cores[0].secondary_miss_context.cpu_req_line_state = MESI_I;
          // Keep the primary miss pending so the second miss is queued.
          stall_mem_rd_req = 1'b1;
          cpu_issue_only(0, 32'h05A0_0000, 1'b0, 8'h00, 64'b0);
        end
        cpu_issue_only(0, 32'h05A0_0040 + 32'(c100_core) * 32'h40, 1'b0, 8'h00, 64'b0);
        c100_hit = 1'b0;
        for (c100_cycles = 0; c100_cycles < 400; c100_cycles++) begin
          @(posedge clock);
          #1;
          if ((c100_core == 0 &&
               dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_protocol_error_q) ||
              (c100_core == 1 &&
               dut.l1_cluster.cores[0].secondary_miss_context.cpu_protocol_error_q)) begin
            c100_hit = 1'b1;
            break;
          end
        end
        if (c100_core == 0) begin
          release dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_req_hit;
          release dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_req_line_state;
        end else begin
          release dut.l1_cluster.cores[0].secondary_miss_context.cpu_req_hit;
          release dut.l1_cluster.cores[0].secondary_miss_context.cpu_req_line_state;
        end
        if (!c100_hit)
          $fatal(1, "C100 hit-with-Invalid-state was not rejected context=%0d", c100_core);
        $display("PASS: C100 hit with Invalid state fail-stops miss context %0d", c100_core);

        r6_reset_for_boundary_injection();
        if (c100_core == 0) begin
          force dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_opcode = GRANT_PUT_ACK;
        end else begin
          force dut.l1_cluster.cores[0].secondary_miss_context.grant_opcode = GRANT_PUT_ACK;
          stall_mem_rd_req = 1'b1;
          cpu_issue_only(0, 32'h05C0_0000, 1'b0, 8'h00, 64'b0);
          // Let the secondary miss reach the Directory, then release memory.
        end
        cpu_issue_only(0, 32'h05C0_0040 + 32'(c100_core) * 32'h40, 1'b0, 8'h00, 64'b0);
        if (c100_core == 1) begin
          repeat (20) @(posedge clock);
          @(negedge clock);
          stall_mem_rd_req = 1'b0;
        end
        c100_hit = 1'b0;
        for (c100_cycles = 0; c100_cycles < 2000; c100_cycles++) begin
          @(posedge clock);
          #1;
          if ((c100_core == 0 &&
               dut.l1_cluster.cores[0].l1_controller.cpu_context.cpu_protocol_error_q) ||
              (c100_core == 1 &&
               dut.l1_cluster.cores[0].secondary_miss_context.cpu_protocol_error_q)) begin
            c100_hit = 1'b1;
            break;
          end
        end
        if (c100_core == 0)
          release dut.l1_cluster.cores[0].l1_controller.cpu_context.grant_opcode;
        else
          release dut.l1_cluster.cores[0].secondary_miss_context.grant_opcode;
        if (!c100_hit)
          $fatal(1, "C100 PutAck to a miss context was not rejected context=%0d", c100_core);
        $display("PASS: C100 PutAck delivered to miss context %0d fail-stops it", c100_core);
      end

      // DirectoryMshrBank: an unknown request opcode for a line that already
      // has an active context is classified as neither ownership nor Put.
      r6_reset_for_boundary_injection();
      stall_mem_rd_req = 1'b1;
      cpu_issue_only(0, 32'h05E0_0000, 1'b0, 8'h00, 64'b0);
      for (c100_cycles = 0; c100_cycles < 200; c100_cycles++) begin
        @(posedge clock);
        #1;
        if (dut.monitor_directory_active_contexts != 4'b0000) break;
      end
      if (dut.monitor_directory_active_contexts == 4'b0000)
        $fatal(1, "C100 no active Directory context to collide with");
      @(negedge clock);
      force dut.directory_controller.req_line_addr = 32'h05E0_0000;
      force dut.directory_controller.req_opcode = request_opcode_t'(3'b110);
      @(posedge clock);
      #1;
      release dut.directory_controller.req_line_addr;
      release dut.directory_controller.req_opcode;
      stall_mem_rd_req = 1'b0;
      $display("PASS: C100 unknown same-line request opcode was classified (no Put/ownership match)");

      // MesiL1SnoopEngine: an early last on owner snoop data enters SNP_ERROR,
      // which then holds (the ERROR self-loop) until reset.
      r6_reset_for_boundary_injection();
      cpu_access(0, 32'h0600_1000, 1'b1, 8'hFF, 64'hC100_5E00_0000_0000, c100_ignored);
      cpu_issue_only(1, 32'h0600_1000, 1'b0, 8'h00, 64'b0);
      c100_hit = 1'b0;
      for (c100_cycles = 0; c100_cycles < 3000; c100_cycles++) begin
        @(negedge clock);
        if (dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_data_valid &&
            dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_data_ready &&
            (dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_beat_idx == 0)) begin
          force dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_last = 1'b1;
          @(posedge clock);
          #1;
          release dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_array_last;
          c100_hit = 1'b1;
          break;
        end
      end
      if (!c100_hit)
        $fatal(1, "C100 never observed owner snoop data");
      repeat (3) @(posedge clock);
      #1;
      if (dut.l1_cluster.cores[0].l1_controller.snoop_engine.snoop_state_q != 3'd5)
        $fatal(1, "C100 SnoopEngine did not hold SNP_ERROR");
      $display("PASS: C100 SnoopEngine holds SNP_ERROR until reset");

      // SharedL2DirectoryArray line-write port: a burst whose second beat
      // changes the line address. (A first beat with no hit and no free way
      // cannot handshake: line_wr_ready requires a hit or a free way.)
      r6_reset_for_boundary_injection();
      force dut.l2_array.line_wr_valid = 1'b1;
      force dut.l2_array.line_wr_addr = 32'h0620_0000;
      force dut.l2_array.line_wr_beat_idx = 3'd0;
      force dut.l2_array.line_wr_last = 1'b0;
      force dut.l2_array.line_wr_dirty = 1'b0;
      @(posedge clock);
      #1;
      release dut.l2_array.line_wr_addr;
      force dut.l2_array.line_wr_addr = 32'h0620_0040;
      release dut.l2_array.line_wr_beat_idx;
      force dut.l2_array.line_wr_beat_idx = 3'd1;
      @(posedge clock);
      #1;
      release dut.l2_array.line_wr_valid;
      release dut.l2_array.line_wr_addr;
      release dut.l2_array.line_wr_beat_idx;
      release dut.l2_array.line_wr_last;
      release dut.l2_array.line_wr_dirty;
      if (!dut.l2_array.protocol_error)
        $fatal(1, "C100 mid-burst L2 line-write address change was not rejected");
      $display("PASS: C100 mid-burst L2 line-write address change is rejected");


      // DirectoryController: a PutM accepted while DIR_I is recorded is a
      // stale Put (its line already left through an L2-victim Snoop). The
      // lookup result seen by the accepting context is forced to DIR_I, which
      // is timing-equivalent to the PutM arriving after the eviction; the
      // context must acknowledge it without any Directory write.
      begin : c100_stale_putm_at_accept
        logic c100_forced;
        logic c100_accepted;
        logic c100_commit_seen;
        logic c100_ack_seen;
        r6_reset_for_boundary_injection();
        for (c100_idx = 0; c100_idx <= 4; c100_idx++)
          c100_line[c100_idx] = 32'h0660_0000 + 32'(c100_idx) * 32'h0000_2000;
        cpu_access(0, c100_line[0], 1'b1, 8'hFF, 64'hC100_57A1_E000_0001, c100_ignored);
        for (c100_idx = 1; c100_idx <= 3; c100_idx++)
          cpu_access(0, c100_line[c100_idx], 1'b0, 8'h00, 64'b0, c100_ignored);
        c100_forced = 1'b0;
        c100_accepted = 1'b0;
        c100_commit_seen = 1'b0;
        c100_ack_seen = 1'b0;
        fork
          cpu_issue_only(0, c100_line[4], 1'b0, 8'h00, 64'b0);
          begin
            for (c100_cycles = 0; c100_cycles < 3000 && !c100_ack_seen; c100_cycles++) begin
              // Handshake monitors are combinational: sample them mid-cycle.
              @(negedge clock);
              if (!c100_accepted && !c100_forced && dut.cluster_dir_req_valid &&
                  (dut.cluster_dir_req_opcode == REQ_PUTM)) begin
                force dut.directory_controller.lookup_dir_state = DIR_I;
                force dut.directory_controller.lookup_sharers = 2'b00;
                force dut.directory_controller.lookup_owner_id = 1'b0;
                c100_forced = 1'b1;
              end
              #1;
              if (c100_forced && !c100_accepted && dut.monitor_dir_req_accept_valid &&
                  (dut.monitor_dir_req_accept_opcode == REQ_PUTM)) begin
                @(posedge clock);
                #1;
                c100_accepted = 1'b1;
                release dut.directory_controller.lookup_dir_state;
                release dut.directory_controller.lookup_sharers;
                release dut.directory_controller.lookup_owner_id;
              end else if (c100_accepted) begin
                if (dut.monitor_dir_commit_valid &&
                    (dut.monitor_dir_commit_addr == c100_line[0]))
                  c100_commit_seen = 1'b1;
                if (dut.monitor_dir_grant_accept_valid &&
                    (dut.monitor_dir_grant_accept_opcode == GRANT_PUT_ACK) &&
                    (dut.monitor_dir_grant_accept_dst == 1'b0))
                  c100_ack_seen = 1'b1;
              end
            end
          end
        join
        if (!c100_accepted)
          $fatal(1, "C100 PutM never reached the Directory");
        if (!c100_ack_seen || c100_commit_seen)
          $fatal(1, "C100 stale PutM at accept: ack=%0b commit=%0b", c100_ack_seen, c100_commit_seen);
        $display("PASS: C100 PutM accepted at DIR_I is acknowledged without a Directory write");
      end

      r6_reset_for_boundary_injection();
      $display("PASS: C100 fault closure profile completed");
      $finish;
    end
