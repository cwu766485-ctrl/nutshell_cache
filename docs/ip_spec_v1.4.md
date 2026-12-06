# NutShell Cache IP V1.4 — IP 规格说明书 (IP Specification & Interface Contract)

> **版本**: V1.4 (Soft IP Preparation & SRAM Abstraction Freeze)  
> **状态**: 功能冻结 (Functional Freeze) / 可集成 Soft IP  
> **规范顶层模块**: [`NutShellCacheIpTop`](file:///home/ray/workspace/nutshell_cache/rtl/top/NutShellCacheIpTop.sv)  

---

## 1. 产品定义与冻结边界 (Checklist #1)

### 1.1 产品定位
**NutShell Cache IP** 是一款双核目录式 MESI 一致性缓存子系统软核 IP（Dual-Core Directory-Based MESI Coherent Cache Subsystem Soft IP），提供工艺无关的 SystemVerilog RTL 与 28nm ASIC 参考实现适配层。

### 1.2 架构基线 (Architecture Baseline)

| 参数/特性 | 冻结基线规格 |
|---|---|
| L1 Data Cache | 双核私有，每核 **32 KiB**，4-way 组相联（`L1_SETS = 128`，64 B cache line） |
| Shared L2 Cache | 共享 **256 KiB**，8-way 组相联，**Inclusive**（`L2_SETS = 512`，64 B cache line） |
| 一致性协议 | 目录式 **MESI**（Modified / Exclusive / Shared / Invalid），L2 目录与 L1 状态严格包含 |
| 并发上下文 | **4 个 Directory Transaction Contexts** + **4 个 Refill MSHRs** |
| 非阻塞特性 | **Hit-under-Miss**、**Secondary Read Miss**（合并同核/跨核同线读缺失） |
| 传输优化 | **Critical-Word-First (CWF)** 与 **Early Restart** |
| 外部总线接口 | **AMBA AXI4** 64-bit 主设备接口（8-beat INCR 突发）、**AMBA APB3** 32-bit 只读性能 CSR 从设备接口、**MMIO Bypass** 主设备接口 |
| 存储器抽象 | 统一单端口同步 SRAM 契约 [`SramSpWrapper`](file:///home/ray/workspace/nutshell_cache/rtl/sram/SramSpWrapper.sv)，全子系统数据阵列映射为 **10 × `4096×64` 单端口同步 SRAM**（2× L1 数据阵列 + 8× L2 数据阵列） |

### 1.3 V1.4 范围冻结边界 (Scope Freeze)
为保证 Soft IP 的可验证性与可复用性，以下范围严格冻结：
- **不包含** CPU 核微架构开发或核数扩展（固定 2 核：`cpu0` / `cpu1`）。
- **不包含** 一致性协议扩展（固定目录式 MESI）。
- **不包含** 强制物理版图实现与 DFT/ATPG 插入。
- **不直接耦合工艺库**：任何工艺相关宏单元（如 TSMC 28nm SRAM）仅允许隔离在 `rtl/sram/` 适配层内，且仓库内严禁包含任何受 NDA 保护的 PDK 网表/库文件。

---

## 2. 唯一对外集成顶层与参数定义 (Checklist #2)

### 2.1 规范顶层与层次结构
外部 SoC / 测试平台集成的唯一规范顶层为 [`NutShellCacheIpTop`](file:///home/ray/workspace/nutshell_cache/rtl/top/NutShellCacheIpTop.sv)：

```text
NutShellCacheIpTop                      (唯一对外扁平化 Soft IP Top)
 └── u_subsystem: CoherentCacheAxiSubsystem
      ├── cache_core: CoherentCacheSubsystem
      │    ├── l1_cluster: DualL1MesiCluster
      │    │    ├── g_core[0].l1_ctrl / l1_arr (MesiL1Array -> 1x SramSpWrapper 4096x64)
      │    │    └── g_core[1].l1_ctrl / l1_arr (MesiL1Array -> 1x SramSpWrapper 4096x64)
      │    ├── req_arbiter: CoherenceRequestArbiter
      │    ├── directory_ctrl / mshr_bank (4 Contexts)
      │    ├── l2_array: SharedL2DirectoryArray (8x SramSpWrapper 4096x64)
      │    ├── shared_line_engine: SharedLineEngine
      │    └── refill_mshr_bank: MemoryRefillMshrBank (4 MSHRs)
      ├── mmio_router: CpuMmioRouter
      ├── memory_adapter: LineMemoryAxi4Adapter
      └── performance_csr: CachePerformanceCsr
```

### 2.2 顶层参数 (Parameters)

| 参数名 | 默认值 | 说明 |
|---|---:|---|
| `TXN_ID_WIDTH` | `coherence_protocol_pkg::TXN_ID_WIDTH` (`4`) | 事务 ID 位宽，透传至 `cpu*_resp_txn_id` 与 AXI `arid/awid/rid/bid` |
| `AXI_MAX_OUTSTANDING` | `4` | AXI4 读写各自最大在途突发数量 |
| `NUM_MSHRS` | `AXI_MAX_OUTSTANDING` (`4`) | 缺失状态保持寄存器（MSHR）数量 |
| `L1_SETS` | `128` | 每核 L1D 组数（生产默认 `128` -> 32 KiB；仅形式验证缩减几何使用小值） |
| `L2_SETS` | `512` | 共享 L2 组数（生产默认 `512` -> 256 KiB；仅形式验证缩减几何使用小值） |

### 2.3 时钟、复位与全局状态端口

| 信号名 | 方向 | 位宽 | 语义与约束 |
|---|---|---:|---|
| `clk` | `input` | 1 | 单一全局同步时钟（上升沿采样），推荐目标频率 800 MHz (1.25 ns) |
| `rst_n` | `input` | 1 | 单一**同步低有效复位**（`rst_n == 0` 复位，内部取反为 `reset_sync = ~rst_n`） |
| `fatal_error` | `output` | 1 | 致命故障锁定输出（含协议违例或 AXI 不可恢复响应错误），置位后需系统复位恢复 |
| `protocol_error` | `output` | 1 | 内部或总线协议违例聚合标志 |
| `error_status` | `output` | 8 | 错误状态向量：`[0] fatal`, `[1] protocol`, `[2] mem_err`, `[3] mmio_proto`, `[4] axi_err`, `[5] dir_err`, `[6] l2_err`, `[7] |l1_err` |

---

## 3. CPU LSU 请求与响应接口契约 (Checklist #3)

每个核心（`c ∈ {0, 1}`，前缀 `cpu0_*` / `cpu1_*`）提供独立的 64-bit 访存请求通道与响应通道：

| 信号名 | 方向 | 位宽 | 说明 |
|---|---|---:|---|
| `cpu{0,1}_req_valid` | `input` | 1 | 请求有效（标准 valid/ready 握手） |
| `cpu{0,1}_req_ready` | `output` | 1 | IP 就绪接收请求 |
| `cpu{0,1}_req_addr` | `input` | 32 | 字节地址。**Cacheable** 区间见下；**MMIO** 区间 `[0x3000_0000, 0x8000_0000)` 自动旁路 |
| `cpu{0,1}_req_write` | `input` | 1 | `0` = 读（Load），`1` = 写（Store） |
| `cpu{0,1}_req_wmask` | `input` | 8 | 写字节掩码（高有效，仅 `write==1` 或 MMIO 有效） |
| `cpu{0,1}_req_wdata` | `input` | 64 | 64-bit 写数据（按字节通道与 `wmask` 对齐） |
| `cpu{0,1}_resp_valid` | `output` | 1 | 响应有效 |
| `cpu{0,1}_resp_ready` | `input` | 1 | CPU 就绪接收响应 |
| `cpu{0,1}_resp_addr` | `output` | 32 | 对应请求的地址回显 |
| `cpu{0,1}_resp_write` | `output` | 1 | 对应请求的读写类型回显 |
| `cpu{0,1}_resp_rdata` | `output` | 64 | 读响应数据（写响应时无定义/保持 0） |
| `cpu{0,1}_resp_txn_id` | `output` | `TXN_ID_WIDTH` | 事务 ID 回显 |

### 3.1 关键接口契约规则
1. **Valid/Ready 稳定性**：一旦 `cpu{c}_req_valid` 拉高且 `cpu{c}_req_ready == 0`，外部 CPU **必须**保持 `valid` 与全部请求载荷（`addr/write/wmask/wdata`）稳定，直至 `req_valid && req_ready` 握手完成。响应通道同理。
2. **地址路由与对齐**：
   - 地址区间 `[0x3000_0000, 0x8000_0000)` 由 [`CpuMmioRouter`](file:///home/ray/workspace/nutshell_cache/rtl/interconnect/CpuMmioRouter.sv) 路由至非缓存 `mmio_*` 旁路接口（单在途串行化）。
   - 其余地址视为可缓存内存（Cacheable），内部按 64-byte 行对齐（`addr[31:6]`）与 8-byte 字内节拍（`addr[5:3]`）访问。
3. **命中与缺失时序**：
   - **Warm L1 Read Hit**：请求握手当拍（`T0`）发起同步 SRAM 读，下一时钟沿（`T1`）SRAM `rdata` 输出并直接返回 `cpu{c}_resp_valid`（含请求握手共 **2 个时钟周期**，accept-to-resp **1 cycle**，与 V1.3.2 寄存器阵列零惩罚一致）。
   - **Hit-under-Miss**：单核在存在未完成 Miss 时，允许继续服务指向其他缓存行的 L1 Hit。

---

## 4. AXI4 / APB3 / MMIO 接口规范 (Checklist #4)

### 4.1 AMBA AXI4 主设备接口 (`m_axi_*`)
由 [`LineMemoryAxi4Adapter`](file:///home/ray/workspace/nutshell_cache/rtl/bus/axi/LineMemoryAxi4Adapter.sv) 驱动，支持最多 `AXI_MAX_OUTSTANDING = 4` 个读突发与 `4` 个写突发独立在途：

| 通道 | 固定/协议属性 |
|---|---|
| **AR / AW** | 64-bit 数据宽度 (`arsize/awsize = 3'b011` = 8 B)，8-beat 突发 (`arlen/awlen = 8'd7`)，递增突发 (`arburst/awburst = 2'b01` = INCR)，64-byte 行对齐 (`addr[5:0] == 6'b0`) |
| **保护与属性** | `arlock/awlock = 1'b0`，`arcache/awcache = 4'b0011`（Normal Non-cacheable Bufferable / Modifiable），`arprot/awprot = 3'b000`，`arqos/awqos = 4'b0000`，`arregion/awregion = 4'b0000` |
| **W 通道** | 全字节写使能 `m_axi_wstrb = 8'hFF`，`m_axi_wlast` 在第 8 个节拍严格置位；写数据严格按 `AW` 接收顺序发出 |
| **R / B 通道** | 读支持乱序/交织 `RID` 路由；若收到 `RRESP != 2'b00 (OKAY)` 或 `BRESP != 2'b00 (OKAY)`，置位 `memory_adapter_error` 并触发 `fatal_error` |

### 4.2 AMBA APB3 从设备 CSR 接口 (`s_apb_*`)
由 [`CachePerformanceCsr`](file:///home/ray/workspace/nutshell_cache/rtl/bus/apb/CachePerformanceCsr.sv) 提供只读 32-bit 性能计数与状态寄存器窗口（零等待周期，`s_apb_pready = s_apb_psel && s_apb_penable`；任何写操作或未映射偏移返回 `s_apb_pslverr = 1'b1`）：

| 字节偏移 (`s_apb_paddr`) | 名称 | 访问 | 说明 |
|---:|---|---|---|
| `0x0000_0000` | `PERF_L1_HIT_CNT` | RO | 双核 L1 命中累计次数（32-bit 模 $2^{32}$ 回绕） |
| `0x0000_0004` | `PERF_L1_MISS_CNT` | RO | 双核 L1 缺失累计次数 |
| `0x0000_0008` | `PERF_SNOOP_CNT` | RO | 双核 L1 监听（Snoop）处理次数 |
| `0x0000_000C` | `PERF_DIRTY_WB_CNT` | RO | L2 脏行写回（Dirty Writeback）次数 |
| `0x0000_0010` | `CACHE_ERROR_STATUS` | RO | `[0]` fatal, `[1]` protocol_error, `[2]` mem_err, `[3]` mmio_proto_err, `[4]` reserved (`[31:5] = 0`) |
| `0x0000_0014` | `PERF_ACCESS_CYCLES` | RO | 累计在途访存周期数（双核 `perf_inflight` 累加） |
| `0x0000_0018` | `PERF_ACCESS_COMPLETES` | RO | 累计完成访存次数（软件可用 `0x14 / 0x18` 计算平均延迟） |

### 4.3 MMIO 旁路主设备接口 (`mmio_*`)
用于 `[0x3000_0000, 0x8000_0000)` 非缓存外设访问：
- 单在途请求-响应模型（`mmio_req_valid/ready` -> `mmio_resp_valid/ready`），双核轮询仲裁。
- `mmio_req_size[2:0]`、`mmio_req_wmask[7:0]` 与 `mmio_req_wdata[63:0]` 直接透传 LSU 访问粒度与数据。

---

## 5. 工艺无关 SRAM 抽象与同步端口仲裁 (Checklist #5, #6)

### 5.1 统一 SRAM 时序契约 (`SramSpWrapper`)
所有存储实现（[`SramSpBehavioral`](file:///home/ray/workspace/nutshell_cache/rtl/sram/SramSpBehavioral.sv)、[`SramSpTsmc28`](file:///home/ray/workspace/nutshell_cache/rtl/sram/SramSpTsmc28.sv)、[`SramSpFpgaBram`](file:///home/ray/workspace/nutshell_cache/rtl/sram/SramSpFpgaBram.sv)）严格遵守同一同步单端口时序契约：
1. **同步单周期读**：在时钟上升沿采样 `en && !we`，下一周期在 `rdata` 输出对应 `addr` 的数据。
2. **输出保持（Hold on `!en`）**：当 `en == 0` 时，`rdata` 保持上一拍有效读出值不变（满足反压停顿安全性）。
3. **写操作（支持字节掩码）**：在时钟上升沿采样 `en && we`，当 `BYTE_WRITE != 0` 时按 `wmask[b]` 逐字节写入；当 `BYTE_WRITE == 0` 时整字写入。
4. **无阵列复位**：复位信号不清除 SRAM 存储单元内容，与真实 ASIC SRAM 宏物理特性完全一致。

### 5.2 全子系统 SRAM 宏映射 (10 × `4096×64`)
在 TSMC 28nm HPC+ 工艺下（`+define+SRAM_TECH_TSMC28`），全子系统 320 KiB 数据存储精确映射为 **10 个统一的 `TS1N28HPCPL2SVTB4096X64M4MWBASO` 宏**（4096 × 64-bit）：

| 模块 | 实例数 | 几何规格 (`DEPTH × WIDTH`) | `BYTE_WRITE` | 地址映射 |
|---|---:|---|---:|---|
| `MesiL1Array` (Core 0 & Core 1) | 2 (每核 1 个) | `4096 × 64` | `1` (8-bit 字节写掩码) | `{set[6:0], way[1:0], beat[2:0]}` |
| `SharedL2DirectoryArray` | 8 (每 Way 1 个) | `4096 × 64` | `0` (整 64-bit 节拍写) | `{set[8:0], beat[2:0]}` |

> **注**：L1/L2 的 Tag、Valid、MESI 状态、Directory Sharer/Owner/Dirty 等元数据阵列规模较小且需要单拍多端口并发检索及同步复位，在 V1.4 中保留为可综合寄存器阵列。

### 5.3 L1 与 L2 同步单端口仲裁规则
1. **L1 (`MesiL1Array`) 4 客户端单端口仲裁**：
   - 优先级顺序：`cpu_store` > `refill` > `cpu_data_rd` > `line_rd`（Snoop 回写读）。
   - 读数据路径配备 **1-word 停顿保持寄存器（Hold Register）**，在下游反压或高优先级写抢占时锁存 SRAM 输出字，确保零数据丢失。
2. **L2 (`SharedL2DirectoryArray`) Per-Way 单端口仲裁**：
   - 每个 Way 独立仲裁 4 个客户端：`line_wr`（最高优先级）> Round-Robin `{gnt_rd[0], gnt_rd[1], line_rd}`。
   - 针对 **Owner-to-Requester 同线写入与读出重叠（Owner Overlap）**，维护逐拍写入位掩码 `line_wr_written_beats_q`，仅允许 `gnt_rd` 读取已完成写入的节拍，消除读未写节拍的 RAW 冒险。
