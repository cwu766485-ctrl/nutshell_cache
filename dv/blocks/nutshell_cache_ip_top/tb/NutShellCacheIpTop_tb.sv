`timescale 1ns/1ps

module NutShellCacheIpTop_tb;
  localparam int TXN_ID_WIDTH = coherence_protocol_pkg::TXN_ID_WIDTH;

  logic                    clk = 1'b0;
  logic                    rst_n = 1'b0;
  always #5 clk = ~clk;

  logic                    cpu0_req_valid, cpu0_req_ready;
  logic [31:0]             cpu0_req_addr;
  logic                    cpu0_req_write;
  logic [7:0]              cpu0_req_wmask;
  logic [63:0]             cpu0_req_wdata;
  logic                    cpu0_resp_valid, cpu0_resp_ready;
  logic [31:0]             cpu0_resp_addr;
  logic                    cpu0_resp_write;
  logic [63:0]             cpu0_resp_rdata;
  logic [TXN_ID_WIDTH-1:0] cpu0_resp_txn_id;

  logic                    cpu1_req_valid, cpu1_req_ready;
  logic [31:0]             cpu1_req_addr;
  logic                    cpu1_req_write;
  logic [7:0]              cpu1_req_wmask;
  logic [63:0]             cpu1_req_wdata;
  logic                    cpu1_resp_valid, cpu1_resp_ready;
  logic [31:0]             cpu1_resp_addr;
  logic                    cpu1_resp_write;
  logic [63:0]             cpu1_resp_rdata;
  logic [TXN_ID_WIDTH-1:0] cpu1_resp_txn_id;

  logic                    mmio_req_valid, mmio_req_ready;
  logic [31:0]             mmio_req_addr;
  logic [2:0]              mmio_req_size;
  logic                    mmio_req_write;
  logic [7:0]              mmio_req_wmask;
  logic [63:0]             mmio_req_wdata;
  logic                    mmio_resp_valid, mmio_resp_ready;
  logic [63:0]             mmio_resp_rdata;

  logic                    s_apb_psel, s_apb_penable, s_apb_pwrite;
  logic [31:0]             s_apb_paddr, s_apb_pwdata, s_apb_prdata;
  logic                    s_apb_pready, s_apb_pslverr;

  logic [TXN_ID_WIDTH-1:0] m_axi_arid;
  logic [31:0]             m_axi_araddr;
  logic [7:0]              m_axi_arlen;
  logic [2:0]              m_axi_arsize;
  logic [1:0]              m_axi_arburst;
  logic                    m_axi_arlock;
  logic [3:0]              m_axi_arcache, m_axi_arqos, m_axi_arregion;
  logic [2:0]              m_axi_arprot;
  logic                    m_axi_arvalid, m_axi_arready;
  logic [TXN_ID_WIDTH-1:0] m_axi_rid;
  logic [63:0]             m_axi_rdata;
  logic [1:0]              m_axi_rresp;
  logic                    m_axi_rlast, m_axi_rvalid, m_axi_rready;

  logic [TXN_ID_WIDTH-1:0] m_axi_awid;
  logic [31:0]             m_axi_awaddr;
  logic [7:0]              m_axi_awlen;
  logic [2:0]              m_axi_awsize;
  logic [1:0]              m_axi_awburst;
  logic                    m_axi_awlock;
  logic [3:0]              m_axi_awcache, m_axi_awqos, m_axi_awregion;
  logic [2:0]              m_axi_awprot;
  logic                    m_axi_awvalid, m_axi_awready;
  logic [63:0]             m_axi_wdata;
  logic [7:0]              m_axi_wstrb;
  logic                    m_axi_wlast, m_axi_wvalid, m_axi_wready;
  logic [TXN_ID_WIDTH-1:0] m_axi_bid;
  logic [1:0]              m_axi_bresp;
  logic                    m_axi_bvalid, m_axi_bready;

  logic                    fatal_error, protocol_error;
  logic [7:0]              error_status;

  NutShellCacheIpTop dut (.*);

  // xorshift32 ($urandom(seed) re-seeds on every call).
  int unsigned seed = 32'h16C0_1F70;
  function automatic int unsigned rnd();
    seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5;
    return seed;
  endfunction

  // Error injection knobs for the AXI responder.
  logic [1:0] inj_rresp = 2'b00;
  logic [1:0] inj_bresp = 2'b00;
  // Random CPU response backpressure.
  bit rand_resp_ready = 1'b0;
  always @(negedge clk) begin
    if (rand_resp_ready) begin
      cpu0_resp_ready = (rnd() % 3) != 0;
      cpu1_resp_ready = (rnd() % 3) != 0;
    end
  end

  // Simple AXI4 64-bit slave backing memory (associative array)
  logic [63:0] axi_mem [logic [31:3]];
  function automatic logic [63:0] init_word(input logic [31:0] a);
    init_word = {32'hFACE_0000 | a[31:16], a[15:3], 19'h5A3};
  endfunction

  typedef struct packed {
    logic                    valid;
    logic [TXN_ID_WIDTH-1:0] id;
    logic [31:0]             addr;
    logic [2:0]              beat;
    logic [3:0]              delay;
  } rd_slot_t;

  rd_slot_t rd_q [0:3];
  logic                    aw_pending_q;
  logic [TXN_ID_WIDTH-1:0] aw_id_q;
  logic [31:0]             aw_addr_q;
  logic [2:0]              w_beat_q;
  logic                    b_valid_q;
  logic [TXN_ID_WIDTH-1:0] b_id_q;
  int                      axi_cyc_q;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      for (int i = 0; i < 4; i++) rd_q[i] <= '0;
      aw_pending_q <= 1'b0;
      aw_id_q <= '0;
      aw_addr_q <= '0;
      w_beat_q <= '0;
      b_valid_q <= 1'b0;
      b_id_q <= '0;
      axi_cyc_q <= 0;
    end else begin
      axi_cyc_q <= axi_cyc_q + 1;
      // Check AXI4 constant attributes
      if (m_axi_arvalid) begin
        if (m_axi_arlen !== 8'd7 || m_axi_arsize !== 3'b011 ||
            m_axi_arburst !== 2'b01 || m_axi_arlock !== 1'b0 ||
            m_axi_arcache !== 4'b0011 || m_axi_arprot !== 3'b000 ||
            m_axi_arqos !== 4'b0000 || m_axi_arregion !== 4'b0000)
          $fatal(1, "AXI AR attribute violation");
      end
      if (m_axi_awvalid) begin
        if (m_axi_awlen !== 8'd7 || m_axi_awsize !== 3'b011 ||
            m_axi_awburst !== 2'b01 || m_axi_awlock !== 1'b0 ||
            m_axi_awcache !== 4'b0011 || m_axi_awprot !== 3'b000 ||
            m_axi_awqos !== 4'b0000 || m_axi_awregion !== 4'b0000)
          $fatal(1, "AXI AW attribute violation");
      end

      // AR accept
      if (m_axi_arvalid && m_axi_arready) begin
        bit placed;
        placed = 1'b0;
        for (int i = 0; i < 4; i++) begin
          if (!rd_q[i].valid && !placed) begin
            rd_q[i].valid <= 1'b1;
            rd_q[i].id    <= m_axi_arid;
            rd_q[i].addr  <= {m_axi_araddr[31:6], 6'b0};
            rd_q[i].beat  <= 3'd0;
            // Random latency lets several refills overlap.
            rd_q[i].delay <= 4'(2 + ($urandom % 14));
            placed = 1'b1;
          end
        end
        if (!placed) $fatal(1, "AXI AR overflow");
      end

      // R countdown & beat send (slot 0..3)
      for (int i = 0; i < 4; i++) begin
        if (rd_q[i].valid && rd_q[i].delay > 0)
          rd_q[i].delay <= rd_q[i].delay - 4'd1;
      end
      if (m_axi_rvalid && m_axi_rready) begin
        for (int i = 0; i < 4; i++) begin
          if (rd_q[i].valid && (rd_q[i].delay == 0) && (rd_q[i].id == m_axi_rid)) begin
            if (rd_q[i].beat == 3'd7) rd_q[i].valid <= 1'b0;
            else rd_q[i].beat <= rd_q[i].beat + 3'd1;
            break;
          end
        end
      end

      // AW / W / B
      if (m_axi_awvalid && m_axi_awready) begin
        aw_pending_q <= 1'b1;
        aw_id_q <= m_axi_awid;
        aw_addr_q <= {m_axi_awaddr[31:6], 6'b0};
        w_beat_q <= 3'd0;
      end
      if (m_axi_wvalid && m_axi_wready) begin
        logic [31:3] wkey;
        wkey = {aw_addr_q[31:6], w_beat_q};
        axi_mem[wkey] = m_axi_wdata;
        if (m_axi_wlast) begin
          aw_pending_q <= 1'b0;
          b_valid_q <= 1'b1;
          b_id_q <= aw_id_q;
        end else begin
          w_beat_q <= w_beat_q + 3'd1;
        end
      end
      if (m_axi_bvalid && m_axi_bready) b_valid_q <= 1'b0;
    end
  end

  always_comb begin
    m_axi_arready = rst_n && ((axi_cyc_q % 5) != 0);
    m_axi_awready = rst_n && !aw_pending_q && !b_valid_q;
    m_axi_wready  = rst_n && aw_pending_q;
    m_axi_bvalid  = b_valid_q;
    m_axi_bid     = b_id_q;
    m_axi_bresp   = b_valid_q ? inj_bresp : 2'b00;

    m_axi_rvalid = 1'b0;
    m_axi_rid    = '0;
    m_axi_rdata  = 64'b0;
    m_axi_rresp  = 2'b00;
    m_axi_rlast  = 1'b0;
    for (int i = 0; i < 4; i++) begin
      if (rd_q[i].valid && (rd_q[i].delay == 0)) begin
        logic [31:3] rkey;
        rkey = {rd_q[i].addr[31:6], rd_q[i].beat};
        m_axi_rvalid = 1'b1;
        m_axi_rid    = rd_q[i].id;
        m_axi_rdata  = axi_mem.exists(rkey) ? axi_mem[rkey] :
                       init_word({rd_q[i].addr[31:6], rd_q[i].beat, 3'b0});
        m_axi_rlast  = (rd_q[i].beat == 3'd7);
        m_axi_rresp  = inj_rresp;
        break;
      end
    end
  end

  // Simple MMIO responder
  logic mmio_pend_q;
  logic [31:0] mmio_addr_q;
  logic mmio_wr_q;
  logic [63:0] mmio_wdata_q;
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      mmio_pend_q <= 1'b0;
      mmio_addr_q <= '0;
      mmio_wr_q <= 1'b0;
      mmio_wdata_q <= '0;
    end else begin
      if (mmio_req_valid && mmio_req_ready) begin
        mmio_pend_q <= 1'b1;
        mmio_addr_q <= mmio_req_addr;
        mmio_wr_q <= mmio_req_write;
        mmio_wdata_q <= mmio_req_wdata;
      end else if (mmio_resp_valid && mmio_resp_ready) begin
        mmio_pend_q <= 1'b0;
      end
    end
  end
  assign mmio_req_ready = rst_n && !mmio_pend_q;
  assign mmio_resp_valid = rst_n && mmio_pend_q;
  function automatic logic [63:0] mmio_word(input logic [31:0] a);
    mmio_word = {a ^ 32'hABBA_0007, ~a};
  endfunction
  assign mmio_resp_rdata = mmio_wr_q ? 64'b0 : mmio_word(mmio_addr_q);
  logic [31:0] mmio_last_waddr;
  logic [7:0]  mmio_last_wmask;
  logic [63:0] mmio_last_wdata;
  always @(posedge clk)
    if (mmio_req_valid && mmio_req_ready && mmio_req_write) begin
      mmio_last_waddr <= mmio_req_addr;
      mmio_last_wmask <= mmio_req_wmask;
      mmio_last_wdata <= mmio_req_wdata;
    end

  // Helper tasks
  task automatic cpu_op(
    input int core,
    input logic [31:0] addr,
    input logic wr,
    input logic [7:0] wmask,
    input logic [63:0] wdata,
    output logic [63:0] rdata
  );
    int timeout;
    bit resp_seen;
    begin
      resp_seen = 1'b0;
      @(negedge clk);
      if (core == 0) begin
        cpu0_req_valid = 1'b1; cpu0_req_addr = addr; cpu0_req_write = wr;
        cpu0_req_wmask = wmask; cpu0_req_wdata = wdata;
      end else begin
        cpu1_req_valid = 1'b1; cpu1_req_addr = addr; cpu1_req_write = wr;
        cpu1_req_wmask = wmask; cpu1_req_wdata = wdata;
      end
      timeout = 0;
      do begin
        @(posedge clk);
        if ((core == 0 && cpu0_resp_valid && cpu0_resp_ready) ||
            (core == 1 && cpu1_resp_valid && cpu1_resp_ready)) begin
          rdata = (core == 0) ? cpu0_resp_rdata : cpu1_resp_rdata;
          resp_seen = 1'b1;
        end
        #1;
        timeout++;
        if (timeout > 200) $fatal(1, "CPU req ready timeout core=%0d", core);
      end while (!(core == 0 ? cpu0_req_ready : cpu1_req_ready));

      @(negedge clk);
      if (core == 0) cpu0_req_valid = 1'b0;
      else           cpu1_req_valid = 1'b0;

      timeout = 0;
      while (!resp_seen) begin
        @(posedge clk);
        if ((core == 0 && cpu0_resp_valid && cpu0_resp_ready) ||
            (core == 1 && cpu1_resp_valid && cpu1_resp_ready)) begin
          rdata = (core == 0) ? cpu0_resp_rdata : cpu1_resp_rdata;
          resp_seen = 1'b1;
        end else begin
          #1;
          timeout++;
          if (timeout > 1000) begin
            $display("TIMEOUT DEBUG core=%0d cpu_state=%06b engine_state=%0d dir_ctx=%04b mshr=%04b arvalid=%0b rvalid=%0b awvalid=%0b bvalid=%0b",
                     core,
                     dut.u_subsystem.cache_core.monitor_cpu_state,
                     dut.u_subsystem.cache_core.monitor_engine_state,
                     dut.u_subsystem.cache_core.monitor_directory_active_contexts,
                     dut.u_subsystem.cache_core.monitor_mem_mshr_valid,
                     m_axi_arvalid, m_axi_rvalid, m_axi_awvalid, m_axi_bvalid);
            $fatal(1, "CPU resp valid timeout core=%0d", core);
          end
        end
      end
    end
  endtask

  task automatic apb_txn(
    input logic pwrite,
    input logic [31:0] paddr,
    input logic [31:0] pwdata,
    output logic [31:0] prdata,
    output logic pslverr
  );
    begin
      @(negedge clk);
      s_apb_psel = 1'b1; s_apb_penable = 1'b0;
      s_apb_pwrite = pwrite; s_apb_paddr = paddr; s_apb_pwdata = pwdata;
      @(posedge clk);
      @(negedge clk);
      s_apb_penable = 1'b1;
      #1;
      if (!s_apb_pready) $fatal(1, "APB pready not asserted");
      prdata = s_apb_prdata;
      pslverr = s_apb_pslverr;
      @(posedge clk);
      @(negedge clk);
      s_apb_psel = 1'b0; s_apb_penable = 1'b0; s_apb_pwrite = 1'b0;
    end
  endtask


  // ---------------------------------------------------------------------
  // Randomized traffic with a scoreboard.
  logic [63:0] model [logic [31:3]];
  function automatic logic [63:0] model_rd(input logic [31:0] a);
    model_rd = model.exists(a[31:3]) ? model[a[31:3]] : init_word({a[31:3], 3'b0});
  endfunction
  function automatic void model_wr(input logic [31:0] a, input logic [7:0] m,
                                   input logic [63:0] d);
    logic [63:0] w;
    w = model_rd(a);
    for (int b = 0; b < 8; b++) if (m[b]) w[b*8 +: 8] = d[b*8 +: 8];
    model[a[31:3]] = w;
  endfunction

  // Cacheable line: random tag, set index from a small list so lines
  // conflict in L1/L2 and force evictions and dirty writebacks.
  // Two complementary set indices per pool: every index bit toggles, and
  // three quarters of each pool lands in two L2 sets, so victims and dirty
  // writebacks are frequent.
  logic [8:0] set_list [0:3];
  function automatic logic [31:0] rand_line(input int group);
    logic [31:0] a;
    a = rnd();
    if ((rnd() % 4) != 0) a[14:6] = set_list[group * 2 + (rnd() % 2)];
    a[5:0] = 6'b0;
    if (a >= 32'h3000_0000 && a < 32'h8000_0000) a[31] = 1'b1;
    return a;
  endfunction

  task automatic rand_cpu_ops(input int core, input logic [31:0] pool [0:47], input int n);
    logic [63:0] rd;
    for (int i = 0; i < n; i++) begin
      logic [31:0] a;
      logic [7:0]  m;
      logic [63:0] d;
      a = pool[rnd() % 48] | {26'b0, 3'(rnd()), 3'b0};
      if ((rnd() % 2) == 0) begin
        m = 8'(rnd()) | (8'd1 << (rnd() % 8));
        d = {rnd(), rnd()};
        model_wr(a, m, d);
        cpu_op(core, a, 1'b1, m, d, rd);
      end else begin
        logic [63:0] e;
        e = model_rd(a);
        cpu_op(core, a, 1'b0, 8'h00, 64'h0, rd);
        if (rd !== e) $fatal(1, "random read core%0d %08h got %016h exp %016h", core, a, rd, e);
      end
    end
  endtask

  task automatic reset_ip;
    @(negedge clk); rst_n = 1'b0;
    inj_rresp = 2'b00; inj_bresp = 2'b00;
    repeat (5) @(posedge clk);
    @(negedge clk); rst_n = 1'b1;
    #1;
    if (fatal_error || protocol_error || error_status !== 8'h00)
      $fatal(1, "IP reset left error flags: status=%02h", error_status);
  endtask

  // Issue one request and wait until an error flag is raised (or the
  // response arrives). Never fatal on a missing response.
  task automatic cpu_try(input int core, input logic [31:0] addr, input logic wr,
                         output bit got_err);
    int t;
    @(negedge clk);
    if (core == 0) begin
      cpu0_req_valid = 1; cpu0_req_addr = addr; cpu0_req_write = wr;
      cpu0_req_wmask = 8'hFF; cpu0_req_wdata = {rnd(), rnd()};
    end else begin
      cpu1_req_valid = 1; cpu1_req_addr = addr; cpu1_req_write = wr;
      cpu1_req_wmask = 8'hFF; cpu1_req_wdata = {rnd(), rnd()};
    end
    got_err = 0;
    for (t = 0; t < 600; t++) begin
      @(posedge clk); #1;
      if ((core == 0 && cpu0_req_ready) || (core == 1 && cpu1_req_ready)) begin
        @(negedge clk); cpu0_req_valid = 0; cpu1_req_valid = 0;
      end
      if (fatal_error || protocol_error) begin got_err = 1; break; end
      if ((core == 0 && cpu0_resp_valid) || (core == 1 && cpu1_resp_valid)) break;
    end
    @(negedge clk); cpu0_req_valid = 0; cpu1_req_valid = 0;
    repeat (50) begin
      @(posedge clk); #1;
      if (fatal_error || protocol_error) got_err = 1;
    end
  endtask


  // Pipelined cold reads: a core issues its next request without waiting for
  // the previous response (secondary miss), so up to four refills overlap.
  // Responses are matched by address (reads only, so order is free).
  int peak_rd_outstanding = 0;
  always @(posedge clk) begin
    int n;
    n = 0;
    for (int i = 0; i < 4; i++) if (rd_q[i].valid) n++;
    if (n > peak_rd_outstanding) peak_rd_outstanding = n;
  end

  task automatic pipelined_reads(input int core, input int n);
    int issued, done, t;
    issued = 0; done = 0; t = 0;
    fork
      while (issued < n) begin
        logic [31:0] a;
        a = rnd() & 32'hFFFF_FFF8;
        if (a >= 32'h3000_0000 && a < 32'h8000_0000) a[31] = 1'b1;
        @(negedge clk);
        if (core == 0) begin
          cpu0_req_valid = 1; cpu0_req_addr = a; cpu0_req_write = 0;
          cpu0_req_wmask = 0;
        end else begin
          cpu1_req_valid = 1; cpu1_req_addr = a; cpu1_req_write = 0;
          cpu1_req_wmask = 0;
        end
        do @(posedge clk);
        while (!(core == 0 ? cpu0_req_ready : cpu1_req_ready));
        issued++;
        #1;
        if (core == 0) cpu0_req_valid = 0; else cpu1_req_valid = 0;
      end
      while (done < n) begin
        @(posedge clk);
        if (core == 0 && cpu0_resp_valid && cpu0_resp_ready) begin
          if (cpu0_resp_write || cpu0_resp_rdata !== model_rd(cpu0_resp_addr))
            $fatal(1, "pipelined core0 %08h got %016h", cpu0_resp_addr, cpu0_resp_rdata);
          done++;
        end
        if (core == 1 && cpu1_resp_valid && cpu1_resp_ready) begin
          if (cpu1_resp_write || cpu1_resp_rdata !== model_rd(cpu1_resp_addr))
            $fatal(1, "pipelined core1 %08h got %016h", cpu1_resp_addr, cpu1_resp_rdata);
          done++;
        end
        if (++t > 200 * n) $fatal(1, "pipelined reads core%0d stalled %0d/%0d", core, done, n);
      end
    join
  endtask

  task automatic test_random_traffic;
    logic [31:0] pool0 [0:47];
    logic [31:0] pool1 [0:47];
    logic [31:0] pool2 [0:47];
    logic [63:0] rd;
    for (int g = 0; g < 2; g++) begin
      set_list[g * 2] = 9'(rnd());
      set_list[g * 2 + 1] = ~set_list[g * 2];
    end
    for (int i = 0; i < 48; i++) begin
      pool0[i] = rand_line(0);
      pool1[i] = rand_line(1);
      pool2[i] = (i % 2) ? pool0[i] : pool1[i];
    end
    rand_resp_ready = 1'b1;
    // Concurrent: each core owns a private pool.
    fork
      rand_cpu_ops(0, pool0, 1500);
      rand_cpu_ops(1, pool1, 1500);
    join
    // Sequential: both cores share lines (migratory and shared data).
    for (int i = 0; i < 1500; i++) rand_cpu_ops(rnd() % 2, pool2, 1);
    // MMIO: random window addresses, masks and data.
    for (int i = 0; i < 300; i++) begin
      logic [31:0] a;
      logic [7:0]  m;
      logic [63:0] d;
      int core;
      core = rnd() % 2;
      a = 32'h3000_0000 + ((rnd() % 32'h5000_0000) & 32'hFFFF_FFF8);
      m = 8'(rnd()); d = {rnd(), rnd()};
      if ((rnd() % 2) == 0) begin
        cpu_op(core, a, 1'b1, m, d, rd);
        if (mmio_last_waddr !== a || mmio_last_wmask !== m || mmio_last_wdata !== d)
          $fatal(1, "MMIO write mismatch %08h/%02h/%016h", mmio_last_waddr,
                 mmio_last_wmask, mmio_last_wdata);
      end else begin
        cpu_op(core, a, 1'b0, 8'h00, 64'h0, rd);
        if (rd !== mmio_word(a)) $fatal(1, "MMIO read %08h got %016h", a, rd);
      end
    end
    fork
      pipelined_reads(0, 300);
      pipelined_reads(1, 300);
    join
    if (peak_rd_outstanding < 3)
      $fatal(1, "pipelined reads never overlapped 3 refills: peak=%0d", peak_rd_outstanding);
    $display("PASS: pipelined cold reads, peak %0d outstanding AXI reads", peak_rd_outstanding);
    rand_resp_ready = 1'b0;
    @(negedge clk); cpu0_resp_ready = 1; cpu1_resp_ready = 1;
    // APB: random addresses and data; only reads of mapped registers succeed.
    for (int i = 0; i < 300; i++) begin
      logic [31:0] pa, pd, prd;
      logic pw, perr, mapped;
      pa = ((rnd() % 2) == 0) ? 32'(4 * (rnd() % 5)) : rnd();
      pw = (rnd() % 4) == 0;
      pd = rnd();
      mapped = (pa == 32'h00) || (pa == 32'h04) || (pa == 32'h08) ||
               (pa == 32'h0c) || (pa == 32'h10);
      apb_txn(pw, pa, pd, prd, perr);
      if (perr !== (pw || !mapped)) $fatal(1, "APB %08h write=%0b pslverr=%0b", pa, pw, perr);
      if (!perr && pa == 32'h10 && prd != 0) $fatal(1, "APB error status %08h", prd);
    end
    if (fatal_error || protocol_error || error_status !== 8'h00)
      $fatal(1, "random traffic raised errors: %02h", error_status);
    $display("PASS: IP top random traffic (4500 coherent ops, 300 MMIO, 300 APB)");
  endtask

  // Error reporting: AXI SLVERR/DECERR on R and B, then each internal error
  // source forced in turn to check the error_status bit map.
  task automatic test_error_reporting;
    bit e;
    logic [1:0] codes [0:1] = '{2'b10, 2'b11};
    for (int k = 0; k < 2; k++) begin
      reset_ip();
      inj_rresp = codes[k];
      cpu_try(0, 32'h9000_0000 + k * 32'h40, 1'b0, e);
      if (!e || !error_status[6])
        $fatal(1, "rresp=%b not reported: status=%02h", codes[k], error_status);
    end
    for (int k = 0; k < 2; k++) begin
      logic [63:0] rd;
      reset_ip();
      // Dirty lines in one L1/L2 set, then conflicting misses force writebacks.
      for (int i = 0; i < 4; i++)
        cpu_op(0, 32'hA000_0000 + i * 32'h0000_8000, 1'b1, 8'hFF, {rnd(), rnd()}, rd);
      inj_bresp = codes[k];
      e = 0;
      for (int i = 4; i < 12 && !e; i++)
        cpu_try(0, 32'hA000_0000 + i * 32'h0000_8000, 1'b1, e);
      if (!e || !error_status[6])
        $fatal(1, "bresp=%b not reported: status=%02h", codes[k], error_status);
    end
    reset_ip();
    begin
      logic [7:0] exp;
      for (int k = 0; k < 9; k++) begin
        case (k)
          0: begin force dut.l1_ctrl_err = 2'b01;   exp = 8'b0000_0010; end
          1: begin force dut.l1_ctrl_err = 2'b10;   exp = 8'b0000_0100; end
          2: begin force dut.l1_arr_err = 2'b01;    exp = 8'b0000_1000; end
          3: begin force dut.l1_arr_err = 2'b10;    exp = 8'b0000_1000; end
          4: begin force dut.dir_err = 1'b1;        exp = 8'b0001_0000; end
          5: begin force dut.l2_err = 1'b1;         exp = 8'b0010_0000; end
          6: begin force dut.mem_proto_err = 1'b1;  exp = 8'b0100_0000; end
          7: begin force dut.mem_err = 1'b1;        exp = 8'b0100_0000; end
          default: begin force dut.mmio_err = 1'b1; exp = 8'b1000_0000; end
        endcase
        #1;
        if (error_status !== exp || protocol_error !== (k != 7))
          $fatal(1, "error map case %0d: status=%02h exp=%02h proto=%0b",
                 k, error_status, exp, protocol_error);
        release dut.l1_ctrl_err; release dut.l1_arr_err; release dut.dir_err;
        release dut.l2_err; release dut.mem_proto_err; release dut.mem_err;
        release dut.mmio_err;
        #1;
      end
      force dut.axi_err = 1'b1; #1;
      if (error_status !== 8'b0100_0000 || !protocol_error)
        $fatal(1, "axi_err map: status=%02h", error_status);
      release dut.axi_err; #1;
    end
    reset_ip();
    $display("PASS: IP top error reporting (AXI R/B SLVERR+DECERR, status bit map)");
  endtask

  initial begin
    logic [63:0] rd;
    logic [31:0] apb_d;
    logic apb_err;

    cpu0_req_valid = 0; cpu0_req_addr = 0; cpu0_req_write = 0;
    cpu0_req_wmask = 0; cpu0_req_wdata = 0; cpu0_resp_ready = 1;
    cpu1_req_valid = 0; cpu1_req_addr = 0; cpu1_req_write = 0;
    cpu1_req_wmask = 0; cpu1_req_wdata = 0; cpu1_resp_ready = 1;
    s_apb_psel = 0; s_apb_penable = 0; s_apb_pwrite = 0;
    s_apb_paddr = 0; s_apb_pwdata = 0;

    rst_n = 1'b0;
    repeat (5) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;

    // 1. Cold read Core 0 -> E, Core 1 read -> S, Core 0 write -> Upgrade M
    cpu_op(0, 32'h8000_0000, 1'b0, 8'h00, 64'h0, rd);
    if (rd !== init_word(32'h8000_0000)) $fatal(1, "cold read mismatch: %016h", rd);
    cpu_op(1, 32'h8000_0000, 1'b0, 8'h00, 64'h0, rd);
    if (rd !== init_word(32'h8000_0000)) $fatal(1, "shared read mismatch: %016h", rd);
    cpu_op(0, 32'h8000_0000, 1'b1, 8'hFF, 64'h1234_5678_9ABC_DEF0, rd);
    cpu_op(1, 32'h8000_0000, 1'b0, 8'h00, 64'h0, rd);
    if (rd !== 64'h1234_5678_9ABC_DEF0) $fatal(1, "coherence snoop data mismatch: %016h", rd);

    // 2. Concurrent dual-core misses + L1/L2 conflict evictions & dirty writeback
    for (int i = 0; i < 10; i++) begin
      logic [31:0] a0, a1;
      a0 = 32'h8000_0000 + i * 32'h0000_8000;
      a1 = 32'h8000_0040 + i * 32'h0000_8000;
      fork
        cpu_op(0, a0, 1'b1, 8'hFF, 64'hC000_0000_0000_0000 + i, rd);
        cpu_op(1, a1, 1'b1, 8'hFF, 64'hC100_0000_0000_0000 + i, rd);
      join
    end
    cpu_op(1, 32'h8000_0000, 1'b0, 8'h00, 64'h0, rd);
    if (rd !== 64'hC000_0000_0000_0000) $fatal(1, "writeback refill mismatch: %016h", rd);

    // 3. MMIO bypass read & write
    cpu_op(0, 32'h4000_1008, 1'b1, 8'h0F, 64'hDEAD_BEEF_1122_3344, rd);
    cpu_op(1, 32'h4000_2010, 1'b0, 8'h00, 64'h0, rd);
    if (rd !== mmio_word(32'h4000_2010)) $fatal(1, "MMIO read mismatch: %016h", rd);

    // 4. APB3 CSR checks: reads succeed, write & unmapped return PSLVERR
    apb_txn(1'b0, 32'h00, 32'h0, apb_d, apb_err);
    if (apb_err) $fatal(1, "APB read 0x00 failed");
    apb_txn(1'b0, 32'h04, 32'h0, apb_d, apb_err);
    if (apb_err || apb_d == 0) $fatal(1, "APB miss count invalid: %0d", apb_d);
    apb_txn(1'b0, 32'h08, 32'h0, apb_d, apb_err);
    if (apb_err || apb_d == 0) $fatal(1, "APB snoop count invalid: %0d", apb_d);
    apb_txn(1'b0, 32'h0c, 32'h0, apb_d, apb_err);
    if (apb_err || apb_d == 0) $fatal(1, "APB dirty writeback count invalid: %0d", apb_d);
    apb_txn(1'b0, 32'h10, 32'h0, apb_d, apb_err);
    if (apb_err || apb_d != 0) $fatal(1, "APB error status nonzero: %08h", apb_d);
    apb_txn(1'b1, 32'h00, 32'h1234, apb_d, apb_err);
    if (!apb_err) $fatal(1, "APB write did not assert PSLVERR");
    apb_txn(1'b0, 32'hFC, 32'h0, apb_d, apb_err);
    if (!apb_err) $fatal(1, "APB unmapped read did not assert PSLVERR");

    if (fatal_error || protocol_error || error_status !== 8'h00)
      $fatal(1, "IP error flags set: fatal=%0b proto=%0b status=%02h",
             fatal_error, protocol_error, error_status);

    test_random_traffic();
    test_error_reporting();

    $display("PASS NutShellCacheIpTop_tb");
    $finish;
  end
endmodule
