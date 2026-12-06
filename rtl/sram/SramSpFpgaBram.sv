// FPGA Block RAM single-port synchronous inference template.
// Obeys the exact same 1-cycle read, hold-on-!en, and byte-write contract
// as SramSpBehavioral and SramSpTsmc28.
module SramSpFpgaBram #(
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
  (* ram_style = "block" *)
  logic [DATA_WIDTH-1:0] mem [0:DEPTH-1];
  logic [DATA_WIDTH-1:0] rdata_q;

  assign rdata = rdata_q;

  always_ff @(posedge clk) begin
    if (en) begin
      if (we) begin
        if (BYTE_WRITE != 0) begin
          for (int b = 0; b < MASK_WIDTH; b++) begin
            if (wmask[b]) begin
              mem[addr][b*8 +: 8] <= wdata[b*8 +: 8];
            end
          end
        end else begin
          mem[addr] <= wdata;
        end
      end else begin
        rdata_q <= mem[addr];
      end
    end
  end
endmodule
