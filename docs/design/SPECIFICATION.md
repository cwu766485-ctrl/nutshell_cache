# NutShell Cache 产品规格

适用 v1.3.2（`main` 基线）与 **V1.4**（`nutshell_v1.4_soft_ip_preparation` Soft IP 交付版）。SPEC ID 对应维护版验证计划。 [发布清单](../../reports/release_v1.3.2/manifest.json) · [V1.4 签核报告](../../reports/release_v1.4/v1.4_signoff_report.md) · [协议定义](../../rtl/common/CoherenceProtocol.sv) · [验证计划](../verification/VERIFICATION_PLAN.md) · [集成指南](INTEGRATION_GUIDE.md)

## SPEC-GEO · 产品、几何与地址

独立双核数据缓存 RTL 子系统。两个私有 L1D 经自定义目录式 MESI 接入共享 inclusive L2。验证边界从两个 LSU 风格端口延伸至 line memory 或 AXI4、MMIO 和 APB CSR。

| 默认配置 | Sets | Ways | 容量 | Tag / Set / Offset |
| --- | ---: | ---: | ---: | --- |
| 每核 L1D | 128 | 4 | 32 KiB | [31:13] / [12:6] / [5:0] |
| 共享 L2 | 512 | 8 | 256 KiB | [31:15] / [14:6] / [5:0] |

32 位字节地址，64 B line，由八个 64 位 beat 组成。字索引 [5:3]，字节偏移 [2:0]，way 由标签命中或替换逻辑选定。默认事务 ID 4 位。 [顶层参数与端口](../../rtl/top/CoherentCacheSubsystem.sv) · [L1 几何与接线](../../rtl/cluster/DualL1MesiCluster.sv)

## SPEC-COH · 权限、事务和恢复

L1 稳态为 I（无效）、S（共享读）、E（独占干净）、M（独占修改）。目录用 I、S、U 表示无 L1 副本、具有共享者和具有唯一 owner。U 在目录中合并 E/M；L2 仍保存 inclusive 条目，U 的最新数据可能在 owner 中。L2 dirty 状态记录对 backing memory 的写回义务。

| 消息 | 契约 |
| --- | --- |
| GetS | 无副本时可获 E；共享读获 S；存在 owner 时探查并获得相应数据 |
| GetM | 获取可写权限，按目录状态收回冲突副本，必要时传输最新数据 |
| Upgrade | 有效共享副本可通过无数据 M Grant 提升权限；过期请求按当前目录状态恢复 |
| PutS / PutE / PutM | 退休本地副本，PutM 在仍持有所有权时回传整行；合法过期 Put 保持当前目录状态并获得 PutAck |
| Snoop Read / Invalidate | 响应为 ACK、INV_ACK 或 Data，并按需回传整行及更新权限 |
| Grant / Grant commit | DataS/E/M 携带数据，M 或 PutAck 表示权限或退休；关联源核与 ID，commit 释放相应目录义务 |

排队 Upgrade 遇到已失效的目录状态 I，按 GetM 路径重取数据。若 owner 已无副本且目录收到合法的无数据 Snoop 响应，目录可从 L2 重试。L2 活 victim 的同地址请求会被互锁；替换阶段可接受对应的 victim Snoop，让发起中的本地 Put 正常完成过期处理。 [目录状态机](../../rtl/directory/DirectoryController.sv) · [L2 逐出修复案例](../case_studies/BUG_CASE_STUDIES.md)

## SPEC-CONC · 并发与填充

- 每核有 primary 控制事务和一个 secondary read-miss 槽。primary 处于 CPU_SEND_REQ 或 CPU_WAIT_GRANT 时，满足准入条件的独立读命中可以旁路。待决 primary 写阻止该旁路。
- Secondary 只接受读 miss，要求不同 L1 set、可用 way，且通过 Snoop、替换和响应准入。每核符合条件时可有两笔读 miss。写 miss 留在 primary 路径。
- 默认四个 Directory Context 独立维护请求生命周期，四个 refill MSHR 路由内存读返回。同 set 所有权竞争、同 line 请求、grant 接入与共享写端口会进一步约束并行度。目录槽数、AXI adapter 槽数和 CPU 可达并行度分别计量。
- L2 grant 读口按目的核独立。Grant 从请求字开始读取并回绕；对应字到达支持 early restart。AXI 仍发整行对齐的 INCR burst。提前 CPU 数据响应后，继续 line fill、元数据更新及事务 commit。
- 替换保留 victim 地址与事务身份。L2 inclusive victim 先撤销私有副本；脏 victim 的八拍写回及成功响应完成后才完成相应回收。

[准入与 early restart](../../rtl/cluster/DualL1MesiCluster.sv) · [Directory Context](../../rtl/directory/DirectoryMshrBank.sv) · [Refill MSHR](../../rtl/bus/axi/MemoryRefillMshrBank.sv) · [共享行引擎](../../rtl/coherence/SharedLineEngine.sv)

