// TSMC 28nm HPC+ single-port SRAM technology adaptation wrapper.
// Maps standard 2048/4096 x 32/64 configurations onto TS1N28HPCPL2SVTB macros
// with active-low CEB/WEB/BWEB translation and BIST/power-pin tie-offs.
// Reduced geometries (used in formal harnesses) fall back to SramSpBehavioral
// unless SRAM_TECH_TSMC28_STRICT is defined.
module SramSpTsmc28 #(
  parameter int DEPTH      = 4096,
  parameter int DATA_WIDTH = 64,
  parameter int BYTE_WRITE = 1,
  parameter int ADDR_WIDTH = (DEPTH < 2) ? 1 : $clog2(DEPTH),
  parameter int MASK_WIDTH = (DATA_WIDTH / 8)
) (
  input  logic                  clk,
  input  logic                  en,
  input  logic                  we,
  input  logic [ADDR_WIDTH-1:0] addr,
  input  logic [MASK_WIDTH-1:0] wmask,
  input  logic [DATA_WIDTH-1:0] wdata,
  output logic [DATA_WIDTH-1:0] rdata
);
  logic ceb_n;
  logic web_n;
  logic [DATA_WIDTH-1:0] bweb_n;

  assign ceb_n = ~en;
  assign web_n = ~we;

  always_comb begin
    if (BYTE_WRITE != 0) begin
      for (int b = 0; b < MASK_WIDTH; b++) begin
        bweb_n[b*8 +: 8] = {8{~wmask[b]}};
      end
    end else begin
      bweb_n = {DATA_WIDTH{1'b0}};
    end
  end

  generate
    if (DEPTH == 4096 && DATA_WIDTH == 64) begin : g_4096x64
      TS1N28HPCPL2SVTB4096X64M4MWBASO u_macro (
        .SLP   (1'b0),
        .SD    (1'b0),
        .CLK   (clk),
        .CEB   (ceb_n),
        .WEB   (web_n),
        .CEBM  (1'b1),
        .WEBM  (1'b1),
        .AWT   (1'b0),
        .A     (addr),
        .D     (wdata),
        .BWEB  (bweb_n),
        .AM    (12'b0),
        .DM    (64'b0),
        .BWEBM ({64{1'b1}}),
        .BIST  (1'b0),
        .Q     (rdata)
      );
    end else if (DEPTH == 2048 && DATA_WIDTH == 64) begin : g_2048x64
      TS1N28HPCPL2SVTB2048X64M4MWBASO u_macro (
        .SLP   (1'b0),
        .SD    (1'b0),
        .CLK   (clk),
        .CEB   (ceb_n),
        .WEB   (web_n),
        .CEBM  (1'b1),
        .WEBM  (1'b1),
        .AWT   (1'b0),
        .A     (addr),
        .D     (wdata),
        .BWEB  (bweb_n),
        .AM    (11'b0),
        .DM    (64'b0),
        .BWEBM ({64{1'b1}}),
        .BIST  (1'b0),
        .Q     (rdata)
      );
    end else if (DEPTH == 4096 && DATA_WIDTH == 32) begin : g_4096x32
      TS1N28HPCPL2SVTB4096X32M4MWBASO u_macro (
        .SLP   (1'b0),
        .SD    (1'b0),
        .CLK   (clk),
        .CEB   (ceb_n),
        .WEB   (web_n),
        .CEBM  (1'b1),
        .WEBM  (1'b1),
        .AWT   (1'b0),
        .A     (addr),
        .D     (wdata),
        .BWEB  (bweb_n),
        .AM    (12'b0),
        .DM    (32'b0),
        .BWEBM ({32{1'b1}}),
        .BIST  (1'b0),
        .Q     (rdata)
      );
    end else if (DEPTH == 2048 && DATA_WIDTH == 32) begin : g_2048x32
      TS1N28HPCPL2SVTB2048X32M4MWBASO u_macro (
        .SLP   (1'b0),
        .SD    (1'b0),
        .CLK   (clk),
        .CEB   (ceb_n),
        .WEB   (web_n),
        .CEBM  (1'b1),
        .WEBM  (1'b1),
        .AWT   (1'b0),
        .A     (addr),
        .D     (wdata),
        .BWEB  (bweb_n),
        .AM    (11'b0),
        .DM    (32'b0),
        .BWEBM ({32{1'b1}}),
        .BIST  (1'b0),
        .Q     (rdata)
      );
    end else begin : g_fallback
`ifdef SRAM_TECH_TSMC28_STRICT
      $fatal(1, "SramSpTsmc28: unsupported geometry DEPTH=%0d DATA_WIDTH=%0d",
             DEPTH, DATA_WIDTH);
`else
      SramSpBehavioral #(
        .DEPTH      (DEPTH),
        .DATA_WIDTH (DATA_WIDTH),
        .BYTE_WRITE (BYTE_WRITE),
        .ADDR_WIDTH (ADDR_WIDTH),
        .MASK_WIDTH (MASK_WIDTH)
      ) u_sram (
        .clk   (clk),
        .en    (en),
        .we    (we),
        .addr  (addr),
        .wmask (wmask),
        .wdata (wdata),
        .rdata (rdata)
      );
`endif
    end
  endgenerate
endmodule
