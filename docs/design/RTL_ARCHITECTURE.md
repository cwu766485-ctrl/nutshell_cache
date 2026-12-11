# NutShell Cache RTL 架构

适用 v1.3.2 及 **V1.4** Soft IP。参数、协议和时钟复位见 [规格](SPECIFICATION.md)，集成指南见 [INTEGRATION_GUIDE.md](INTEGRATION_GUIDE.md)。[原 RTL 目录导航](../../rtl/README.md) 由发布 SHA256 冻结。

```text
NutShellCacheIpTop (V1.4 唯一对外 Soft IP Top)
└── CoherentCacheAxiSubsystem (u_subsystem)
    ├── CoherentCacheSubsystem (cache_core)
    │   ├── CpuMmioRouter
    │   ├── DualL1MesiCluster
    │   │   ├── 每核 MesiL1Controller → MesiL1SnoopArbiter
    │   │   ├── 每核 MesiL1Array (1× SramSpWrapper 4096×64) 与 secondary/replacement 控制
    │   │   └── CoherenceRequestArbiter → CoherenceRequestArbiterCore
    │   ├── DirectoryMshrBank → 默认四个 DirectoryController
    │   ├── SharedL2DirectoryArray (8× SramSpWrapper 4096×64, Per-Way 仲裁)
    │   ├── SharedLineEngine
    │   ├── L2LineWriteArbiter
    │   └── MemoryRefillMshrBank
    ├── LineMemoryAxi4Adapter
    └── CachePerformanceCsr
```

| 模块 | 所有权、接口与竞争 |
| --- | --- |
| [CpuMmioRouter](../../rtl/interconnect/CpuMmioRouter.sv) | CPU 地址译码、cacheable 透传、MMIO owner 与响应回路 |
| [DualL1MesiCluster](../../rtl/cluster/DualL1MesiCluster.sv) | 每核访存数组、primary/secondary 响应、Put/replay 与 Snoop 准入；经 request arbiter 路由 |
| [MesiL1Controller](../../rtl/l1/MesiL1Controller.sv) | Primary CPU、Snoop 状态机；处理请求、Grant、refill、metadata、response 和错误 |
| [DirectoryMshrBank](../../rtl/directory/DirectoryMshrBank.sv) | 选择空闲 context、约束同 line/同 set 活动、锁定未握手输出、按事务路由 commit |
| [DirectoryController](../../rtl/directory/DirectoryController.sv) | 捕获目录快照，处理 transfer 或 Snoop，更新目录，发 Grant，等待 commit 后退休 |
| [SharedLineEngine](../../rtl/coherence/SharedLineEngine.sv) | 共享 refill/PutM/victim；victim 无效化、回写、清理和 L2 状态迁移 |
| [L2LineWriteArbiter](../../rtl/interconnect/L2LineWriteArbiter.sv) | 分配 L2 共享 line write，维持多拍传输拥有者 |
| [MemoryRefillMshrBank](../../rtl/bus/axi/MemoryRefillMshrBank.sv) | 读 ID、refill 地址、beat 进度、写入路由和退休 |
| [LineMemoryAxi4Adapter](../../rtl/bus/axi/LineMemoryAxi4Adapter.sv) | Line memory 到 AXI 的 AR/R 与 AW/W/B，槽、队列和协议错误 |
| [CachePerformanceCsr](../../rtl/bus/apb/CachePerformanceCsr.sv) | APB 统计和错误状态 |

## 数据与事务生命周期

CPU 经 MMIO 分流和 L1 tag lookup。命中由私有路径响应，miss 经 request arbiter 分配目录 context。共享 lookup 由当前 transfer/grant 或新请求所有，准入保持地址与快照一致。L2 miss 分配 refill MSHR，背端返回经共享写仲裁写入 L2。Grant 路由到目的核独立 L2 读口，经 L1 流写数据，再更新 metadata 和 commit。脏 victim 与 owner-data Snoop 共用引擎或 L2 写入资源，对外 AW/W/B 和对内 Put/Snoop 分别保持事务身份。

[逐实例 FSM 矩阵](../../reports/release_v1.3.2/fsm_transition_matrix.csv)记录 primary、secondary、四个 Directory、Snoop、MMIO 和集成/独立引擎义务。时钟与同步复位来自基座顶层。

## 存储与构建

- [L1 array](../../rtl/l1/MesiL1Array.sv) 数据存储经 [`SramSpWrapper`](../../rtl/sram/SramSpWrapper.sv) 映射为每核 1 个 `4096×64` 同步单端口 SRAM（`BYTE_WRITE=1`），Tag/Valid/MESI 与 replacement pointer 保留为可综合寄存器阵列。
- [共享 L2 array](../../rtl/l2/SharedL2DirectoryArray.sv) 数据存储经 [`SramSpWrapper`](../../rtl/sram/SramSpWrapper.sv) 映射为 8 个 Per-Way `4096×64` 同步单端口 SRAM（`BYTE_WRITE=0`），Metadata 与目录状态保留为寄存器阵列，并维护 `line_wr_written_beats_q` 写后读保护。
- [SRAM 适配层](../../rtl/sram/SramSpWrapper.sv) 支持编译宏切换 `SRAM_TECH_BEHAVIORAL`（默认）、`SRAM_TECH_FPGA_BRAM`（[FPGA BRAM](../../rtl/sram/SramSpFpgaBram.sv)）与 `SRAM_TECH_TSMC28`（[TSMC 28nm](../../rtl/sram/SramSpTsmc28.sv)，映射到 10 个 `TS1N28HPCPL2SVTB4096X64M4MWBASO` 宏）。
- Context、refill 追踪、AXI 槽与缓冲属于控制存储。宏与综合状态见 [ASIC 入口](../asic/README.md)。
- V1.4 Soft IP 规范编译清单为 [NutShellCacheIp.files.f](../../rtl/NutShellCacheIp.files.f)（搭配 `rtl/sram/sram_{behavioral,tsmc28,fpga_bram}.f`）；[Coherence.files.f](../../rtl/Coherence.files.f) 保留用于开源 DV/Formal 基线（`make coherence_build` / `make coherence_axi_build`）。原单核 L1（`legacy_l1/`、`Cache.files.f`）已于 2026-12-10 移除，可在 tag `v1.6` 查阅。 [独立块索引](../../dv/blocks/README.md)
