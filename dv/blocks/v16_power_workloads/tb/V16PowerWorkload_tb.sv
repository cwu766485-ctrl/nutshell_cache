`timescale 1ns/1ps

module V16PowerWorkload_tb;
  localparam int TXN_ID_WIDTH = 4;

  // 250 MHz (4.00 ns) clock matching PrimeTime 5-corner signoff frequency
  logic clk = 1'b0;
  logic rst_n = 1'b0;
  always #2.0 clk = ~clk;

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

  // -------------------------------------------------------------------------
  // AXI4 64-bit 4-slot backing memory + telemetry counters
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

  rd_slot_t                rd_q [0:3];
  logic                    aw_pending_q;
  logic [TXN_ID_WIDTH-1:0] aw_id_q;
  logic [31:0]             aw_addr_q;
  logic [2:0]              w_beat_q;
  logic                    b_valid_q;
  logic [TXN_ID_WIDTH-1:0] b_id_q;
  int                      axi_cyc_q;
  int                      axi_ar_cnt, axi_aw_cnt;
  bit                      window_active;

  always_ff @(posedge clk) begin
    if (!rst_n) begin
      for (int i = 0; i < 4; i++) rd_q[i] <= '0;
      aw_pending_q  <= 1'b0;
      aw_id_q       <= '0;
      aw_addr_q     <= '0;
      w_beat_q      <= '0;
      b_valid_q     <= 1'b0;
      b_id_q        <= '0;
      axi_cyc_q     <= 0;
      axi_ar_cnt    <= 0;
      axi_aw_cnt    <= 0;
    end else begin
      axi_cyc_q <= axi_cyc_q + 1;

      if (fatal_error || protocol_error) begin
        $fatal(1, "DUT error asserted: fatal=%0b proto=%0b status=%02h",
               fatal_error, protocol_error, error_status);
      end

      if (m_axi_arvalid && m_axi_arready) begin
        bit placed;
        placed = 1'b0;
        if (window_active) axi_ar_cnt <= axi_ar_cnt + 1;
        for (int i = 0; i < 4; i++) begin
          if (!rd_q[i].valid && !placed) begin
            rd_q[i].valid <= 1'b1;
            rd_q[i].id    <= m_axi_arid;
            rd_q[i].addr  <= {m_axi_araddr[31:6], 6'b0};
            rd_q[i].beat  <= 3'd0;
            rd_q[i].delay <= 4'd2;
            placed = 1'b1;
          end
        end
        if (!placed) $fatal(1, "AXI AR overflow");
      end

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

      if (m_axi_awvalid && m_axi_awready) begin
        if (window_active) axi_aw_cnt <= axi_aw_cnt + 1;
        aw_pending_q <= 1'b1;
        aw_id_q      <= m_axi_awid;
        aw_addr_q    <= {m_axi_awaddr[31:6], 6'b0};
        w_beat_q     <= 3'd0;
      end
      if (m_axi_wvalid && m_axi_wready) begin
        logic [31:3] wkey;
        wkey = {aw_addr_q[31:6], w_beat_q};
        axi_mem[wkey] = m_axi_wdata;
        if (m_axi_wlast) begin
          aw_pending_q <= 1'b0;
          b_valid_q    <= 1'b1;
          b_id_q       <= aw_id_q;
        end else begin
          w_beat_q <= w_beat_q + 3'd1;
        end
      end
      if (m_axi_bvalid && m_axi_bready) b_valid_q <= 1'b0;
    end
  end

  always_comb begin
    m_axi_arready = rst_n;
    m_axi_awready = rst_n && !aw_pending_q && !b_valid_q;
    m_axi_wready  = rst_n && aw_pending_q;
    m_axi_bvalid  = b_valid_q;
    m_axi_bid     = b_id_q;
    m_axi_bresp   = 2'b00;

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
        break;
      end
    end
  end

  // Simple MMIO responder
  logic        mmio_pend_q;
  logic [31:0] mmio_addr_q;
  logic        mmio_wr_q;
  always_ff @(posedge clk) begin
    if (!rst_n) begin
      mmio_pend_q <= 1'b0;
      mmio_addr_q <= '0;
      mmio_wr_q   <= 1'b0;
    end else begin
      if (mmio_req_valid && mmio_req_ready) begin
        mmio_pend_q <= 1'b1;
        mmio_addr_q <= mmio_req_addr;
        mmio_wr_q   <= mmio_req_write;
      end else if (mmio_resp_valid && mmio_resp_ready) begin
        mmio_pend_q <= 1'b0;
      end
    end
  end
  assign mmio_req_ready  = rst_n && !mmio_pend_q;
  assign mmio_resp_valid = rst_n && mmio_pend_q;
  assign mmio_resp_rdata = mmio_wr_q ? 64'b0 : {32'hABBA_0000, mmio_addr_q};

  // -------------------------------------------------------------------------
  // CPU & APB3 Driver Tasks
  task automatic cpu_op(
    input  int          core,
    input  logic [31:0] addr,
    input  logic        wr,
    input  logic [7:0]  wmask,
    input  logic [63:0] wdata,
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
        if ((core == 0 && cpu0_resp_valid) || (core == 1 && cpu1_resp_valid)) begin
          rdata = (core == 0) ? cpu0_resp_rdata : cpu1_resp_rdata;
          resp_seen = 1'b1;
        end
        #0.2;
        timeout++;
        if (timeout > 1000) $fatal(1, "CPU req ready timeout core=%0d addr=%08h", core, addr);
      end while (!(core == 0 ? cpu0_req_ready : cpu1_req_ready));

      @(negedge clk);
      if (core == 0) cpu0_req_valid = 1'b0;
      else           cpu1_req_valid = 1'b0;

      timeout = 0;
      while (!resp_seen) begin
        @(posedge clk);
        if ((core == 0 && cpu0_resp_valid) || (core == 1 && cpu1_resp_valid)) begin
          rdata = (core == 0) ? cpu0_resp_rdata : cpu1_resp_rdata;
          resp_seen = 1'b1;
        end else begin
          #0.2;
          timeout++;
          if (timeout > 2000) $fatal(1, "CPU resp valid timeout core=%0d addr=%08h", core, addr);
        end
      end
    end
  endtask

  task automatic apb_read(input logic [31:0] paddr, output logic [31:0] prdata);
    begin
      @(negedge clk);
      s_apb_psel = 1'b1; s_apb_penable = 1'b0;
      s_apb_pwrite = 1'b0; s_apb_paddr = paddr; s_apb_pwdata = 32'h0;
      @(posedge clk);
      @(negedge clk);
      s_apb_penable = 1'b1;
      #0.2;
      if (!s_apb_pready || s_apb_pslverr) $fatal(1, "APB read failed addr=%08h", paddr);
      prdata = s_apb_prdata;
      @(posedge clk);
      @(negedge clk);
      s_apb_psel = 1'b0; s_apb_penable = 1'b0;
    end
  endtask

  task automatic read_csrs(
    output logic [31:0] hits,
    output logic [31:0] misses,
    output logic [31:0] snoops,
    output logic [31:0] dirty_wb,
    output logic [31:0] cyc_cnt,
    output logic [31:0] comp_cnt
  );
    begin
      apb_read(32'h00, hits);
      apb_read(32'h04, misses);
      apb_read(32'h08, snoops);
      apb_read(32'h0c, dirty_wb);
      apb_read(32'h14, cyc_cnt);
      apb_read(32'h18, comp_cnt);
    end
  endtask

  // Deterministic 32-bit LFSR
  function automatic logic [31:0] lfsr_next(input logic [31:0] s);
    lfsr_next = {s[30:0], s[31] ^ s[21] ^ s[1] ^ s[0]};
  endfunction

  // -------------------------------------------------------------------------
  string workload_name = "idle";
  string saif_path     = "";
  string vcd_path      = "";

  initial begin
    logic [63:0] rd;
    logic [31:0] h0, m0, s0, d0, c0, x0;
    logic [31:0] h1, m1, s1, d1, c1, x1;
    int dh, dm, ds, dd, dc, dx, dar, daw;
    int ar0, aw0;
    longint unsigned t_start, t_end;
    int cyc_window;

    void'($value$plusargs("workload=%s", workload_name));
    void'($value$plusargs("saif=%s", saif_path));
    void'($value$plusargs("vcd=%s", vcd_path));

    window_active   = 1'b0;
    cpu0_req_valid  = 0; cpu0_req_addr  = 0; cpu0_req_write = 0;
    cpu0_req_wmask  = 0; cpu0_req_wdata = 0; cpu0_resp_ready = 1;
    cpu1_req_valid  = 0; cpu1_req_addr  = 0; cpu1_req_write = 0;
    cpu1_req_wmask  = 0; cpu1_req_wdata = 0; cpu1_resp_ready = 1;
    s_apb_psel      = 0; s_apb_penable  = 0; s_apb_pwrite = 0;
    s_apb_paddr     = 0; s_apb_pwdata   = 0;

    rst_n = 1'b0;
    repeat (10) @(posedge clk);
    @(negedge clk);
    rst_n = 1'b1;
    repeat (5) @(posedge clk);

    // -----------------------------------------------------------------------
    // Warmup phase (NOT profiled in SAIF)
    if (workload_name == "idle") begin
      repeat (20) @(posedge clk);
    end else if (workload_name == "l1_read_hit") begin
      for (int i = 0; i < 16; i++) begin
        fork
          cpu_op(0, 32'h8000_0000 + i * 64, 1'b0, 8'h00, 64'h0, rd);
          cpu_op(1, 32'h8000_1000 + i * 64, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else if (workload_name == "l1_write_hit") begin
      for (int i = 0; i < 16; i++) begin
        fork
          cpu_op(0, 32'h8000_2000 + i * 64, 1'b1, 8'hFF, 64'hA000_0000_0000_0000 + i, rd);
          cpu_op(1, 32'h8000_3000 + i * 64, 1'b1, 8'hFF, 64'hB000_0000_0000_0000 + i, rd);
        join
      end
    end else if (workload_name == "l1_miss_l2_hit") begin
      // 8 lines in L1 set 0 (Core 0) & L1 set 1 (Core 1), 2 ways per L2 set
      for (int k = 0; k < 8; k++) begin
        fork
          cpu_op(0, 32'h8000_0000 + k * 32'h2000, 1'b0, 8'h00, 64'h0, rd);
          cpu_op(1, 32'h8000_0040 + k * 32'h2000, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else if (workload_name == "dram_refill") begin
      repeat (5) @(posedge clk);
    end else if (workload_name == "dirty_writeback") begin
      // Fill all 8 ways of L2 set 0 with dirty lines
      for (int k = 0; k < 8; k++) begin
        cpu_op(0, 32'h8300_0000 + k * 32'h8000, 1'b1, 8'hFF, 64'hD000_0000_0000_0000 + k, rd);
      end
    end else if (workload_name == "mesi_ping_pong") begin
      for (int i = 0; i < 4; i++) begin
        cpu_op(0, 32'h8400_0000 + i * 64, 1'b1, 8'hFF, 64'hE000_0000 + i, rd);
      end
    end else if (workload_name == "mixed_random") begin
      for (int i = 0; i < 8; i++) begin
        fork
          cpu_op(0, 32'h8500_0000 + i * 64, 1'b1, 8'hFF, 64'h5500_0000 + i, rd);
          cpu_op(1, 32'h8500_1000 + i * 64, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else begin
      $fatal(1, "Unknown +workload=%s", workload_name);
    end

    repeat (10) @(posedge clk);
    read_csrs(h0, m0, s0, d0, c0, x0);
    ar0 = axi_ar_cnt;
    aw0 = axi_aw_cnt;

    // -----------------------------------------------------------------------
    // Start steady-state SAIF/VCD profiling window
    if (vcd_path != "") begin
      $dumpfile(vcd_path);
      $dumpvars(0, dut);
    end
    if (saif_path != "") begin
      $set_toggle_region(dut);
      $toggle_start();
    end

    window_active = 1'b1;
    t_start = $time;

    if (workload_name == "idle") begin
      repeat (500) @(posedge clk);
    end else if (workload_name == "l1_read_hit") begin
      for (int it = 0; it < 128; it++) begin
        logic [2:0] w;
        int idx;
        idx = it % 16;
        w   = it[2:0];
        fork
          cpu_op(0, 32'h8000_0000 + idx * 64 + {w, 3'b0}, 1'b0, 8'h00, 64'h0, rd);
          cpu_op(1, 32'h8000_1000 + idx * 64 + {w, 3'b0}, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else if (workload_name == "l1_write_hit") begin
      for (int it = 0; it < 128; it++) begin
        logic [2:0] w;
        int idx;
        idx = it % 16;
        w   = it[2:0];
        fork
          cpu_op(0, 32'h8000_2000 + idx * 64 + {w, 3'b0}, 1'b1, (it[0] ? 8'hFF : 8'h0F),
                 {32'hA5A5_0000 ^ it, 32'h5A5A_0000 + idx}, rd);
          cpu_op(1, 32'h8000_3000 + idx * 64 + {w, 3'b0}, 1'b1, (it[0] ? 8'hF0 : 8'hFF),
                 {32'h5A5A_0000 ^ it, 32'hA5A5_0000 + idx}, rd);
        join
      end
    end else if (workload_name == "l1_miss_l2_hit") begin
      for (int it = 0; it < 64; it++) begin
        int k;
        k = it % 8;
        fork
          cpu_op(0, 32'h8000_0000 + k * 32'h2000 + {it[2:0], 3'b0}, 1'b0, 8'h00, 64'h0, rd);
          cpu_op(1, 32'h8000_0040 + k * 32'h2000 + {it[2:0], 3'b0}, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else if (workload_name == "dram_refill") begin
      for (int it = 0; it < 32; it++) begin
        fork
          cpu_op(0, 32'h8100_0000 + it * 64, 1'b0, 8'h00, 64'h0, rd);
          cpu_op(1, 32'h8200_0000 + it * 64, 1'b0, 8'h00, 64'h0, rd);
        join
      end
    end else if (workload_name == "dirty_writeback") begin
      for (int it = 0; it < 24; it++) begin
        int k;
        k = (8 + it) % 12;
        cpu_op(0, 32'h8300_0000 + k * 32'h8000, 1'b1, 8'hFF, 64'hDEAD_BEEF_0000_0000 + it, rd);
      end
    end else if (workload_name == "mesi_ping_pong") begin
      for (int it = 0; it < 64; it++) begin
        int idx;
        idx = it % 4;
        cpu_op(0, 32'h8400_0000 + idx * 64, 1'b1, 8'hFF, 64'h1111_0000_0000_0000 + it, rd);
        cpu_op(1, 32'h8400_0000 + idx * 64, 1'b1, 8'hFF, 64'h2222_0000_0000_0000 + it, rd);
      end
    end else if (workload_name == "mixed_random") begin
      logic [31:0] rng;
      rng = 32'hCAFE_BABE;
      for (int it = 0; it < 96; it++) begin
        logic [31:0] a0, a1;
        logic w0, w1;
        int sel;
        rng = lfsr_next(rng);
        sel = rng[3:0];
        if (sel < 6) begin
          // L1 hot hits
          a0 = 32'h8500_0000 + (rng[6:4] * 64);
          a1 = 32'h8500_1000 + (rng[9:7] * 64);
          w0 = rng[10]; w1 = rng[11];
        end else if (sel < 9) begin
          // Shared MESI ping-pong
          a0 = 32'h8500_2000 + (rng[5:4] * 64);
          a1 = 32'h8500_2000 + (rng[7:6] * 64);
          w0 = 1'b1; w1 = 1'b1;
        end else if (sel < 12) begin
          // L1 miss / L2 hit (set 0/1 stride 0x2000)
          a0 = 32'h8500_0000 + (rng[6:4] * 32'h2000);
          a1 = 32'h8500_0040 + (rng[9:7] * 32'h2000);
          w0 = 1'b0; w1 = 1'b0;
        end else begin
          // Cold refill & dirty L2-set-2 writeback
          a0 = 32'h8600_0080 + ((it % 12) * 32'h8000);
          a1 = 32'h8700_0000 + (it * 64);
          w0 = 1'b1; w1 = 1'b0;
        end
        fork
          cpu_op(0, a0, w0, 8'hFF, {rng, 32'h1234_5678 ^ it}, rd);
          cpu_op(1, a1, w1, 8'hFF, {32'h8765_4321 ^ it, rng}, rd);
        join
      end
    end

    t_end = $time;
    window_active = 1'b0;

    if (saif_path != "") begin
      $toggle_stop();
      $toggle_report(saif_path, 1.0e-9, "V16PowerWorkload_tb.dut");
    end
    if (vcd_path != "") begin
      $dumpoff;
    end

    read_csrs(h1, m1, s1, d1, c1, x1);
    dh  = int'(h1 - h0);
    dm  = int'(m1 - m0);
    ds  = int'(s1 - s0);
    dd  = int'(d1 - d0);
    dc  = int'(c1 - c0);
    dx  = int'(x1 - x0);
    dar = axi_ar_cnt - ar0;
    daw = axi_aw_cnt - aw0;
    cyc_window = int'((t_end - t_start) / 4);

    // Self-check workload signature
    if (workload_name == "idle") begin
      if (dh != 0 || dm != 0 || ds != 0 || dar != 0 || daw != 0)
        $fatal(1, "idle had unexpected activity");
    end else if (workload_name == "l1_read_hit" || workload_name == "l1_write_hit") begin
      if (dm != 0 || dar != 0 || dh < 200)
        $fatal(1, "%s signature mismatch: dh=%0d dm=%0d dar=%0d", workload_name, dh, dm, dar);
    end else if (workload_name == "l1_miss_l2_hit") begin
      if (dm < 64 || dar != 0 || daw != 0)
        $fatal(1, "l1_miss_l2_hit signature mismatch: dm=%0d dar=%0d daw=%0d", dm, dar, daw);
    end else if (workload_name == "dram_refill") begin
      if (dar < 64 || daw != 0)
        $fatal(1, "dram_refill signature mismatch: dar=%0d daw=%0d", dar, daw);
    end else if (workload_name == "dirty_writeback") begin
      if (dd < 16 || daw < 16)
        $fatal(1, "dirty_writeback signature mismatch: dd=%0d daw=%0d", dd, daw);
    end else if (workload_name == "mesi_ping_pong") begin
      if (ds < 64)
        $fatal(1, "mesi_ping_pong signature mismatch: ds=%0d", ds);
    end else if (workload_name == "mixed_random") begin
      if (dh == 0 || dm == 0 || ds == 0 || dar == 0 || daw == 0)
        $fatal(1, "mixed_random signature mismatch: dh=%0d dm=%0d ds=%0d dar=%0d daw=%0d",
               dh, dm, ds, dar, daw);
    end

    $display("WORKLOAD_STAT,%s,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d,%0d",
             workload_name, cyc_window, dh, dm, ds, dd, dc, dx, dar, daw);
    $display("PASS workload=%s", workload_name);
    $finish;
  end
endmodule
