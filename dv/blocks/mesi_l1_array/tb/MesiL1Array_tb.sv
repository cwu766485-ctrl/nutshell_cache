module MesiL1Array_tb;
  import coherence_protocol_pkg::*;

  logic clock = 0;
  logic reset = 1;
  always #5 clock = ~clock;

  logic [31:0] cpu_lookup_addr;
  logic cpu_lookup_hit;
  logic [0:0] cpu_lookup_way;
  mesi_state_t cpu_lookup_state;
  logic cpu_data_rd_valid;
  logic cpu_data_rd_ready;
  logic [31:0] cpu_data_rd_addr;
  logic [0:0] cpu_data_rd_way;
  logic cpu_data_valid;
  logic cpu_data_ready;
  logic [63:0] cpu_data;
  logic [31:0] snoop_lookup_addr;
  logic snoop_lookup_hit;
  logic [0:0] snoop_lookup_way;
  mesi_state_t snoop_lookup_state;
  logic replace_valid;
  logic [0:0] replace_way;
  mesi_state_t replace_state;
  logic [31:0] replace_line_addr;
  logic cpu_meta_write_valid;
  logic cpu_meta_write_ready;
  logic [31:0] cpu_meta_write_line_addr;
  mesi_state_t cpu_meta_write_state;
  logic snoop_meta_write_valid;
  logic snoop_meta_write_ready;
  logic [31:0] snoop_meta_write_line_addr;
  mesi_state_t snoop_meta_write_state;
  logic refill_valid;
  logic refill_ready;
  logic [31:0] refill_line_addr;
  logic [0:0] refill_way;
  logic [2:0] refill_beat_idx;
  logic [63:0] refill_data;
  logic refill_last;
  logic cpu_store_valid;
  logic cpu_store_ready;
  logic [31:0] cpu_store_addr;
  logic [0:0] cpu_store_way;
  logic [7:0] cpu_store_wmask;
  logic [63:0] cpu_store_wdata;
  logic line_rd_valid;
  logic line_rd_ready;
  logic line_rd_miss_ok;
  logic [31:0] line_rd_addr;
  logic [2:0] line_rd_start_beat = 3'd0;
  logic line_rd_hit;
  logic line_data_valid;
  logic line_data_ready;
  logic [2:0] line_data_beat_idx;
  logic [63:0] line_data;
  logic line_data_last;
  logic protocol_error;

  MesiL1Array #(.SETS(4), .WAYS(2), .TAG_WIDTH(24)) dut (.*);

  // xorshift32: $urandom(seed) re-seeds on every call and returns a constant.
  function automatic int unsigned rnd(ref int unsigned s);
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    return s;
  endfunction

  task automatic tick;
    @(posedge clock); #1;
  endtask

  task automatic sync_cpu_read(input logic [31:0] addr, output logic [63:0] word);
    begin
      @(negedge clock);
      cpu_lookup_addr = addr;
      #1;
      if (!cpu_lookup_hit) $fatal(1, "sync_cpu_read miss for %08h", addr);
      cpu_data_rd_valid = 1'b1;
      cpu_data_rd_addr  = addr;
      cpu_data_rd_way   = cpu_lookup_way;
      cpu_data_ready    = 1'b1;
      #1;
      if (!cpu_data_rd_ready) $fatal(1, "cpu_data_rd unexpectedly not ready");
      tick();
      @(negedge clock);
      cpu_data_rd_valid = 1'b0;
      #1;
      if (!cpu_data_valid) $fatal(1, "cpu_data_valid not asserted after 1-cycle SRAM read");
      word = cpu_data;
      tick();
      @(negedge clock);
      cpu_data_ready = 1'b0;
    end
  endtask

  task automatic refill_line(input logic [31:0] addr, input logic way,
                             input logic [63:0] base);
    for (int beat = 0; beat < 8; beat++) begin
      @(negedge clock);
      refill_valid = 1;
      refill_line_addr = addr;
      refill_way = way;
      refill_beat_idx = beat[2:0];
      refill_data = base + beat;
      refill_last = (beat == 7);
      #1;
      if (!refill_ready) $fatal(1, "refill unexpectedly backpressured beat %0d", beat);
      tick();
    end
    @(negedge clock); refill_valid = 0; refill_last = 0;
  endtask

  initial begin
    logic [63:0] rd_word;
    cpu_lookup_addr = 0; snoop_lookup_addr = 0;
    cpu_data_rd_valid = 0; cpu_data_rd_addr = 0; cpu_data_rd_way = 0;
    cpu_data_ready = 0;
    cpu_meta_write_valid = 0; cpu_meta_write_line_addr = 0;
    cpu_meta_write_state = MESI_I;
    snoop_meta_write_valid = 0; snoop_meta_write_line_addr = 0;
    snoop_meta_write_state = MESI_I;
    refill_valid = 0; refill_line_addr = 0; refill_way = 0;
    refill_beat_idx = 0; refill_data = 0; refill_last = 0;
    cpu_store_valid = 0; cpu_store_addr = 0; cpu_store_way = 0;
    cpu_store_wmask = 0; cpu_store_wdata = 0;
    line_rd_valid = 0; line_rd_addr = 0; line_data_ready = 0;
    line_rd_miss_ok = 0;
    repeat (3) tick();
    @(negedge clock); reset = 0;

    refill_line(32'h0000_1000, 1'b0, 64'hA000_0000_0000_0000);
    @(negedge clock);
    cpu_meta_write_valid = 1;
    cpu_meta_write_line_addr = 32'h0000_1000;
    cpu_meta_write_state = MESI_M;
    #1; if (!cpu_meta_write_ready) $fatal(1, "metadata write not ready");
    tick();
    @(negedge clock); cpu_meta_write_valid = 0;
    sync_cpu_read(32'h0000_1000, rd_word);
    if (!cpu_lookup_hit || cpu_lookup_way != 0 || cpu_lookup_state != MESI_M ||
        rd_word != 64'hA000_0000_0000_0000)
      $fatal(1, "refill lookup/data mismatch: %016h", rd_word);

    // Byte lanes 0 and 2 update only the selected word.
    @(negedge clock);
    cpu_store_valid = 1; cpu_store_addr = 32'h0000_1000;
    cpu_store_way = 0; cpu_store_wmask = 8'b0000_0101;
    cpu_store_wdata = 64'h1122_3344_5566_7788;
    tick();
    @(negedge clock); cpu_store_valid = 0;
    sync_cpu_read(32'h0000_1000, rd_word);
    if (rd_word != 64'hA000_0000_0066_0088)
      $fatal(1, "byte masked store mismatch: %h", rd_word);

    // Snoop metadata write and lookup observe the new stable state.
    @(negedge clock);
    snoop_meta_write_valid = 1; snoop_meta_write_line_addr = 32'h1000;
    snoop_meta_write_state = MESI_S;
    tick();
    @(negedge clock); snoop_meta_write_valid = 0;
    snoop_lookup_addr = 32'h1000; #1;
    if (!snoop_lookup_hit || snoop_lookup_state != MESI_S)
      $fatal(1, "snoop metadata update mismatch");

    // Read all eight beats; stall beat zero and ensure it remains stable.
    @(negedge clock); line_rd_valid = 1; line_rd_addr = 32'h1000;
    #1; if (!line_rd_ready || !line_rd_hit) $fatal(1, "line read miss");
    tick();
    @(negedge clock); line_rd_valid = 0;
    #1;
    if (!line_data_valid || line_data_beat_idx != 0 || line_data_last ||
        line_data != 64'hA000_0000_0066_0088)
      $fatal(1, "line read beat 0 mismatch");
    repeat (2) begin tick(); #1;
      if (!line_data_valid || line_data_beat_idx != 0 ||
          line_data != 64'hA000_0000_0066_0088)
        $fatal(1, "line read beat changed under backpressure");
    end
    for (int beat = 0; beat < 8; beat++) begin
      int wait_c;
      wait_c = 0;
      while (!line_data_valid && wait_c < 10) begin
        tick(); @(negedge clock); #1; wait_c++;
      end
      if (!line_data_valid || line_data_beat_idx != beat[2:0] ||
          line_data != (64'hA000_0000_0000_0000 + beat +
                        ((beat == 0) ? 64'h0066_0088 : 0)) ||
          line_data_last != (beat == 7)) begin
        if (!(beat == 0 && line_data_valid && line_data_beat_idx == 0 &&
              line_data == 64'hA000_0000_0066_0088))
          $fatal(1, "line data mismatch at beat %0d: %h", beat, line_data);
      end
      @(negedge clock); line_data_ready = 1; tick();
      @(negedge clock); line_data_ready = 0; #1;
    end

    // Fill the other way and confirm replacement points at a live line.
    refill_line(32'h0000_1100, 1'b1, 64'hB000_0000_0000_0000);
    @(negedge clock); cpu_meta_write_valid = 1;
    cpu_meta_write_line_addr = 32'h1100; cpu_meta_write_state = MESI_E;
    tick(); @(negedge clock); cpu_meta_write_valid = 0;
    cpu_lookup_addr = 32'h1200; #1;
    if (!replace_valid || replace_way != 0 || replace_state != MESI_S ||
        replace_line_addr != 32'h1000)
      $fatal(1, "replacement victim selection mismatch");

    // Port arbitration test: cpu_data_rd hold under stall while cpu_store writes
    // another word, plus cpu_store preempting line_rd mid-stream.
    @(negedge clock);
    cpu_lookup_addr = 32'h1108; #1;
    cpu_data_rd_valid = 1'b1; cpu_data_rd_addr = 32'h1108;
    cpu_data_rd_way = cpu_lookup_way; cpu_data_ready = 1'b0;
    tick();
    @(negedge clock);
    cpu_data_rd_valid = 1'b0;
    // Now perform a store to word 2 of 0x1100 while cpu_data_ready == 0
    cpu_store_valid = 1'b1; cpu_store_addr = 32'h1110;
    cpu_store_way = 1'b1; cpu_store_wmask = 8'hFF;
    cpu_store_wdata = 64'hCAFE_BABE_1234_5678;
    #1;
    if (!cpu_data_valid || cpu_data !== 64'hB000_0000_0000_0001)
      $fatal(1, "cpu_data_rd mismatch before stall hold: %h", cpu_data);
    tick();
    @(negedge clock);
    cpu_store_valid = 1'b0;
    #1;
    if (!cpu_data_valid || cpu_data !== 64'hB000_0000_0000_0001)
      $fatal(1, "cpu_data_rd corrupted during SRAM write preemption: %h", cpu_data);
    cpu_data_ready = 1'b1; tick();
    @(negedge clock); cpu_data_ready = 1'b0;

    // Preempt line_rd with cpu_store mid-stream
    @(negedge clock); line_rd_valid = 1'b1; line_rd_addr = 32'h1100;
    tick();
    @(negedge clock); line_rd_valid = 1'b0;
    begin
      int got;
      got = 0;
      for (int cyc = 0; cyc < 20 && got < 8; cyc++) begin
        cpu_store_valid = (cyc == 2);
        cpu_store_addr  = 32'h1118;
        cpu_store_way   = 1'b1;
        cpu_store_wmask = 8'hFF;
        cpu_store_wdata = 64'h9999_8888_7777_6666;
        line_data_ready = 1'b1;
        #1;
        if (line_data_valid) begin
          logic [63:0] exp_d;
          exp_d = (got == 2) ? 64'hCAFE_BABE_1234_5678 :
                  (got == 3) ? 64'h9999_8888_7777_6666 :
                               (64'hB000_0000_0000_0000 + got);
          if (line_data_beat_idx !== got[2:0] || line_data !== exp_d ||
              line_data_last !== (got == 7))
            $fatal(1, "preempted line_rd mismatch got=%0d beat=%0d data=%016h exp=%016h",
                   got, line_data_beat_idx, line_data, exp_d);
          got++;
        end
        tick();
        @(negedge clock);
      end
      cpu_store_valid = 1'b0;
      line_data_ready = 1'b0;
      if (got != 8) $fatal(1, "preempted line_rd incomplete got=%0d", got);
    end

    if (protocol_error) $fatal(1, "unexpected array protocol_error");

    // Randomized line_rd vs cpu_store port contention. A store fires in the
    // same cycle as line_rd acceptance (request starts without an SRAM grant),
    // stores steal the port mid-stream, and random backpressure exercises the
    // hold register with random data. Stores target a different line than the
    // one being streamed, so the reference model has no ordering ambiguity.
    begin
      logic [63:0] model [0:3][0:1][0:7];
      logic [31:0] laddr [0:3][0:1];
      int unsigned seed;
      seed = 32'h16C0_11A1;
     // Each round refills every line with a fresh random tag, so all tag
     // bits of every array entry toggle.
     for (int round = 0; round < 12; round++) begin
      @(negedge clock); reset = 1; repeat (2) tick();
      @(negedge clock); reset = 0;
      for (int st = 0; st < 4; st++) begin
        for (int w = 0; w < 2; w++) begin
          logic [31:0] la;
          do la = {rnd(seed)} & 32'hFFFF_FF00;
          while (w == 1 && la[31:8] == laddr[st][0][31:8]);
          la[7:6] = st[1:0];
          laddr[st][w] = la;
          for (int b = 0; b < 8; b++) begin
            model[st][w][b] = {rnd(seed), rnd(seed)};
          end
          for (int b = 0; b < 8; b++) begin
            @(negedge clock);
            refill_valid = 1; refill_line_addr = la; refill_way = w[0];
            refill_beat_idx = b[2:0]; refill_data = model[st][w][b];
            refill_last = (b == 7);
            #1; if (!refill_ready) $fatal(1, "random refill backpressured");
            tick();
          end
          @(negedge clock); refill_valid = 0; refill_last = 0;
          cpu_meta_write_valid = 1; cpu_meta_write_line_addr = la;
          cpu_meta_write_state = MESI_E;
          tick(); @(negedge clock); cpu_meta_write_valid = 0;
        end
      end
      for (int it = 0; it < 40; it++) begin
        int ls, lw, ss, sw, got, cyc;
        logic [2:0] sb;
        logic [7:0] wm;
        logic [63:0] wd;
        ls = rnd(seed) % 4; lw = rnd(seed) % 2;
        do begin
          ss = rnd(seed) % 4; sw = rnd(seed) % 2;
        end while (ss == ls && sw == lw);
        sb = rnd(seed) % 8;
        @(negedge clock);
        line_rd_valid = 1; line_rd_addr = laddr[ls][lw];
        line_rd_start_beat = sb;
        // Half the requests collide with a store in the acceptance cycle.
        cpu_store_valid = (rnd(seed) % 2) == 0;
        begin
          logic [2:0] wb;
          wb = rnd(seed) % 8;
          wm = rnd(seed); wd = {rnd(seed), rnd(seed)};
          cpu_store_addr = laddr[ss][sw] + wb * 8;
          cpu_store_way = sw[0]; cpu_store_wmask = wm; cpu_store_wdata = wd;
          #1;
          if (!line_rd_ready || !line_rd_hit) $fatal(1, "random line_rd not accepted");
          if (cpu_store_valid)
            for (int k = 0; k < 8; k++)
              if (wm[k]) model[ss][sw][wb][k*8 +: 8] = wd[k*8 +: 8];
        end
        tick();
        @(negedge clock); line_rd_valid = 0;
        got = 0; cyc = 0;
        while (got < 8) begin
          logic [2:0] wb;
          logic [2:0] eb;
          cyc++;
          if (cyc > 200) $fatal(1, "random line_rd stalled it=%0d got=%0d", it, got);
          line_data_ready = (rnd(seed) % 3) != 0;
          for (int lp = 0; lp < 2; lp++) begin
            logic [31:0] qa;
            qa = ((rnd(seed) % 2) == 0) ? laddr[rnd(seed) % 4][rnd(seed) % 2]
                                        : (rnd(seed) & 32'hFFFF_FFC0);
            if (lp == 0) cpu_lookup_addr = qa; else snoop_lookup_addr = qa;
          end
          cpu_store_valid = (rnd(seed) % 3) == 0;
          wb = rnd(seed) % 8;
          wm = rnd(seed); wd = {rnd(seed), rnd(seed)};
          cpu_store_addr = laddr[ss][sw] + wb * 8;
          cpu_store_way = sw[0]; cpu_store_wmask = wm; cpu_store_wdata = wd;
          #1;
          if (cpu_store_valid)
            for (int k = 0; k < 8; k++)
              if (wm[k]) model[ss][sw][wb][k*8 +: 8] = wd[k*8 +: 8];
          begin
            bit eh0, eh1;
            eh0 = 0; eh1 = 0;
            for (int a = 0; a < 4; a++)
              for (int b = 0; b < 2; b++) begin
                if (laddr[a][b] == cpu_lookup_addr) eh0 = 1;
                if (laddr[a][b] == snoop_lookup_addr) eh1 = 1;
              end
            if (cpu_lookup_hit !== eh0 || snoop_lookup_hit !== eh1)
              $fatal(1, "random lookup hit mismatch %08h=%0b %08h=%0b",
                     cpu_lookup_addr, cpu_lookup_hit, snoop_lookup_addr, snoop_lookup_hit);
          end
          if (line_data_valid) begin
            eb = sb + got[2:0];
            if (line_data_beat_idx !== eb || line_data !== model[ls][lw][eb] ||
                line_data_last !== (got == 7))
              $fatal(1, "random line_rd mismatch it=%0d got=%0d beat=%0d data=%016h exp=%016h",
                     it, got, line_data_beat_idx, line_data, model[ls][lw][eb]);
            if (line_data_ready) got++;
          end
          tick();
          @(negedge clock);
        end
        cpu_store_valid = 0; line_data_ready = 0;
      end
      line_rd_start_beat = 3'd0;
      if (protocol_error) $fatal(1, "random contention raised protocol_error");
      // Snoop downgrade of every resident line with this round's tags.
      for (int st = 0; st < 4; st++)
        for (int w = 0; w < 2; w++) begin
          @(negedge clock);
          snoop_meta_write_valid = 1; snoop_meta_write_line_addr = laddr[st][w];
          snoop_meta_write_state = MESI_S;
          #1; if (!snoop_meta_write_ready) $fatal(1, "snoop meta write not ready");
          tick(); @(negedge clock); snoop_meta_write_valid = 0;
          snoop_lookup_addr = laddr[st][w]; #1;
          if (!snoop_lookup_hit || snoop_lookup_state != MESI_S)
            $fatal(1, "random snoop downgrade mismatch %08h", laddr[st][w]);
        end
     end
    end

    // Reset, then violate the refill beat sequence.
    @(negedge clock); reset = 1; repeat (2) tick();
    @(negedge clock); reset = 0;
    refill_valid = 1; refill_line_addr = 32'h2000;
    refill_way = 0; refill_beat_idx = 0; refill_data = 64'h1; refill_last = 0;
    tick(); @(negedge clock);
    refill_beat_idx = 2; refill_data = 64'h3;
    #1; if (!refill_ready) $fatal(1, "malformed refill beat was not accepted");
    tick(); @(negedge clock); refill_valid = 0;
    if (!protocol_error) $fatal(1, "malformed refill did not latch protocol_error");
    $display("PASS MesiL1Array_tb");
    $finish;
  end
endmodule
