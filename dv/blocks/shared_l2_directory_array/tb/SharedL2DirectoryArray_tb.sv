module SharedL2DirectoryArray_tb;
  import coherence_protocol_pkg::*;

  logic clock = 0;
  logic reset = 1;
  always #5 clock = ~clock;

  logic [31:0] lookup_addr;
  logic lookup_hit;
  logic [0:0] lookup_way;
  directory_state_t lookup_dir_state;
  logic [1:0] lookup_sharers;
  logic lookup_owner_id;
  logic dir_write_valid;
  logic dir_write_ready;
  logic [31:0] dir_write_line_addr;
  directory_state_t dir_write_state;
  logic [1:0] dir_write_sharers;
  logic dir_write_owner_id;
  logic [31:0] alloc_addr;
  logic alloc_victim_valid;
  logic [0:0] alloc_way;
  logic [31:0] alloc_victim_addr;
  directory_state_t alloc_victim_dir_state;
  logic [1:0] alloc_victim_sharers;
  logic alloc_victim_owner_id;
  logic alloc_victim_dirty;
  logic entry_invalidate_valid;
  logic entry_invalidate_ready;
  logic [31:0] entry_invalidate_line_addr;
  logic mark_clean_valid;
  logic mark_clean_ready;
  logic [31:0] mark_clean_line_addr;
  logic line_wr_valid;
  logic line_wr_ready;
  logic [31:0] line_wr_addr;
  logic line_wr_dirty;
  logic [2:0] line_wr_beat_idx;
  logic [63:0] line_wr_data;
  logic line_wr_last;
  logic line_rd_valid;
  logic line_rd_ready;
  logic [31:0] line_rd_addr;
  // Directed tests read in beat order; the random test varies the start beat.
  logic [2:0] line_rd_start_beat = 3'd0;
  logic gnt_rd_valid [0:1] = '{1'b0, 1'b0};
  logic gnt_rd_ready [0:1];
  logic [31:0] gnt_rd_addr [0:1] = '{32'd0, 32'd0};
  logic [2:0] gnt_rd_start_beat [0:1] = '{3'd0, 3'd0};
  logic gnt_rd_hit [0:1];
  logic gnt_data_valid [0:1];
  logic gnt_data_ready [0:1] = '{1'b0, 1'b0};
  logic [2:0] gnt_data_beat_idx [0:1];
  logic [63:0] gnt_data [0:1];
  logic gnt_data_last [0:1];
  logic line_rd_hit;
  logic line_data_valid;
  logic line_data_ready;
  logic [2:0] line_data_beat_idx;
  logic [63:0] line_data;
  logic line_data_last;
  logic protocol_error;

  SharedL2DirectoryArray #(.SETS(4), .WAYS(2), .TAG_WIDTH(24)) dut (.*);

  // xorshift32: $urandom(seed) re-seeds on every call and returns a constant.
  function automatic int unsigned rnd(ref int unsigned s);
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    return s;
  endfunction

  task automatic tick;
    @(posedge clock); #1;
  endtask

  task automatic write_line(input logic [31:0] addr, input logic dirty,
                            input logic [63:0] base);
    for (int beat = 0; beat < 8; beat++) begin
      @(negedge clock);
      line_wr_valid = 1; line_wr_addr = addr; line_wr_dirty = dirty;
      line_wr_beat_idx = beat[2:0]; line_wr_data = base + beat;
      line_wr_last = (beat == 7); #1;
      if (!line_wr_ready) $fatal(1, "L2 write backpressured beat %0d", beat);
      tick();
    end
    @(negedge clock); line_wr_valid = 0; line_wr_last = 0;
  endtask

  task automatic write_directory(input logic [31:0] addr,
                                 input directory_state_t state,
                                 input logic [1:0] sharers,
                                 input logic owner);
    @(negedge clock);
    dir_write_valid = 1; dir_write_line_addr = addr;
    dir_write_state = state; dir_write_sharers = sharers;
    dir_write_owner_id = owner; #1;
    if (!dir_write_ready) $fatal(1, "directory metadata write not ready");
    tick();
    @(negedge clock); dir_write_valid = 0;
  endtask

  task automatic test_dual_grant_streams;
    logic [31:0] ADDR [0:1] = '{32'hffff_ff80, 32'h0000_0080};
    logic [63:0] BASE [0:1] = '{64'hffff_ffff_ffff_fffa, 64'h5555_5555_aaaa_aaaa};
    logic [2:0] START [0:1] = '{3'd7, 3'd4};
    int accepted [0:1];
    write_line(ADDR[0], 1'b0, BASE[0]);
    write_line(ADDR[1], 1'b0, BASE[1]);
    for (int line = 0; line < 2; line++) begin
      lookup_addr = ADDR[line];
      alloc_addr = ADDR[line];
      #1;
      if (!lookup_hit || alloc_victim_valid || alloc_way != lookup_way)
        $fatal(1, "Allocating a resident line did not select its way");
    end

    // The two lines share a set but occupy distinct ways. Swap them between
    // the grant ports and stall core 1 while core 0 streams independently.
    for (int swap = 0; swap < 2; swap++) begin
      @(negedge clock);
      for (int core = 0; core < 2; core++) begin
        accepted[core] = 0;
        gnt_rd_valid[core] = 1'b1;
        gnt_rd_addr[core] = ADDR[core ^ swap];
        gnt_rd_start_beat[core] = START[core ^ swap];
      end
      #1;
      if (!gnt_rd_ready[0] || !gnt_rd_ready[1] || !gnt_rd_hit[0] || !gnt_rd_hit[1])
        $fatal(1, "Concurrent L2 grant headers did not accept both resident lines");
      tick();
      @(negedge clock);
      gnt_rd_valid = '{default: 1'b0};
      for (int cycle = 0; cycle < 12; cycle++) begin
        gnt_data_ready[0] = 1'b1;
        gnt_data_ready[1] = cycle >= 4;
        #1;
        for (int core = 0; core < 2; core++) begin
          logic [2:0] beat;
          beat = START[core ^ swap] + 3'(accepted[core]);
          if (accepted[core] == 8) begin
            if (gnt_data_valid[core] || !gnt_rd_ready[core])
              $fatal(1, "L2 grant stream did not retire after eight beats core=%0d", core);
          end else begin
            if (!gnt_data_valid[core] || gnt_rd_ready[core] ||
                gnt_data_beat_idx[core] != beat || gnt_data[core] != BASE[core ^ swap] + 64'(beat) ||
                gnt_data_last[core] != (accepted[core] == 7))
              $fatal(1, "L2 grant data, ordering or hold mismatch core=%0d accepted=%0d",
                     core, accepted[core]);
            if (gnt_data_ready[core]) accepted[core]++;
          end
        end
        tick();
        @(negedge clock);
      end
      if (accepted[0] != 8 || accepted[1] != 8 || gnt_data_valid[0] || gnt_data_valid[1])
        $fatal(1, "Concurrent L2 grant streams did not complete exactly eight beats each");
    end

    gnt_data_ready = '{default: 1'b0};
    gnt_rd_valid = '{default: 1'b1};
    gnt_rd_addr = '{32'hffff_fe80, 32'h0000_0180};
    #1;
    if (!gnt_rd_ready[0] || !gnt_rd_ready[1] || gnt_rd_hit[0] || gnt_rd_hit[1])
      $fatal(1, "Absent L2 grant line was falsely reported as a hit");
    tick();
    @(negedge clock);
    gnt_rd_valid = '{default: 1'b0};
    #1;
    if (gnt_data_valid[0] || gnt_data_valid[1] || protocol_error)
      $fatal(1, "Absent grant line generated data or a false protocol error");
    $display("PASS: concurrent L2 grants hold each core's data, wrap critical beats and handle misses");
  endtask

  task automatic reset_l2_case;
    @(negedge clock);
    reset = 1'b1;
    repeat (2) tick();
    @(negedge clock);
    reset = 1'b0;
    #1;
    if (protocol_error) $fatal(1, "L2 reset left a sticky protocol error");
  endtask

  task automatic test_rejected_l2_operations;
    localparam logic [31:0] ADDR = 32'hdfff_ff80;
    for (int mode = 0; mode < 3; mode++) begin
      reset_l2_case();
      lookup_addr = ADDR;
      if (mode < 2) begin
        write_directory(ADDR, DIR_U, 2'b00, 1'b1);
        if (mode == 0) begin
          write_directory(ADDR, DIR_I, 2'b01, 1'b0);
        end else begin
          entry_invalidate_valid = 1'b1;
          entry_invalidate_line_addr = ADDR;
          #1;
          if (!entry_invalidate_ready) $fatal(1, "Live invalidation was never checked");
          tick();
          @(negedge clock);
          entry_invalidate_valid = 1'b0;
        end
        #1;
        if (!protocol_error || !lookup_hit || lookup_dir_state != DIR_U ||
            lookup_sharers != 0 || !lookup_owner_id)
          $fatal(1, "Rejected metadata or invalidation changed a live L2 line mode=%0d", mode);
      end else begin
        line_wr_valid = 1'b1;
        line_wr_addr = ADDR;
        line_wr_beat_idx = 3'd6;
        line_wr_last = 1'b1;
        #1;
        if (!line_wr_ready) $fatal(1, "First-beat LAST was never checked");
        tick();
        @(negedge clock);
        line_wr_valid = 1'b0;
        line_wr_last = 1'b0;
        #1;
        if (!protocol_error || lookup_hit)
          $fatal(1, "First-beat LAST incorrectly installed an L2 line");
      end
    end
    $display("PASS: L2 rejects inconsistent metadata, live invalidation and first-beat LAST");
  endtask

  // Verify per-way SRAM arbitration when both grant ports (and line_wr) target
  // the exact same way bank, including backpressure hold during preemption.
  task automatic test_same_way_sram_arbitration;
    localparam logic [31:0] ADDR0 = 32'h0001_0000; // set 0, way 0
    localparam logic [31:0] ADDR1 = 32'h0002_0040; // set 1, way 0 (same way bank!)
    localparam logic [63:0] BASE0 = 64'h1111_2222_3333_0000;
    localparam logic [63:0] BASE1 = 64'h4444_5555_6666_0000;
    int got0, got1;
    int cycles;
    reset_l2_case();
    write_line(ADDR0, 1'b0, BASE0);
    write_line(ADDR1, 1'b0, BASE1);

    // Concurrent same-way grant reads with staggered backpressure on core 0
    @(negedge clock);
    gnt_rd_valid = '{1'b1, 1'b1};
    gnt_rd_addr  = '{ADDR0, ADDR1};
    gnt_rd_start_beat = '{3'd2, 3'd5};
    #1;
    if (!gnt_rd_ready[0] || !gnt_rd_ready[1] || !gnt_rd_hit[0] || !gnt_rd_hit[1])
      $fatal(1, "same-way grant reads not accepted");
    tick();
    @(negedge clock);
    gnt_rd_valid = '{1'b0, 1'b0};
    got0 = 0; got1 = 0; cycles = 0;
    while ((got0 < 8 || got1 < 8) && cycles < 60) begin
      // Hold core 0 for 3 cycles while core 1 preempts the same way bank
      gnt_data_ready[0] = (cycles >= 3);
      gnt_data_ready[1] = 1'b1;
      #1;
      if (gnt_data_valid[0]) begin
        logic [2:0] exp_b0;
        exp_b0 = 3'd2 + 3'(got0);
        if (gnt_data_beat_idx[0] !== exp_b0 ||
            gnt_data[0] !== (BASE0 + 64'(exp_b0)) ||
            gnt_data_last[0] !== (got0 == 7))
          $fatal(1, "same-way arb mismatch core0 got0=%0d beat=%0d data=%016h",
                 got0, gnt_data_beat_idx[0], gnt_data[0]);
        if (gnt_data_ready[0]) got0++;
      end
      if (gnt_data_valid[1]) begin
        logic [2:0] exp_b1;
        exp_b1 = 3'd5 + 3'(got1);
        if (gnt_data_beat_idx[1] !== exp_b1 ||
            gnt_data[1] !== (BASE1 + 64'(exp_b1)) ||
            gnt_data_last[1] !== (got1 == 7))
          $fatal(1, "same-way arb mismatch core1 got1=%0d beat=%0d data=%016h",
                 got1, gnt_data_beat_idx[1], gnt_data[1]);
        if (gnt_data_ready[1]) got1++;
      end
      tick();
      @(negedge clock);
      cycles++;
    end
    gnt_data_ready = '{1'b0, 1'b0};
    if (got0 != 8 || got1 != 8)
      $fatal(1, "same-way arb timeout got0=%0d got1=%0d", got0, got1);

    // Concurrent line_wr + gnt_rd on the same line (owner-to-requester overlap)
    reset_l2_case();
    @(negedge clock);
    line_wr_valid = 1'b1; line_wr_addr = ADDR0; line_wr_dirty = 1'b1;
    line_wr_beat_idx = 3'd3; line_wr_data = BASE0 + 64'd3; line_wr_last = 1'b0;
    #1;
    if (!line_wr_ready) $fatal(1, "overlap write beat 0 not ready");
    tick();
    // Issue grant read starting at beat 3 while beats 4..7,0..2 are still writing
    @(negedge clock);
    line_wr_beat_idx = 3'd4; line_wr_data = BASE0 + 64'd4; line_wr_last = 1'b0;
    gnt_rd_valid[0] = 1'b1; gnt_rd_addr[0] = ADDR0; gnt_rd_start_beat[0] = 3'd3;
    #1;
    if (!gnt_rd_ready[0] || !gnt_rd_hit[0]) $fatal(1, "overlap grant read not hit");
    tick();
    @(negedge clock);
    gnt_rd_valid[0] = 1'b0;
    got0 = 0;
    for (int b = 5; b < 11; b++) begin
      logic [2:0] wb;
      wb = 3'(b % 8);
      line_wr_valid = 1'b1; line_wr_beat_idx = wb;
      line_wr_data = BASE0 + 64'(wb); line_wr_last = (wb == 3'd2);
      gnt_data_ready[0] = 1'b1;
      #1;
      if (gnt_data_valid[0]) begin
        logic [2:0] exp_b;
        exp_b = 3'd3 + 3'(got0);
        if (gnt_data[0] !== (BASE0 + 64'(exp_b)))
          $fatal(1, "overlap stale data beat=%0d got=%016h exp=%016h",
                 exp_b, gnt_data[0], BASE0 + 64'(exp_b));
        got0++;
      end
      tick();
      @(negedge clock);
    end
    line_wr_valid = 1'b0; line_wr_last = 1'b0;
    cycles = 0;
    while (got0 < 8 && cycles < 30) begin
      gnt_data_ready[0] = 1'b1;
      #1;
      if (gnt_data_valid[0]) begin
        logic [2:0] exp_b;
        exp_b = 3'd3 + 3'(got0);
        if (gnt_data[0] !== (BASE0 + 64'(exp_b)))
          $fatal(1, "overlap drain mismatch beat=%0d got=%016h exp=%016h",
                 exp_b, gnt_data[0], BASE0 + 64'(exp_b));
        got0++;
      end
      tick();
      @(negedge clock);
      cycles++;
    end
    gnt_data_ready[0] = 1'b0;
    if (got0 != 8) $fatal(1, "overlap grant read incomplete got0=%0d", got0);
    $display("PASS: L2 per-way SRAM arbitration and owner-overlap hazard protection");
  endtask

  // Random fills, Directory updates, evictions and line reads over the whole
  // 4-set x 2-way array, checked against a model of every entry.
  task automatic test_random_array(input int operations);
    logic valid [0:3][0:1], dirty [0:3][0:1], owner [0:3][0:1];
    logic [31:0] addr [0:3][0:1];
    directory_state_t state [0:3][0:1];
    logic [1:0] sharers [0:3][0:1];
    logic [63:0] base [0:3][0:1];
    int newest [0:3];
    int evictions, slot;
    logic [1:0] set;
    logic [2:0] start;
    logic [31:0] fill;
    reset_l2_case();
    valid = '{default: 1'b0};
    newest = '{default: 0};
    evictions = 0;
    for (int op = 0; op < operations; op++) begin
      set = 2'($urandom);
      if ($urandom_range(1) == 0) begin
        // Fill a new line, evicting the older one when the set is full.
        fill = {24'($urandom), set, 6'b0};
        if ((valid[set][0] && (addr[set][0] == fill)) ||
            (valid[set][1] && (addr[set][1] == fill))) continue;
        lookup_addr = fill; alloc_addr = fill; #1;
        if (lookup_hit) $fatal(1, "random L2: absent line %08x hit", fill);
        slot = !valid[set][0] ? 0 : !valid[set][1] ? 1 : 1 - newest[set];
        if (alloc_victim_valid != (valid[set][0] && valid[set][1]))
          $fatal(1, "random L2: wrong victim request for set %0d", set);
        if (alloc_victim_valid) begin
          if ((alloc_victim_addr != addr[set][slot]) ||
              (alloc_victim_dir_state != state[set][slot]) ||
              (alloc_victim_sharers != sharers[set][slot]) ||
              (alloc_victim_owner_id != owner[set][slot]) ||
              (alloc_victim_dirty != dirty[set][slot]))
            $fatal(1, "random L2: victim report mismatch %08x", alloc_victim_addr);
          write_directory(addr[set][slot], DIR_I, 2'b00, 1'b0);
          @(negedge clock); mark_clean_valid = 1; mark_clean_line_addr = addr[set][slot]; #1;
          if (!mark_clean_ready) $fatal(1, "random L2: mark-clean not ready");
          tick(); @(negedge clock); mark_clean_valid = 0;
          entry_invalidate_valid = 1; entry_invalidate_line_addr = addr[set][slot]; #1;
          if (!entry_invalidate_ready) $fatal(1, "random L2: invalidate not ready");
          tick(); @(negedge clock); entry_invalidate_valid = 0;
          lookup_addr = addr[set][slot]; #1;
          if (lookup_hit) $fatal(1, "random L2: evicted line still hits");
          evictions++;
        end
        addr[set][slot] = fill;
        dirty[set][slot] = 1'($urandom);
        base[set][slot] = {$urandom, $urandom};
        write_line(fill, dirty[set][slot], base[set][slot]);
        valid[set][slot] = 1'b1;
        newest[set] = slot;
        state[set][slot] = DIR_I; sharers[set][slot] = 2'b00; owner[set][slot] = 1'b0;
      end else begin
        slot = $urandom_range(1);
        if (!valid[set][slot]) continue;
      end
      case ($urandom_range(2))
        0: begin state[set][slot] = DIR_I; sharers[set][slot] = 2'b00; owner[set][slot] = 1'b0; end
        1: begin state[set][slot] = DIR_S; sharers[set][slot] = 2'($urandom_range(3, 1)); owner[set][slot] = 1'b0; end
        default: begin state[set][slot] = DIR_U; sharers[set][slot] = 2'b00; owner[set][slot] = 1'($urandom); end
      endcase
      write_directory(addr[set][slot], state[set][slot], sharers[set][slot], owner[set][slot]);
      // Every resident entry must be intact after each operation.
      for (int s = 0; s < 4; s++)
        for (int w = 0; w < 2; w++)
          if (valid[s][w]) begin
            lookup_addr = addr[s][w]; #1;
            if (!lookup_hit || (lookup_dir_state != state[s][w]) ||
                (lookup_sharers != sharers[s][w]) || (lookup_owner_id != owner[s][w]))
              $fatal(1, "random L2: entry %08x was disturbed", addr[s][w]);
          end
      start = 3'($urandom);
      @(negedge clock);
      line_rd_valid = 1; line_rd_addr = addr[set][slot]; line_rd_start_beat = start; #1;
      if (!line_rd_ready || !line_rd_hit) $fatal(1, "random L2: resident line read missed");
      tick(); @(negedge clock); line_rd_valid = 0; line_data_ready = 1;
      for (int beat = 0; beat < 8; beat++) begin
        #1;
        if (!line_data_valid || (line_data_beat_idx != 3'(start + 3'(beat))) ||
            (line_data != (base[set][slot] + 64'(line_data_beat_idx))) ||
            (line_data_last != (beat == 7)))
          $fatal(1, "random L2: read data mismatch %08x beat %0d", addr[set][slot], beat);
        tick(); @(negedge clock);
      end
      line_data_ready = 0;
    end
    line_rd_start_beat = 3'd0;
    if (protocol_error || (evictions == 0))
      $fatal(1, "random L2: protocol_error=%b evictions=%0d", protocol_error, evictions);
    $display("PASS: random L2 array traffic, %0d operations, %0d evictions", operations, evictions);
  endtask


  // Randomized per-way bank contention: the line read port and both grant
  // ports stream random lines concurrently with random backpressure, while
  // full-line rewrites steal banks. Covers every round-robin pointer value
  // against every requester, requests accepted without a bank grant, and
  // beats consumed while the bank is lent to another stream.
  task automatic test_random_port_contention(input int cycles);
    logic [63:0] model [0:3][0:1][0:7];
    logic [31:0] laddr [0:3][0:1];
    bit active [0:2];
    int ps [0:2], pw [0:2], got [0:2], wait_c [0:2];
    logic [2:0] pst [0:2];
    bit wr_active;
    int wr_s, wr_w, wr_beat, done_streams, done_writes;
    logic [63:0] wr_base;
    int unsigned seed;
    seed = 32'h16C0_12A2;
    reset_l2_case();
    for (int st = 0; st < 4; st++)
      for (int w = 0; w < 2; w++) begin
        logic [63:0] b0;
        laddr[st][w] = 32'h0000_8000 + w * 32'h100 + st * 32'h40;
        b0 = {rnd(seed), rnd(seed)};
        write_directory(laddr[st][w], DIR_U, 2'b00, 1'b0);
        write_line(laddr[st][w], 1'b0, b0);
        for (int b = 0; b < 8; b++) model[st][w][b] = b0 + 64'(b);
      end
    lookup_addr = laddr[0][0]; #1;
    for (int st = 0; st < 4; st++)
      for (int w = 0; w < 2; w++) begin
        lookup_addr = laddr[st][w]; #1;
        if (!lookup_hit) $fatal(1, "contention: line %08x not resident", laddr[st][w]);
      end
    active = '{default: 1'b0}; got = '{default: 0}; wait_c = '{default: 0};
    wr_active = 0; done_streams = 0; done_writes = 0;
    for (int c = 0; c < cycles; c++) begin
      @(negedge clock);
      // Write port: rewrite a line that no read stream is using.
      if (!wr_active && (rnd(seed) % 6) == 0) begin
        int ts, tw;
        bit busy;
        ts = rnd(seed) % 4; tw = rnd(seed) % 2; busy = 0;
        for (int p = 0; p < 3; p++) if (active[p] && ps[p] == ts && pw[p] == tw) busy = 1;
        if (!busy) begin
          wr_active = 1; wr_s = ts; wr_w = tw; wr_beat = 0;
          wr_base = {rnd(seed), rnd(seed)};
        end
      end
      line_wr_valid = wr_active;
      if (wr_active) begin
        line_wr_addr = laddr[wr_s][wr_w]; line_wr_dirty = 1'b1;
        line_wr_beat_idx = 3'(wr_beat); line_wr_data = wr_base ^ {8{8'(wr_beat)}};
        line_wr_last = (wr_beat == 7);
      end else begin
        line_wr_last = 1'b0;
      end
      // Read ports: start new requests or drive random backpressure.
      for (int p = 0; p < 3; p++) begin
        bit req;
        req = 0;
        if (!active[p] && (rnd(seed) % 2) == 0) begin
          ps[p] = rnd(seed) % 4; pw[p] = rnd(seed) % 2;
          if (!(wr_active && ps[p] == wr_s && pw[p] == wr_w)) req = 1;
          pst[p] = 3'(rnd(seed));
        end
        if (p == 0) begin
          line_rd_valid = req; line_rd_addr = laddr[ps[p]][pw[p]];
          line_rd_start_beat = pst[p];
          line_data_ready = active[p] && ((rnd(seed) % 3) != 0);
        end else begin
          gnt_rd_valid[p-1] = req; gnt_rd_addr[p-1] = laddr[ps[p]][pw[p]];
          gnt_rd_start_beat[p-1] = pst[p];
          gnt_data_ready[p-1] = active[p] && ((rnd(seed) % 3) != 0);
        end
      end
      #1;
      if (wr_active) begin
        if (!line_wr_ready) $fatal(1, "contention: rewrite backpressured");
        model[wr_s][wr_w][wr_beat] = line_wr_data;
        wr_beat++;
        if (wr_beat == 8) begin wr_active = 0; done_writes++; end
      end
      for (int p = 0; p < 3; p++) begin
        bit v, r, h, rv, rh, lst;
        logic [2:0] bi;
        logic [63:0] d;
        if (p == 0) begin
          v = line_data_valid; r = line_data_ready; bi = line_data_beat_idx;
          d = line_data; lst = line_data_last;
          rv = line_rd_valid; h = line_rd_ready; rh = line_rd_hit;
        end else begin
          v = gnt_data_valid[p-1]; r = gnt_data_ready[p-1]; bi = gnt_data_beat_idx[p-1];
          d = gnt_data[p-1]; lst = gnt_data_last[p-1];
          rv = gnt_rd_valid[p-1]; h = gnt_rd_ready[p-1]; rh = gnt_rd_hit[p-1];
        end
        if (active[p]) begin
          if (v) begin
            logic [2:0] eb;
            eb = pst[p] + 3'(got[p]);
            if (bi !== eb || d !== model[ps[p]][pw[p]][eb] || lst !== (got[p] == 7))
              $fatal(1, "contention: port %0d beat %0d got %0d/%016h exp %0d/%016h",
                     p, got[p], bi, d, eb, model[ps[p]][pw[p]][eb]);
            if (r) begin
              got[p]++; wait_c[p] = 0;
              if (got[p] == 8) begin active[p] = 0; done_streams++; end
            end
          end
          if (active[p] && (++wait_c[p] > 100))
            $fatal(1, "contention: port %0d starved", p);
        end else if (rv) begin
          if (!h || !rh) $fatal(1, "contention: port %0d request ready=%b hit=%b", p, h, rh);
          active[p] = 1; got[p] = 0; wait_c[p] = 0;
        end
      end
      tick();
    end
    // Drain open streams.
    @(negedge clock);
    line_wr_valid = 0; line_wr_last = 0; line_rd_valid = 0;
    gnt_rd_valid = '{default: 1'b0};
    line_data_ready = 1; gnt_data_ready = '{default: 1'b1};
    repeat (24) tick();
    @(negedge clock);
    line_data_ready = 0; gnt_data_ready = '{default: 1'b0}; line_rd_start_beat = 3'd0;
    gnt_rd_start_beat = '{default: 3'd0};
    #1;
    if (protocol_error || line_data_valid || gnt_data_valid[0] || gnt_data_valid[1])
      $fatal(1, "contention: protocol_error=%b or stream left open", protocol_error);
    $display("PASS: random L2 port contention, %0d streams, %0d rewrites", done_streams, done_writes);
  endtask

  initial begin
    lookup_addr = 0; dir_write_valid = 0; dir_write_line_addr = 0;
    dir_write_state = DIR_I; dir_write_sharers = 0; dir_write_owner_id = 0;
    alloc_addr = 0; entry_invalidate_valid = 0;
    entry_invalidate_line_addr = 0; mark_clean_valid = 0;
    mark_clean_line_addr = 0; line_wr_valid = 0; line_wr_addr = 0;
    line_wr_dirty = 0; line_wr_beat_idx = 0; line_wr_data = 0;
    line_wr_last = 0; line_rd_valid = 0; line_rd_addr = 0;
    line_data_ready = 0;
    repeat (3) tick();
    @(negedge clock); reset = 0;

    write_directory(32'h1000, DIR_U, 2'b00, 1'b0);
    write_line(32'h1000, 1'b1, 64'hC000_0000_0000_0000);
    lookup_addr = 32'h1000; #1;
    if (!lookup_hit || lookup_dir_state != DIR_U || lookup_owner_id != 0 ||
        lookup_sharers != 0)
      $fatal(1, "L2 directory lookup mismatch");

    // Eight-beat read port must hold its beat and payload while stalled.
    @(negedge clock); line_rd_valid = 1; line_rd_addr = 32'h1000; #1;
    if (!line_rd_ready || !line_rd_hit) $fatal(1, "L2 line read miss");
    tick();
    @(negedge clock); line_rd_valid = 0; #1;
    if (!line_data_valid || line_data_beat_idx != 0 ||
        line_data != 64'hC000_0000_0000_0000 || line_data_last)
      $fatal(1, "L2 beat zero mismatch");
    repeat (2) begin tick(); #1;
      if (!line_data_valid || line_data_beat_idx != 0 ||
          line_data != 64'hC000_0000_0000_0000)
        $fatal(1, "L2 read payload changed under stall");
    end
    for (int beat = 0; beat < 8; beat++) begin
      if (!line_data_valid || line_data_beat_idx != beat[2:0] ||
          line_data != (64'hC000_0000_0000_0000 + beat) ||
          line_data_last != (beat == 7))
        $fatal(1, "L2 line data mismatch beat %0d", beat);
      @(negedge clock); line_data_ready = 1; tick();
      @(negedge clock); line_data_ready = 0; #1;
    end

    // A second tag in this set fills the last way; third allocation reports
    // the live round-robin victim without evicting it automatically.
    write_directory(32'h1100, DIR_S, 2'b11, 1'b0);
    write_line(32'h1100, 1'b0, 64'hD000_0000_0000_0000);
    alloc_addr = 32'h1200; #1;
    if (!alloc_victim_valid || alloc_victim_addr != 32'h1000 ||
        alloc_victim_dir_state != DIR_U || !alloc_victim_dirty)
      $fatal(1, "L2 live victim report mismatch");

    // The commit of a stale Put clears a line that is no longer in L2. It is
    // accepted even when the set is full, and leaves the set unchanged.
    write_directory(32'h1200, DIR_I, 2'b00, 1'b0);
    lookup_addr = 32'h1200; alloc_addr = 32'h1200; #1;
    if (lookup_hit || !alloc_victim_valid || alloc_victim_addr != 32'h1000 ||
        alloc_victim_dir_state != DIR_U)
      $fatal(1, "absent-line Directory clear disturbed a full L2 set");

    // Reclaim is allowed only after directory is invalid and data is clean.
    write_directory(32'h1000, DIR_I, 2'b00, 1'b0);
    @(negedge clock); mark_clean_valid = 1; mark_clean_line_addr = 32'h1000;
    #1; if (!mark_clean_ready) $fatal(1, "mark-clean not ready");
    tick(); @(negedge clock); mark_clean_valid = 0;
    @(negedge clock); entry_invalidate_valid = 1;
    entry_invalidate_line_addr = 32'h1000; #1;
    if (!entry_invalidate_ready) $fatal(1, "entry invalidate not ready");
    tick(); @(negedge clock); entry_invalidate_valid = 0;
    alloc_addr = 32'h1200; #1;
    if (alloc_victim_valid || alloc_way != 1)
      $fatal(1, "invalidated slot was not made allocatable");
    // With a free way it must not allocate an entry without data either.
    write_directory(32'h1200, DIR_I, 2'b00, 1'b0);
    lookup_addr = 32'h1200; #1;
    if (lookup_hit || alloc_victim_valid || alloc_way != 1)
      $fatal(1, "absent-line Directory clear allocated a phantom L2 entry");
    $display("PASS: absent-line Directory clear is accepted and dropped");

    if (protocol_error) $fatal(1, "unexpected L2 protocol_error");

    test_dual_grant_streams();
    test_same_way_sram_arbitration();
    test_random_array(2000);
    test_rejected_l2_operations();
    test_random_port_contention(20000);

    // Reset, then send a skipped write beat and require a sticky protocol
    // fault instead of accepting an incomplete cache line as complete.
    reset_l2_case();
    line_wr_valid = 1; line_wr_addr = 32'h4000; line_wr_dirty = 1;
    line_wr_beat_idx = 0; line_wr_data = 64'h1; line_wr_last = 0;
    tick(); @(negedge clock);
    line_wr_beat_idx = 2; line_wr_data = 64'h3;
    #1; if (!line_wr_ready) $fatal(1, "malformed L2 write beat was not accepted");
    tick(); @(negedge clock); line_wr_valid = 0;
    if (!protocol_error) $fatal(1, "malformed L2 write did not latch protocol_error");
    $display("PASS SharedL2DirectoryArray_tb");
    $finish;
  end
endmodule
