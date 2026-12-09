`timescale 1ns/1ps

module SramSpWrapper_tb;
  localparam int DEPTH = 4096;
  localparam int DATA_WIDTH = 64;
  localparam int ADDR_WIDTH = 12;
  localparam int MASK_WIDTH = 8;

  logic clk = 1'b0;
  always #5 clk = ~clk;

  logic                  en;
  logic                  we;
  logic [ADDR_WIDTH-1:0] addr;
  logic [MASK_WIDTH-1:0] wmask;
  logic [DATA_WIDTH-1:0] wdata;

  logic [DATA_WIDTH-1:0] rdata_beh;
  logic [DATA_WIDTH-1:0] rdata_fpga;
  // BYTE_WRITE=0 instances: every write updates the full word, wmask ignored.
  logic [DATA_WIDTH-1:0] rdata_beh_nbw;
  logic [DATA_WIDTH-1:0] rdata_fpga_nbw;
`ifdef TEST_TSMC28
  logic [DATA_WIDTH-1:0] rdata_tsmc28;
`endif

  SramSpBehavioral #(
    .DEPTH      (DEPTH),
    .DATA_WIDTH (DATA_WIDTH),
    .BYTE_WRITE (1)
  ) u_beh (
    .clk   (clk),
    .en    (en),
    .we    (we),
    .addr  (addr),
    .wmask (wmask),
    .wdata (wdata),
    .rdata (rdata_beh)
  );

  SramSpFpgaBram #(
    .DEPTH      (DEPTH),
    .DATA_WIDTH (DATA_WIDTH),
    .BYTE_WRITE (1)
  ) u_fpga (
    .clk   (clk),
    .en    (en),
    .we    (we),
    .addr  (addr),
    .wmask (wmask),
    .wdata (wdata),
    .rdata (rdata_fpga)
  );

  SramSpBehavioral #(
    .DEPTH      (DEPTH),
    .DATA_WIDTH (DATA_WIDTH),
    .BYTE_WRITE (0)
  ) u_beh_nbw (
    .clk   (clk),
    .en    (en),
    .we    (we),
    .addr  (addr),
    .wmask (wmask),
    .wdata (wdata),
    .rdata (rdata_beh_nbw)
  );

  SramSpFpgaBram #(
    .DEPTH      (DEPTH),
    .DATA_WIDTH (DATA_WIDTH),
    .BYTE_WRITE (0)
  ) u_fpga_nbw (
    .clk   (clk),
    .en    (en),
    .we    (we),
    .addr  (addr),
    .wmask (wmask),
    .wdata (wdata),
    .rdata (rdata_fpga_nbw)
  );

`ifdef TEST_TSMC28
  SramSpTsmc28 #(
    .DEPTH      (DEPTH),
    .DATA_WIDTH (DATA_WIDTH),
    .BYTE_WRITE (1)
  ) u_tsmc28 (
    .clk   (clk),
    .en    (en),
    .we    (we),
    .addr  (addr),
    .wmask (wmask),
    .wdata (wdata),
    .rdata (rdata_tsmc28)
  );
