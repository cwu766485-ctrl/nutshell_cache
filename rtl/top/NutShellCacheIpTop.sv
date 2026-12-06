// Canonical External Soft IP Integration Top for NutShell Cache IP (V1.4+).
// Exposes flat, synthesis- and IP-XACT-friendly ports:
//   - Single synchronous clock (clk) and active-low synchronous reset (rst_n)
//   - Dual-core CPU LSU request/response channels (cpu0_*, cpu1_*)
//   - Uncached MMIO bypass master port (mmio_*)
//   - AMBA AXI4 64-bit 8-beat INCR burst master port (m_axi_*)
//   - AMBA APB3 32-bit read-only performance/status CSR slave port (s_apb_*)
//   - Clean IP error/status outputs (fatal_error, protocol_error, error_status)
module NutShellCacheIpTop #(
  parameter int TXN_ID_WIDTH        = coherence_protocol_pkg::TXN_ID_WIDTH,
  parameter int AXI_MAX_OUTSTANDING = 4,
  parameter int NUM_MSHRS           = AXI_MAX_OUTSTANDING,
  parameter int L1_SETS             = 128,
  parameter int L2_SETS             = 512
) (
  input  logic                    clk,
  input  logic                    rst_n,

  // Core 0 LSU interface
  input  logic                    cpu0_req_valid,
  output logic                    cpu0_req_ready,
  input  logic [31:0]             cpu0_req_addr,
  input  logic                    cpu0_req_write,
  input  logic [7:0]              cpu0_req_wmask,
  input  logic [63:0]             cpu0_req_wdata,
  output logic                    cpu0_resp_valid,
  input  logic                    cpu0_resp_ready,
  output logic [31:0]             cpu0_resp_addr,
  output logic                    cpu0_resp_write,
  output logic [63:0]             cpu0_resp_rdata,
  output logic [TXN_ID_WIDTH-1:0] cpu0_resp_txn_id,

  // Core 1 LSU interface
  input  logic                    cpu1_req_valid,
  output logic                    cpu1_req_ready,
  input  logic [31:0]             cpu1_req_addr,
  input  logic                    cpu1_req_write,
  input  logic [7:0]              cpu1_req_wmask,
  input  logic [63:0]             cpu1_req_wdata,
  output logic                    cpu1_resp_valid,
  input  logic                    cpu1_resp_ready,
  output logic [31:0]             cpu1_resp_addr,
  output logic                    cpu1_resp_write,
  output logic [63:0]             cpu1_resp_rdata,
  output logic [TXN_ID_WIDTH-1:0] cpu1_resp_txn_id,

  // Non-cacheable MMIO bypass master interface
  output logic                    mmio_req_valid,
  input  logic                    mmio_req_ready,
  output logic [31:0]             mmio_req_addr,
  output logic [2:0]              mmio_req_size,
  output logic                    mmio_req_write,
  output logic [7:0]              mmio_req_wmask,
  output logic [63:0]             mmio_req_wdata,
  input  logic                    mmio_resp_valid,
  output logic                    mmio_resp_ready,
  input  logic [63:0]             mmio_resp_rdata,

  // AMBA APB3 slave CSR window (read-only; writes return PSLVERR)
  input  logic                    s_apb_psel,
  input  logic                    s_apb_penable,
  input  logic                    s_apb_pwrite,
  input  logic [31:0]             s_apb_paddr,
  /* verilator lint_off UNUSEDSIGNAL */
  input  logic [31:0]             s_apb_pwdata,
  /* verilator lint_on UNUSEDSIGNAL */
  output logic                    s_apb_pready,
  output logic [31:0]             s_apb_prdata,
  output logic                    s_apb_pslverr,

  // AMBA AXI4 64-bit master memory interface
  output logic [TXN_ID_WIDTH-1:0] m_axi_arid,
  output logic [31:0]             m_axi_araddr,
  output logic [7:0]              m_axi_arlen,
  output logic [2:0]              m_axi_arsize,
  output logic [1:0]              m_axi_arburst,
  output logic                    m_axi_arlock,
  output logic [3:0]              m_axi_arcache,
  output logic [2:0]              m_axi_arprot,
  output logic [3:0]              m_axi_arqos,
  output logic [3:0]              m_axi_arregion,
  output logic                    m_axi_arvalid,
  input  logic                    m_axi_arready,
  input  logic [TXN_ID_WIDTH-1:0] m_axi_rid,
  input  logic [63:0]             m_axi_rdata,
  input  logic [1:0]              m_axi_rresp,
  input  logic                    m_axi_rlast,
  input  logic                    m_axi_rvalid,
  output logic                    m_axi_rready,

  output logic [TXN_ID_WIDTH-1:0] m_axi_awid,
  output logic [31:0]             m_axi_awaddr,
  output logic [7:0]              m_axi_awlen,
  output logic [2:0]              m_axi_awsize,
  output logic [1:0]              m_axi_awburst,
  output logic                    m_axi_awlock,
  output logic [3:0]              m_axi_awcache,
  output logic [2:0]              m_axi_awprot,
  output logic [3:0]              m_axi_awqos,
  output logic [3:0]              m_axi_awregion,
  output logic                    m_axi_awvalid,
  input  logic                    m_axi_awready,
  output logic [63:0]             m_axi_wdata,
  output logic [7:0]              m_axi_wstrb,
  output logic                    m_axi_wlast,
  output logic                    m_axi_wvalid,
  input  logic                    m_axi_wready,
  input  logic [TXN_ID_WIDTH-1:0] m_axi_bid,
  input  logic [1:0]              m_axi_bresp,
  input  logic                    m_axi_bvalid,
  output logic                    m_axi_bready,

  // IP status & error outputs
  output logic                    fatal_error,
  output logic                    protocol_error,
  output logic [7:0]              error_status
);
  logic reset_sync;
  assign reset_sync = ~rst_n;

  logic                    cpu_req_valid_u  [0:1];
  logic                    cpu_req_ready_u  [0:1];
  logic [31:0]             cpu_req_addr_u   [0:1];
  logic                    cpu_req_write_u  [0:1];
  logic [7:0]              cpu_req_wmask_u  [0:1];
  logic [63:0]             cpu_req_wdata_u  [0:1];
  logic                    cpu_resp_valid_u [0:1];
  logic                    cpu_resp_ready_u [0:1];
  logic [31:0]             cpu_resp_addr_u  [0:1];
  logic                    cpu_resp_write_u [0:1];
  logic [63:0]             cpu_resp_rdata_u [0:1];
  logic [TXN_ID_WIDTH-1:0] cpu_resp_txn_id_u[0:1];

  logic [1:0] l1_ctrl_err;
  logic [1:0] l1_arr_err;
  logic       dir_err;
  logic       l2_err;
  logic       mem_proto_err;
  logic       mem_err;
  logic       axi_err;
  logic       mmio_err;

  assign cpu_req_valid_u[0] = cpu0_req_valid;
  assign cpu_req_valid_u[1] = cpu1_req_valid;
  assign cpu0_req_ready     = cpu_req_ready_u[0];
  assign cpu1_req_ready     = cpu_req_ready_u[1];
  assign cpu_req_addr_u[0]  = cpu0_req_addr;
  assign cpu_req_addr_u[1]  = cpu1_req_addr;
  assign cpu_req_write_u[0] = cpu0_req_write;
  assign cpu_req_write_u[1] = cpu1_req_write;
  assign cpu_req_wmask_u[0] = cpu0_req_wmask;
  assign cpu_req_wmask_u[1] = cpu1_req_wmask;
  assign cpu_req_wdata_u[0] = cpu0_req_wdata;
  assign cpu_req_wdata_u[1] = cpu1_req_wdata;

  assign cpu0_resp_valid    = cpu_resp_valid_u[0];
  assign cpu1_resp_valid    = cpu_resp_valid_u[1];
  assign cpu_resp_ready_u[0]= cpu0_resp_ready;
  assign cpu_resp_ready_u[1]= cpu1_resp_ready;
  assign cpu0_resp_addr     = cpu_resp_addr_u[0];
  assign cpu1_resp_addr     = cpu_resp_addr_u[1];
  assign cpu0_resp_write    = cpu_resp_write_u[0];
  assign cpu1_resp_write    = cpu_resp_write_u[1];
  assign cpu0_resp_rdata    = cpu_resp_rdata_u[0];
  assign cpu1_resp_rdata    = cpu_resp_rdata_u[1];
  assign cpu0_resp_txn_id   = cpu_resp_txn_id_u[0];
  assign cpu1_resp_txn_id   = cpu_resp_txn_id_u[1];

  assign m_axi_arqos    = 4'b0000;
  assign m_axi_arregion = 4'b0000;
  assign m_axi_awqos    = 4'b0000;
  assign m_axi_awregion = 4'b0000;

  CoherentCacheAxiSubsystem #(
    .TXN_ID_WIDTH        (TXN_ID_WIDTH),
    .AXI_MAX_OUTSTANDING (AXI_MAX_OUTSTANDING),
    .NUM_MSHRS           (NUM_MSHRS),
    .L1_SETS             (L1_SETS),
    .L2_SETS             (L2_SETS)
  ) u_subsystem (
    .clock                        (clk),
    .reset                        (reset_sync),
    .cpu_req_valid                (cpu_req_valid_u),
    .cpu_req_ready                (cpu_req_ready_u),
    .cpu_req_addr                 (cpu_req_addr_u),
    .cpu_req_write                (cpu_req_write_u),
    .cpu_req_wmask                (cpu_req_wmask_u),
    .cpu_req_wdata                (cpu_req_wdata_u),
    .cpu_resp_valid               (cpu_resp_valid_u),
    .cpu_resp_ready               (cpu_resp_ready_u),
    .cpu_resp_addr                (cpu_resp_addr_u),
    .cpu_resp_write               (cpu_resp_write_u),
    .cpu_resp_rdata               (cpu_resp_rdata_u),
    .cpu_resp_txn_id              (cpu_resp_txn_id_u),
    .mmio_req_valid               (mmio_req_valid),
    .mmio_req_ready               (mmio_req_ready),
    .mmio_req_addr                (mmio_req_addr),
    .mmio_req_size                (mmio_req_size),
    .mmio_req_write               (mmio_req_write),
    .mmio_req_wmask               (mmio_req_wmask),
    .mmio_req_wdata               (mmio_req_wdata),
    .mmio_resp_valid              (mmio_resp_valid),
    .mmio_resp_ready              (mmio_resp_ready),
    .mmio_resp_rdata              (mmio_resp_rdata),
    .apb_psel                     (s_apb_psel),
    .apb_penable                  (s_apb_penable),
    .apb_pwrite                   (s_apb_pwrite),
    .apb_paddr                    (s_apb_paddr),
    .apb_pready                   (s_apb_pready),
    .apb_prdata                   (s_apb_prdata),
    .apb_pslverr                  (s_apb_pslverr),
    .axi_arid                     (m_axi_arid),
    .axi_araddr                   (m_axi_araddr),
    .axi_arlen                    (m_axi_arlen),
    .axi_arsize                   (m_axi_arsize),
    .axi_arburst                  (m_axi_arburst),
    .axi_arlock                   (m_axi_arlock),
    .axi_arcache                  (m_axi_arcache),
    .axi_arprot                   (m_axi_arprot),
    .axi_arvalid                  (m_axi_arvalid),
    .axi_arready                  (m_axi_arready),
    .axi_rid                      (m_axi_rid),
    .axi_rdata                    (m_axi_rdata),
    .axi_rresp                    (m_axi_rresp),
    .axi_rlast                    (m_axi_rlast),
    .axi_rvalid                   (m_axi_rvalid),
    .axi_rready                   (m_axi_rready),
    .axi_awid                     (m_axi_awid),
    .axi_awaddr                   (m_axi_awaddr),
    .axi_awlen                    (m_axi_awlen),
    .axi_awsize                   (m_axi_awsize),
    .axi_awburst                  (m_axi_awburst),
    .axi_awlock                   (m_axi_awlock),
    .axi_awcache                  (m_axi_awcache),
    .axi_awprot                   (m_axi_awprot),
    .axi_awvalid                  (m_axi_awvalid),
    .axi_awready                  (m_axi_awready),
    .axi_wdata                    (m_axi_wdata),
    .axi_wstrb                    (m_axi_wstrb),
    .axi_wlast                    (m_axi_wlast),
    .axi_wvalid                   (m_axi_wvalid),
    .axi_wready                   (m_axi_wready),
    .axi_bid                      (m_axi_bid),
    .axi_bresp                    (m_axi_bresp),
    .axi_bvalid                   (m_axi_bvalid),
    .axi_bready                   (m_axi_bready),
    .l1_controller_protocol_error (l1_ctrl_err),
    .l1_array_protocol_error      (l1_arr_err),
    .directory_protocol_error     (dir_err),
    .l2_protocol_error            (l2_err),
    .memory_adapter_protocol_error(mem_proto_err),
    .memory_adapter_error         (mem_err),
    .axi_adapter_protocol_error   (axi_err),
    .mmio_protocol_error          (mmio_err),
    .fatal_error                  (fatal_error)
  );

  assign protocol_error = (|l1_ctrl_err) | (|l1_arr_err) | dir_err | l2_err |
                          mem_proto_err | axi_err | mmio_err;

  assign error_status = {
    mmio_err,
    (mem_proto_err | mem_err | axi_err),
    l2_err,
    dir_err,
    (|l1_arr_err),
    l1_ctrl_err[1],
    l1_ctrl_err[0],
    fatal_error
  };
endmodule
