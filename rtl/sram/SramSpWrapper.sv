// Technology-independent single-port synchronous SRAM wrapper.
// Select backend at compile time:
//   +define+SRAM_TECH_TSMC28     -> TSMC 28nm HPC+ macro adapter (SramSpTsmc28)
//   +define+SRAM_TECH_FPGA_BRAM  -> FPGA Block RAM inference (SramSpFpgaBram)
//   default / SRAM_TECH_BEHAVIORAL -> Behavioral RTL (SramSpBehavioral)
module SramSpWrapper #(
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
`ifdef SRAM_TECH_TSMC28
  if (1) begin : g_tsmc28
    SramSpTsmc28 #(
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
  end
`elsif SRAM_TECH_FPGA_BRAM
  if (1) begin : g_fpga
    SramSpFpgaBram #(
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
  end
`else
  if (1) begin : g_beh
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
  end
`endif
endmodule