## SPEC-IO · 接口与时序契约

| 边界 | 约定 |
| --- | --- |
| 规范 Soft IP Top (V1.4) | [`NutShellCacheIpTop`](../../rtl/top/NutShellCacheIpTop.sv) 为唯一对外扁平化集成顶层；`clk` 单时钟、`rst_n` 同步低有效复位（内部反相为高有效 `reset`），暴露 `fatal_error`、`protocol_error`、`error_status[7:0]`。 |
| CPU | 双核独立 ready/valid 请求与响应（`cpu0_*` / `cpu1_*`），32 位地址、64 位数据、8 位写掩码。缓存响应回传完整请求地址、操作方向、事务 ID 和 64 位数据。地址 [31:3] 选择包含该字节的字，低三位随响应回传。写掩码独立指定目标字内的字节通道。读取返回完整字，缓存 Store 返回写前完整字，写入在响应握手时提交。有效响应在 ready 置位前保持全部字段稳定。Warm L1 Hit 保持 1 周期 accept-to-resp（含请求沿 2 周期）。 |
| Line memory | 整行事务和 ID，成功读返回八拍、拍号和 last；失败读为终止 error/last。写数据八拍加独立状态响应。 |
| AXI4 | AR/R 与 AW/W/B；地址按 64 B 对齐，LEN=7、SIZE=3、BURST=INCR，`ARCACHE/AWCACHE=4'b0011`，`ARQOS/ARREGION/AWQOS/AWREGION=4'b0000`。Adapter 默认每方向四个槽，读按 ID 路由，写遵守 AW/W 顺序与 B 完成。集成写流另受引擎串行约束。 |
| MMIO | 地址 0x3000_0000 至 0x7fff_ffff 绕过缓存，保留地址、64 位数据和字节掩码，size=3。共享路由器一次保留一个 MMIO owner。 |
| APB | 32 位只读 CSR（含 `s_apb_pwdata` 端口以完整对齐 AMBA APB3），偏移 0x00/04/08/0C/10/14/18 对应 hit、miss、Snoop、dirty writeback、错误状态、活跃周期、完成数。写或未映射访问返回 PSLVERR。 |
| 工艺无关 SRAM (V1.4) | [`SramSpWrapper`](../../rtl/sram/SramSpWrapper.sv) 统一单端口同步 SRAM 契约（1 周期同步读、`!en` 保持 `rdata`、字节写掩码、无阵列复位），全子系统 320 KiB 数据存储映射为 10 × `4096×64` 宏（2× L1 `BYTE_WRITE=1` + 8× L2 `BYTE_WRITE=0`）。L1 采用 4 客户端单端口仲裁，L2 采用 Per-Way 仲裁及 `line_wr_written_beats_q` 写后读保护。 |

[规范 Top](../../rtl/top/NutShellCacheIpTop.sv) · [基座顶层](../../rtl/top/CoherentCacheSubsystem.sv) · [AXI 顶层](../../rtl/top/CoherentCacheAxiSubsystem.sv) · [SRAM Wrapper](../../rtl/sram/SramSpWrapper.sv) · [AXI Adapter](../../rtl/bus/axi/LineMemoryAxi4Adapter.sv) · [MMIO 路由](../../rtl/interconnect/CpuMmioRouter.sv) · [APB CSR](../../rtl/bus/apb/CachePerformanceCsr.sv)

## SPEC-REC · 复位、反压、错误与进度

单时钟域，V1.4 对外顶层 `NutShellCacheIpTop` 采用低有效同步复位 `rst_n`（内部核心模块使用高有效 `reset = ~rst_n`）。复位清空有效状态、在途上下文和接口归属（SRAM 数据阵列不复位）。复位后上游与背端进入新事务 epoch，避免把旧响应当成新 ID 的响应。正常已受理事务保持关联且恰好完成一次。共享接口冲突采用准入、仲裁、offer 锁或串行化；部分内部尚未受理的 Snoop offer 允许重选。AXI 有效传输等待 ready 时保持契约。故障监测包括 ID、beat/last、非法响应和背端错误；错误可触发 fail-stop，由复位恢复。

正向进度以最终可接收的端口、最终返回的合法背端响应和有限反压为前提。有界证明与压力测试各自绑定环境与深度。产品范围为双核、单时钟、独立缓存 Soft IP。V1.4 已完成工艺无关 SRAM 抽象及 Lint/CDC/RDC 审计；28nm DC 综合、PrimeTime 多 Corner STA、Formality LEC 与物理 PPA 属于 V1.5/V1.6 阶段工作。 [形式验证边界](../../formal/README.md) · [ASIC 入口](../asic/README.md)