`endif

  logic [DATA_WIDTH-1:0] ref_mem [0:DEPTH-1];
  bit                    ref_written [0:DEPTH-1];
  logic [DATA_WIDTH-1:0] ref_nbw [0:DEPTH-1];
  logic [DATA_WIDTH-1:0] expected_nbw_q;
  logic [DATA_WIDTH-1:0] expected_q;
  bit                    check_read_q;
  bit                    was_idle_q;

  // xorshift32: $urandom(seed) re-seeds on every call and returns a constant.
  function automatic int unsigned rnd(ref int unsigned s);
    s ^= s << 13; s ^= s >> 17; s ^= s << 5;
    return s;
  endfunction

  task automatic step_cycle(
    input logic                  i_en,
    input logic                  i_we,
    input logic [ADDR_WIDTH-1:0] i_addr,
    input logic [MASK_WIDTH-1:0] i_wmask,
    input logic [DATA_WIDTH-1:0] i_wdata
  );
    logic [DATA_WIDTH-1:0] next_exp;
    logic [DATA_WIDTH-1:0] next_exp_nbw;
    bit                    next_check;
    bit                    next_idle;
    begin
      @(negedge clk);
      en    = i_en;
      we    = i_we;
      addr  = i_addr;
      wmask = i_wmask;
      wdata = i_wdata;

      next_exp   = expected_q;
      next_exp_nbw = expected_nbw_q;
      next_check = 1'b0;
      next_idle  = 1'b0;
      if (i_en) begin
        if (i_we) begin
          for (int b = 0; b < MASK_WIDTH; b++) begin
            if (i_wmask[b]) begin
              ref_mem[i_addr][b*8 +: 8] = i_wdata[b*8 +: 8];
            end
          end
          ref_written[i_addr] = 1'b1;
          ref_nbw[i_addr] = i_wdata;
        end else begin
          if (ref_written[i_addr]) begin
            next_exp   = ref_mem[i_addr];
            next_exp_nbw = ref_nbw[i_addr];
            next_check = 1'b1;
          end
        end
      end else if (check_read_q) begin
        next_check = 1'b1;
        next_idle  = 1'b1;
      end

      @(posedge clk);
      #1;
      expected_q   = next_exp;
      expected_nbw_q = next_exp_nbw;
      check_read_q = next_check;
      was_idle_q   = next_idle;

      if (check_read_q) begin
        if (rdata_beh !== expected_q) begin
          $fatal(1, "Behavioral mismatch: got=%016h exp=%016h (idle=%0b)",
                 rdata_beh, expected_q, was_idle_q);
        end
        if (rdata_fpga !== expected_q) begin
          $fatal(1, "FPGA BRAM mismatch: got=%016h exp=%016h (idle=%0b)",
                 rdata_fpga, expected_q, was_idle_q);
        end
        if (rdata_beh_nbw !== expected_nbw_q) begin
          $fatal(1, "Behavioral BYTE_WRITE=0 mismatch: got=%016h exp=%016h",
                 rdata_beh_nbw, expected_nbw_q);
        end
        if (rdata_fpga_nbw !== expected_nbw_q) begin
          $fatal(1, "FPGA BRAM BYTE_WRITE=0 mismatch: got=%016h exp=%016h",
                 rdata_fpga_nbw, expected_nbw_q);
        end
`ifdef TEST_TSMC28
        if (rdata_tsmc28 !== expected_q) begin
          $fatal(1, "TSMC28 mismatch: got=%016h exp=%016h (idle=%0b)",
                 rdata_tsmc28, expected_q, was_idle_q);
        end
`endif
      end
    end
  endtask

  initial begin
    int unsigned seed = 32'h2026_1206;
    int idx;
    logic [ADDR_WIDTH-1:0] a;
    logic [MASK_WIDTH-1:0] m;
    logic [DATA_WIDTH-1:0] d;

    en = 1'b0;
    we = 1'b0;
    addr = '0;
    wmask = '0;
    wdata = '0;
    expected_q = '0;
    expected_nbw_q = '0;
    check_read_q = 1'b0;
    was_idle_q = 1'b0;

    for (idx = 0; idx < DEPTH; idx++) begin
      ref_mem[idx] = '0;
      ref_written[idx] = 1'b0;
      ref_nbw[idx] = '0;
    end

    repeat (2) @(posedge clk);

    // 1. Full-word write and read-after-write
    step_cycle(1'b1, 1'b1, 12'h000, 8'hFF, 64'hDEAD_BEEF_CAFE_BABE);
    step_cycle(1'b1, 1'b0, 12'h000, 8'h00, 64'h0);
    // 2. Idle hold for 3 cycles
    step_cycle(1'b0, 1'b0, 12'h123, 8'h00, 64'h0);
    step_cycle(1'b0, 1'b0, 12'h456, 8'h00, 64'h0);
    step_cycle(1'b0, 1'b0, 12'h789, 8'h00, 64'h0);

    // 3. Partial byte-masked writes and back-to-back reads
    step_cycle(1'b1, 1'b1, 12'h000, 8'b0000_0101, 64'h1122_3344_5566_7788);
    step_cycle(1'b1, 1'b1, 12'hFFF, 8'hFF,        64'hA5A5_5A5A_0123_4567);
    step_cycle(1'b1, 1'b0, 12'h000, 8'h00,        64'h0);
    step_cycle(1'b1, 1'b0, 12'hFFF, 8'h00,        64'h0);
    step_cycle(1'b0, 1'b0, 12'h000, 8'h00,        64'h0);

    // 4. Initialize a pool of addresses, then 2000 randomized operations
    for (idx = 0; idx < 64; idx++) begin
      a = idx * 64 + (idx & 7);
      d = {rnd(seed), rnd(seed)};
      step_cycle(1'b1, 1'b1, a, 8'hFF, d);
    end

    for (idx = 0; idx < 4000; idx++) begin
      int op_pick;
      op_pick = rnd(seed) % 10;
      a = ((rnd(seed) % 64) * 64) + (rnd(seed) % 8);
      m = rnd(seed) & 8'hFF;
      d = {rnd(seed), rnd(seed)};
      if (op_pick < 2) begin
        step_cycle(1'b0, 1'b0, a, m, d);
      end else if (op_pick < 6) begin
        step_cycle(1'b1, 1'b1, a, m, d);
      end else begin
        step_cycle(1'b1, 1'b0, a, 8'h00, 64'h0);
      end
    end

    $display("PASS SramSpWrapper_tb (4000 random ops, BYTE_WRITE 0/1 + directed checks matched)");
    $finish;
  end
endmodule
