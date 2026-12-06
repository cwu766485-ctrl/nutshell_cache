# NutShell Cache IP V1.4 — SoC 集成指南 (Integration Guide)

> **适用版本**: V1.4  
> **规范顶层**: [`NutShellCacheIpTop`](file:///home/ray/workspace/nutshell_cache/rtl/top/NutShellCacheIpTop.sv)  
> **配套规格**: [ip_spec_v1.4.md](file:///home/ray/workspace/nutshell_cache/docs/ip_spec_v1.4.md)  

---

## 1. RTL 文件列表 (Filelists)

IP 的全部可综合 RTL 位于 `rtl/` 目录，严格遵循“控制器与存储体解耦”原则：

1. **存储适配层（三选一，须置于主文件列表之前或一并编译）**：
   - 行为级 RTL 仿真默认：[sram_behavioral.f](file:///home/ray/workspace/nutshell_cache/rtl/sram/sram_behavioral.f)
   - TSMC 28nm HPC+ ASIC：[sram_tsmc28.f](file:///home/ray/workspace/nutshell_cache/rtl/sram/sram_tsmc28.f)（需配合 `+define+SRAM_TECH_TSMC28` 及外部 PDK `.v`/`.db`）
   - FPGA BRAM 综合推导：[sram_fpga_bram.f](file:///home/ray/workspace/nutshell_cache/rtl/sram/sram_fpga_bram.f)（需配合 `+define+SRAM_TECH_FPGA_BRAM`）
2. **核内规范 Soft IP 文件列表**：
   - [NutShellCacheIp.files.f](file:///home/ray/workspace/nutshell_cache/rtl/NutShellCacheIp.files.f)（以 `rtl/` 为工作目录解析相对路径）

> **注意**：`rtl/Coherence.files.f` 保留以兼容既有 DV/Cocotb 回归与 Yosys 形式验证流程，默认包含 `sram/SramSpBehavioral.sv` 与 `sram/SramSpWrapper.sv`。

---

## 2. 顶层例化模板 (Instantiation Template)

```systemverilog
NutShellCacheIpTop #(
  .TXN_ID_WIDTH        (4),
  .AXI_MAX_OUTSTANDING (4),
  .NUM_MSHRS           (4),
  .L1_SETS             (128), // 2 x 32 KiB L1D
  .L2_SETS             (512)  // 256 KiB Shared L2
) u_nutshell_cache_ip (
  .clk              (sys_clk),
  .rst_n            (sys_rst_n),

  // Core 0 LSU
  .cpu0_req_valid   (cpu0_req_valid),
  .cpu0_req_ready   (cpu0_req_ready),
  .cpu0_req_addr    (cpu0_req_addr),
  .cpu0_req_write   (cpu0_req_write),
  .cpu0_req_wmask   (cpu0_req_wmask),
  .cpu0_req_wdata   (cpu0_req_wdata),
  .cpu0_resp_valid  (cpu0_resp_valid),
  .cpu0_resp_ready  (cpu0_resp_ready),
  .cpu0_resp_addr   (cpu0_resp_addr),
  .cpu0_resp_write  (cpu0_resp_write),
  .cpu0_resp_rdata  (cpu0_resp_rdata),
  .cpu0_resp_txn_id (cpu0_resp_txn_id),

  // Core 1 LSU
  .cpu1_req_valid   (cpu1_req_valid),
  .cpu1_req_ready   (cpu1_req_ready),
  .cpu1_req_addr    (cpu1_req_addr),
  .cpu1_req_write   (cpu1_req_write),
  .cpu1_req_wmask   (cpu1_req_wmask),
  .cpu1_req_wdata   (cpu1_req_wdata),
  .cpu1_resp_valid  (cpu1_resp_valid),
  .cpu1_resp_ready  (cpu1_resp_ready),
  .cpu1_resp_addr   (cpu1_resp_addr),
  .cpu1_resp_write  (cpu1_resp_write),
  .cpu1_resp_rdata  (cpu1_resp_rdata),
  .cpu1_resp_txn_id (cpu1_resp_txn_id),

  // Uncached MMIO Bypass ([0x3000_0000, 0x8000_0000))
  .mmio_req_valid   (mmio_req_valid),
  .mmio_req_ready   (mmio_req_ready),
  .mmio_req_addr    (mmio_req_addr),
  .mmio_req_size    (mmio_req_size),
  .mmio_req_write   (mmio_req_write),
  .mmio_req_wmask   (mmio_req_wmask),
  .mmio_req_wdata   (mmio_req_wdata),
  .mmio_resp_valid  (mmio_resp_valid),
  .mmio_resp_ready  (mmio_resp_ready),
  .mmio_resp_rdata  (mmio_resp_rdata),

  // AMBA APB3 Read-Only CSR
  .s_apb_psel       (s_apb_psel),
  .s_apb_penable    (s_apb_penable),
  .s_apb_pwrite     (s_apb_pwrite),
  .s_apb_paddr      (s_apb_paddr),
  .s_apb_pwdata     (s_apb_pwdata),
  .s_apb_pready     (s_apb_pready),
  .s_apb_prdata     (s_apb_prdata),
  .s_apb_pslverr    (s_apb_pslverr),

  // AMBA AXI4 64-bit Master
  .m_axi_arid       (m_axi_arid),
  .m_axi_araddr     (m_axi_araddr),
  .m_axi_arlen      (m_axi_arlen),
  .m_axi_arsize     (m_axi_arsize),
  .m_axi_arburst    (m_axi_arburst),
  .m_axi_arlock     (m_axi_arlock),
  .m_axi_arcache    (m_axi_arcache),
  .m_axi_arprot     (m_axi_arprot),
  .m_axi_arqos      (m_axi_arqos),
  .m_axi_arregion   (m_axi_arregion),
  .m_axi_arvalid    (m_axi_arvalid),
  .m_axi_arready    (m_axi_arready),
  .m_axi_rid        (m_axi_rid),
  .m_axi_rdata      (m_axi_rdata),
  .m_axi_rresp      (m_axi_rresp),
  .m_axi_rlast      (m_axi_rlast),
  .m_axi_rvalid     (m_axi_rvalid),
  .m_axi_rready     (m_axi_rready),
  .m_axi_awid       (m_axi_awid),
  .m_axi_awaddr     (m_axi_awaddr),
  .m_axi_awlen      (m_axi_awlen),
  .m_axi_awsize     (m_axi_awsize),
  .m_axi_awburst    (m_axi_awburst),
  .m_axi_awlock     (m_axi_awlock),
  .m_axi_awcache    (m_axi_awcache),
  .m_axi_awprot     (m_axi_awprot),
  .m_axi_awqos      (m_axi_awqos),
  .m_axi_awregion   (m_axi_awregion),
  .m_axi_awvalid    (m_axi_awvalid),
  .m_axi_awready    (m_axi_awready),
  .m_axi_wdata      (m_axi_wdata),
  .m_axi_wstrb      (m_axi_wstrb),
  .m_axi_wlast      (m_axi_wlast),
  .m_axi_wvalid     (m_axi_wvalid),
  .m_axi_wready     (m_axi_wready),
  .m_axi_bid        (m_axi_bid),
  .m_axi_bresp      (m_axi_bresp),
  .m_axi_bvalid     (m_axi_bvalid),
  .m_axi_bready     (m_axi_bready),

  // Status & Fail-Stop Error
  .fatal_error      (cache_fatal_error),
  .protocol_error   (cache_protocol_error),
  .error_status     (cache_error_status)
);
```

---

## 3. 时钟、复位与总线集成检查清单 (Checklist)

### 3.1 时钟与复位协同
- **单时钟域**：全 IP 运行于单一 `clk` 域，无内部门控衍生时钟或跨时钟域路径；若外部 CPU/总线位于不同时钟域，须在 IP 外部完成 CDC 桥接。
- **同步低有效复位**：`rst_n` 须至少保持 **4 个有效 `clk` 周期** 为低，并在 `clk` 上升沿同步撤销。
- **外部 AXI 从设备协同复位**：在 `rst_n` 拉低或 `fatal_error` 触发系统复位时，外部 AXI4 互联/内存控制器必须同步复位或完成在途突发排空，避免旧 `RID`/`BID` 在复位后误注入。

### 3.2 总线连接检查清单
- [ ] **LSU**：保证 `req_valid && !req_ready` 期间载荷稳定；`resp_ready` 不可永久拉低（否则阻塞对应核与潜在 Snoop 推进）。
- [ ] **AXI4**：连接全 64-bit 数据通道；从设备须支持 `ARLEN=7 / AWSIZE=3 / ARBURST=INCR` 的 8-beat 突发，并保持 `RID` 与 `ARID` 一致。若从设备返回非 `OKAY`（`2'b00`）响应，IP 将锁定 `fatal_error=1` 并记录在 `error_status[2]`/`[4]`。
- [ ] **APB3**：只读 CSR 窗口映射至 SoC 外设基址（建议 4 KiB 对齐，低 5 位偏移 `0x00–0x18`）；不使用的写操作将正常响应 `s_apb_pready=1` 与 `s_apb_pslverr=1`。
- [ ] **MMIO**：若系统无需 MMIO 旁路，不得向 `[0x3000_0000, 0x8000_0000)` 发起访问，或将 `mmio_req_ready` 接常量 `1'b0` 并在软件侧禁止访问该区间。

---

## 4. SRAM 工艺适配与迁移指南

### 4.1 选择现有后端
通过编译宏切换 [`SramSpWrapper`](file:///home/ray/workspace/nutshell_cache/rtl/sram/SramSpWrapper.sv) 后端，控制器 RTL **零修改**：

| 目标平台 | 编译宏 | 使用文件列表 | 外部依赖 |
|---|---|---|---|
| RTL 仿真 / 形式验证 | 默认（或 `+define+SRAM_TECH_BEHAVIORAL`） | `rtl/sram/sram_behavioral.f` | 无 |
| FPGA 原型验证 | `+define+SRAM_TECH_FPGA_BRAM` | `rtl/sram/sram_fpga_bram.f` | Vivado/Quartus `ram_style="block"` 推导 |
| TSMC 28nm HPC+ ASIC | `+define+SRAM_TECH_TSMC28` | `rtl/sram/sram_tsmc28.f` | 外部挂载 `TS1N28HPCPL2SVTB4096X64M4MWBASO` Verilog/`.db`（仿真加 `+define+UNIT_DELAY +notimingchecks +nospecify`） |

### 4.2 迁移至新工艺节点（如 40nm / 14nm / 7nm）
1. 在 `rtl/sram/` 下新建 `SramSp<Tech>.sv`，保持与 `SramSpWrapper` 完全相同的参数与端口定义（`clk, en, we, addr, wmask, wdata, rdata`）。
2. 将目标工艺 `4096×64` 单端口 SRAM 宏的片选、写使能与字节掩码极性映射至 `en/we/wmask`，并将 BIST/低功耗引脚绑定至正常工作电平；保证 **1 周期同步读 + `!en` 保持 `rdata`** 契约。
3. 在 `SramSpWrapper.sv` 中新增 `` `elsif SRAM_TECH_<NEW> `` 分支并创建 `rtl/sram/sram_<new>.f`。
4. 使用 `dv/blocks/sram_sp_wrapper/tb/SramSpWrapper_tb.sv` 执行新后端与 `SramSpBehavioral` 的随机锁步比对（2000+ 次操作 0 失配），随后直接运行全系统回归。

---

## 5. 可复现验证与审计命令

| 验证项目 | 运行命令 | 输出位置 |
|---|---|---|
| VCS 全量 DV + SVA 回归（30 用例，含 3 种 SRAM 后端） | `bash scripts/run_v14_vcs_regression.sh` | [vcs_regression_summary.csv](file:///home/ray/workspace/nutshell_cache/reports/v1.4/dv/vcs_regression_summary.csv) |
| VC Formal FPV 形式验证（5 个目标） | `bash scripts/run_v14_vc_formal.sh` | [vc_formal_summary.md](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/vc_formal_summary.md) |
| V1.4 性能基准测试（AXI v3 + Core v4） | `bash scripts/run_v14_benchmark.sh` | [v14_sram_benchmark.csv](file:///home/ray/workspace/nutshell_cache/benchmarks/results/v14_sram_benchmark.csv) |
| SpyGlass Lint / CDC / RDC 审计 | `bash scripts/run_v14_spyglass.sh` | [reports/v1.4/spyglass/](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/) |
