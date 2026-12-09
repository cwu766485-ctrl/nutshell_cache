> **实施基线说明（2026-12-10）：** 本计划原按 `open_verif_learning` 的 `release/v1.3`（3932487）编写。经项目负责人决定，实际在 `cwu766485-ctrl/nutshell_cache` 的 V1.6 上实施：基线为标签 `v1.6`（509f040），工作分支 `dv/v1.6-concurrency-closure`。计划引用的测试、agent、checker 与 SV 定向用例在 V1.6 中均存在；V1.6 的 RTL 包含 V1.4–V1.6 的改动（同步 SRAM 后端、Soft IP 顶层等），几何与资源（L1 128×4、L2 512×8、4 MSHR、4 Context）与本计划一致。执行进度与证据见 `reports/full_system/concurrency_closure/`。

# NutShell L1/L2 MESI Cache Subsystem
## AI-assisted Coverage-driven Verification — 最终增量测试计划

| 项目 | 说明 |
|---|---|
| 文档版本 | Rev 1.0 · 2026-12-09 · 计划版（未执行） |
| 仓库 | `cwu766485-ctrl/open_verif_learning` |
| 实施基线 | `release/v1.3`，HEAD `3932487065141b0e8356b5d007d3e63027bbc629` |
| 建议路径 | `docs/dv/ai_assisted_concurrency_closure_testplan.md` |
| DUT | `CoherentCacheAxiSubsystem`（双核私有 L1 + 共享 L2/Directory + AXI/MMIO/APB） |
| 验证工具 | Python / **Toffee** / pytest / Picker / Verilator；保留 SystemVerilog TB、SVA 和 SymbiYosys（SBY） |
| 核心策略 | 外部接口约束随机为主、风险驱动交叉覆盖、独立 Checker、可复现 Seed、人工审核 |
| 设计边界 | 不引入外部 AXI WRAP、不增加 MSHR、不改变 Cache Geometry；如发现真实 Bug，单独评审 RTL 修复 |
| 当前状态 | Release Candidate；本计划不是新的 PASS 报告或签核授权 |

> 阅读方式：先完成第 2–4 章的基线审计与基础设施；再按照第 5–10 章六个 Scenario Family 补测；最后执行第 11–15 章覆盖收敛与证据门禁。全文 119 个 R 系列候选测试点（16+23+24+24+10+22）全部保留，另包含 CR01–CR10 扩展、覆盖模型和 Checker 负向自测。一个测试点不是一个独立 pytest Case；已满足的点应复用证据，不重复编写。所有新增测试点初始为待核对，不能从本文直接标记 PASS。

## 1. 目标与范围

本轮不是重新设计 Cache，而是强化已有能力的自然接口验证。双核 MESI 的复杂性来自多个事务在同一时间共享控制和数据资源：L1 主/次 Miss、HUM、Directory Context、L2 Victim、Memory MSHR、Snoop、AXI ID、反压、MMIO/APB 和 Reset。单一功能正确并不意味着它们的组合正确；例如 SWMR 通过也不能证明数据值、事务归属、完成次数或活性正确。

### 1.1 项目已实现与边界

| 子系统 | 本轮验证对象 | 明确不宣称 |
|---|---|---|
| L1 | 32 KiB/core，128 Sets × 4 Ways，64 B/Line；Primary + 受限 Secondary Read Miss；HUM | 任意 Store-under-Miss、任意三笔同核 Miss、通用 Hit-under-Hit 流水线 |
| L2 | 256 KiB，512 Sets × 8 Ways，Inclusive、Write-back、Directory I/S/U | 真实 SRAM Macro/PPA 或物理签核 |
| Directory | 4 个共享 Context；Get/Put/Snoop/Grant/Commit、冲突互锁 | 任意四种事务组合均可并行 |
| Memory | 4 个 64 B Refill MSHR、单 Fill Writer、Cut-through Fill | 每周期四个 Word、四条 Line 同时写入 |
| AXI | 64-bit 数据、8-beat INCR Line Read/Write；ID 跟踪 | 外部 WRAP/FIXED/Narrow/任意单拍、通用 AXI Master |
| 延迟优化 | 内部 Critical-word-first；Primary/Secondary Early Restart | 外部 Memory Critical Word 直接转发 |
| Ordering | 受限旁路准入和 Pending Store Interlock | 完整 CPU RVWMO 合规证明 |

```mermaid
flowchart TD
  C0[Core 0: Primary / HUM / Secondary] --> D[Directory: 4 Contexts]
  C1[Core 1: Primary / HUM / Secondary] --> D
  D <--> L2[Shared L2: Data + Metadata]
  D <--> M[Memory Refill MSHR: 4 x 64B]
  M --> W[Single Fill Writer: 64-bit / beat]
  W --> L2
  M <--> A[AXI4 Memory Adapter: INCR]
  A <--> MEM[Backing Memory Agent]
  MM[MMIO Slave Agent] <--> C0
  MM <--> C1
  APB[APB Master Agent] --> D
```
图为事务资源抽象，非物理信号连线；MMIO/APB 实际连接由顶层 RTL 决定。

## 2. 最新分支审计与证据边界（先读）

### 2.1 最新源码与历史报告不是同一个概念

- 本次读取到的 `release/v1.3` HEAD 是 [`3932487`](https://github.com/cwu766485-ctrl/open_verif_learning/commit/3932487065141b0e8356b5d007d3e63027bbc629)，提交主题 `test(dv): cover AXI wrapper MMIO APB and malformed reads`，2026-12-01 16:22 UTC。
- 该 HEAD 相对冻结报告引用的 `74fed30637aa60077539859aa480db7d0628eee5` ahead 4 commits。比较结果列出的修改涉及 Makefile、SV TB、覆盖率工具和报告，不能把冻结报告直接当成 HEAD 本次执行结果。
- 仓库默认分支 `main` 另有工作区相关修改；本轮采用最新可见的版本化发布分支，而非擅自切换默认分支。实施前执行 `git fetch`、`git rev-parse HEAD` 并重新检查是否有更新。

### 2.2 重要修正：四并发已有集成定向测试源码

[`dv/blocks/coherent_cache_axi_subsystem/tb/include/coverage_directed.svh` L29–79](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/dv/blocks/coherent_cache_axi_subsystem/tb/include/coverage_directed.svh#L29-L79) 中的 `check_parallel_refills_and_reset`：

1. 两个 Core 各发两笔读 Miss，地址不同 Set，先阻止 Memory R 返回。
2. 等待四个 AR 握手，要求 `peak_read_outstanding_q == 4` 且 `returned_r_beat_count_q == 0`。
3. 解除阻塞，检查四个 CPU 响应的地址、数据、Primary/Secondary ID 标志、无重复；要求累计 32 个 R Beats、无 Fatal。
4. 另有两笔 AR Outstanding 时 Reset 以及复位后重新读取的测试。

**结论：四并发不是尚未编写的定向场景。** 上述是已存在的测试与断言证据，本次没有运行它，不能说该 HEAD 已实测 PASS，也不能据此断言四类资源 occupancy 都已被独立证明。下一步应先运行并保存该用例证据，再扩展 Python/Toffee 随机化，新增实际 Context / MSHR 占用和完整生命周期检查。历史 Benchmark v4 双核冷 Miss 峰值 2 不是 RTL 硬上限。

最新提交还已增加 `external_port_cases.svh` 中 MMIO 双核仲裁与反压、APB 只读写/未映射读拒绝、未请求 MMIO Response、Early RLAST、错误 RID 的定向检查。`coverage_directed.svh` 另有 R/B SLVERR 和 Owner-missing retry 检查。复用这些 Case，不把它们列作全新功能缺口。

### 2.3 冻结历史证据（不是 HEAD 的新结果）

来自 `reports/final/final_regression_summary.md` 与 `final_coverage_report.md`，生成于 2026-12-01，冻结 SHA `74fed306...`：

| 指标 | 历史证据 |
|---|---|
| 八个 release regression gates | PASS（该冻结指纹） |
| Full-system functional / required cross | 53/53、35/35；69 checked runs |
| Stress | 280/280 seeds；原报告六个 Campaign |
| Formal / Litmus / Mutation | 9/9、20/20、4/4（各自范围独立） |
| LCOV Line（白盒 + fault 数据集） | 1053/1053 |
| Native Branch（白盒 + fault 数据集） | 632/632 |
| Raw Toggle | 27674/29838 = 92.75%；2164 候选 waiver 尚未审批 |
| Natural-only（独立构建） | LCOV 904/1053；Branch 549/632；Toggle 26791/29838；FSM 12/14，Arc 4/12 |
| FSM-clean（独立构建） | State 14/14、Arc 12/12；仅指工具提取范围 |
| Release gate | OPEN；8 个独立数据集 28092 个零命中记录待处置，不是 28092 个独立 Bug |

不要把不同 top、build flags、metric、源码指纹的分母合并；不要把受控 fault injection 的命中说成自然接口可达。后续需重新生成最新 HEAD 的报告。历史 100% functional/cross 仅针对旧计划定义的 bins，不代表任意随机组合已经穷尽。

### 2.4 现有测试复用索引

| 已有路径（省略 `tests/`） | 现有场景 / 本轮用途 |
|---|---|
| `coherence/test_randomized.py` | 随机 MESI、替换、Dirty Victim、并发；R03/R04 复用 |
| `coherence/test_mlp_ab.py` | pipelined vs blocking、最多两笔 driver outstanding；参考 R01/R02 |
| `coherence/test_mshr_arbitration.py` | MSHR/Context peak >=2、反压、replacement replay；R01/R03 |
| `coherence/test_hit_under_miss.py` | HUM 性能、响应反压；R02 |
| `coherence/test_benchmark_v4.py` | Occupancy histogram、性能对照；R01 |
| `axi/test_axi4_adapter_python.py` | 独立 adapter peak_reads/writes==4、ID ordering、错误、4KiB、Reset；R01/R06 |
| `full_system/test_full_system_random.py` | 合法 full-system seed 流量；通用基础 |
| `full_system/test_mixed_agent_random.py` | CPU/MMIO/APB/AXI mixed；扩展 R05 |
| `full_system/test_resource_aware_random.py` | Same/Distinct L2 Set Snoop × Refill，真实重叠 checker；R03/R04/R05 |
| `full_system/test_hit_under_miss_axi.py` | HUM ID wrap/stall、remote snoop、reset；R02/R06 |
| `full_system/test_randomized_recovery.py` | Reset phase、read error beat、pending directory snoop；扩展 R06 |
| `full_system/test_cross_agent_directed.py` 等 | CR01–CR10 代表性场景；R05 复用 |
| `dv/blocks/coherent_cache_axi_subsystem/tb/include/coverage_directed.svh` | 集成四并发、Owner retry、R/B SLVERR、地址/数据 pattern |
| `dv/blocks/coherent_cache_axi_subsystem/tb/include/external_port_cases.svh` | MMIO/APB 及 malformed R 负向边界 |

旧报告已覆盖 CR01–CR10 代表实例，但随机 breadth 尚需加强。实施时读取每个既有测试及对应 checker/coverage evidence，按以下分类更新 119 个需求：`EXISTING_CHECKED`（有同版本通过证据）、`EXISTING_SOURCE`（有代码但未确认当前结果）、`EXTEND`（增加维度/检查）、`NEW`、`UNREACHABLE_PENDING_REVIEW`。本文件中的“复用”仅代表已找到对应源码或历史证据，不表示当前所有子维度通过。

## 3. 测试策略与随机架构

### 3.1 六个 Scenario Family，而非 119 个独立 Case

| Family | 建议 pytest 入口（可按现有目录重构） | 目标 |
|---|---|---|
| R01 | `test_outstanding_saturation_random.py` | 四并发、资源生命周期、ID、Writer |
| R02 | `test_nonblocking_mix_random.py` | HUM/MUM、ordering、Early Restart |
| R03 | `test_coherence_contention_random.py` | MESI 竞争、Put/Snoop、replay |
| R04 | `test_replacement_refill_random.py` | L1/L2 replacement、writeback、数据保真 |
| R05 | 扩展 `test_mixed_agent_random.py` | 全接口 CR 和高阶交叉 |
| R06 | 扩展 `test_randomized_recovery.py` | 多在途事务 reset/error/recovery |

推荐投入比例：80% 合法约束随机（含场景模板参数化），15% 定向随机/确定边界，5% 负向/白盒补充；这是计划，不是当前测得比例。随机测试仍要有确定性的合法前置状态和目标窗口，不能依赖随机碰撞。R06 的故障激励与合法 traffic 分开统计。

```mermaid
flowchart TD
  P[需求与合法性约束] --> G[Seeded Scenario Generator]
  G --> DR[Toffee Drivers: CPU / AXI / MMIO / APB]
  DR --> DUT[RTL DUT / Verilator]
  DUT --> MON[Passive Monitor + Trace]
  MON --> CK[Independent Reference / Checkers]
  CK --> CV[Checked Functional / Cross Coverage]
  CV --> GAP[Unhit bins and rare events]
  GAP --> G
  CK -->|failure| REP[Freeze seed / replay / minimize]
```

### 3.2 共享地址/流量模型

- 64B Line：`line = addr & ~0x3f`，`word = (addr >> 3) & 7`；L1 Set `(addr >> 6) & 0x7f`，L2 Set `(addr >> 6) & 0x1ff`。
- 不同 Set（饱和主力）、同 L1 Set 不同 L2 Set（步长 `0x2000`）、同 L2 Set（步长 `0x8000`）、同 Line 不同 Word、同 Word 不同 byte mask、真正独立 Line。地址约束应为互斥分类或明确重叠的 coverpoint；确保地址位于合法 cacheable 区域，按接口对齐契约生成。
- 热地址池、共享地址池、Owner 地址池、冲突 Set 池、冷地址池、合法 MMIO 窗口/APB 寄存器池。随机数据使用 full-range 64 bit、全 0/1、walking 1/0、交替、每 Word 唯一 signature；合法 mask 覆盖单 byte、连续/离散 bytes、全 mask，零 mask 按契约处理。
- 建议初始**场景权重**：Resident Hit 25、Cold Read Miss 20、Shared/Owner 20、Same-set replacement 15、Write/Upgrade 15、Cross-agent 5（不是实测 hit rate，也不是相互独立的操作概率）。
- 每轮：生成 prelude → 确认状态/资源 → 发并发 traffic → 检查实际 overlap → drain/检查 → 复用资源。不是每轮 reset；有意保留跨轮长期状态和 ID 回绕。故障 epoch 单独管理。
- 不要求所有组合可达：按准入逻辑验证 ALLOW 或 BLOCK。一个请求在 CPU 被阻塞，不能为下游 MSHR Full 分支记 coverage。真正不可达需证据及人工 disposition，而不是随机未命中即 waiver。

### 3.3 随机参数起始范围

| 参数 | 初始建议 | 注意 |
|---|---|---|
| Core / source / owner | 0,1；交换方向 | 两个方向均覆盖 |
| 每核目标 Read Miss | 1–2 | 实际握手计数，不强迫非法 3 Miss |
| Request gap | 0–8 cycles | 允许不同 core 同周期；单端口遵循握手 |
| Memory first beat latency | 2–100 cycles | 为饱和设置可控 response hold |
| AR/AW/W stall | 0–30 cycles | Valid payload 不变 |
| R beat gap | 0–10 cycles | 同 ID 保序；不同 ID 合法交错 |
| B delay / CPU response stall | 0–30 cycles | 需要有限、公平释放，禁止测试自身永久死锁 |
| Critical word | 0–7 | 内部 stream，不是外部 WRAP |
| Reorder / interleave | 1–4 active IDs | 按 AXI ordering contract |
| Address/data/mask | 上述 pools | prelude 与数据期望由独立 model 维护 |
| Epoch reset/error | 单独覆盖计划 | 确认真实事件后注入 |

## 4. 基础设施：先做再扩大 Seed

### 4.1 CPU Agent 多 outstanding

检查 `dv/agents/coherent_cpu_agent.py` 的 `access_pair()` / `access()` 和 `tests/coherence/test_mlp_ab.py` 的 pipelined driver；复用最新 SV 四并发 stimulus 的逻辑。避免由多个 coroutine 同时驱动同一个 CPU port。

建议新增/扩展一个 per-core scheduler：offer queue、valid/ready acceptance、pending response map、独立 response-ready 调度、内部 miss 生命周期观察。接受请求与 CPU 完成分开记录；CPU Early Response 后内部 miss 未退休，所以软件 pending count 不能代替真实 L1 miss occupancy。禁止通过人工修改 DUT 内部状态来造正常 traffic。

```python
# 教学伪代码，非仓库 API；根据实际 driver/monitor 接口实现。
for cycle in sim_cycles:
    drive_each_core_one_offer_if_port_available()
    drive_axi_legal_responses_and_backpressure()
    drive_mmio_apb_if_selected()
    await clock_edge()
    for req in observed_cpu_accepts():
        tracker.accept(req, epoch)
    for evt in observed_internal_events():
        lifecycle.observe(evt)
    for rsp in observed_cpu_response_handshakes():
        scoreboard.check_and_retire(rsp, epoch)
    coverage.sample_only_checked_events()
```

匹配 key 必须依据实际接口能观察到的 ID。若请求侧未暴露 Txn ID，先由唯一 request sequence 或明确的 address/op contract 与分配监控关联；禁止用 DUT 返回的 payload 自己生成 expected，也不能假设 response FIFO。并发同地址时按定义好的接受/完成/可见顺序匹配，不可凭地址猜测。

### 4.2 AXI/Monitor/Checker 复用

`dv/agents/axi4_backing_memory_agent.py` 已提供 latency、AR/AW/W stall、reorder window、`force_next_reads_out_of_order()` 等基础，优先扩展已有 agent。检查每个需要的 monitor event 是否已存在：CPU accept/response、L1 primary/secondary allocate/commit、HUM capture、Directory accept/release、owner snoop/response、MSHR alloc/beat/fill/done/free、AXI AR/R/AW/W/B、MMIO/APB、reset epoch。新增 monitor 必须被动，不改变 DUT 时序行为。若某事件不可见，使用独立可验证等价事件或增加只读观察信号；不能凭 stimulus 推断覆盖。

### 4.3 共用 Case contract

每个 Case 必须记录：`family, scenario_id, seed, config, commit SHA, source fingerprint, build scope, expected/observed event IDs, checker results, first/last cycles, coverage delta, operation trace, replay command`。每个 episode 设置有依据的 timeout；失败保存首个错误及相关事务历史。每个 legal seed 结束后 drain 所有未完成事务，检查 scoreboard、context、MSHR、AXI pending 无泄漏；不清空尚未消费的 response 来假装通过。

## 5. R01 — Outstanding Saturation & Resource Lifecycle（P0）

目标：复用现有 SV 定向四并发，再证明 Toffee 随机环境中的资源占用、ID 路由、资源回收和持续进展。每轮从四个不同 L1/L2 Set 的冷地址开始（例如 `0x1000/0x1040/0x1080/0x10c0`，各核两笔），通过 hold R 保持四笔已接受 AR；观察事件后解除 hold。不要无限等待四并发；若不能达到，记录第一个阻塞资源，判定环境问题、RTL 合法限制或真实缺陷。随机化 core 顺序、地址、word offset、AR/R gaps、返回顺序、CPU ready、批次间隔；混入同 Set 负例和连续复用。至少一组可重复的确定性四并发锚点，后续各轮随机。

| ID | 覆盖目标 / 激励 | PASS 条件（需要真实观察） |
|---|---|---|
| R01.01 | 每核 Primary cold Load | Primary allocate、对应数据和完成正确 |
| R01.02 | 每核 Secondary cold Load | 在合法窗口接受第二笔，独立 ID/way/response |
| R01.03 | 双核各两笔读 Miss | 同时四个 L1 内部 miss 活动；非仅四笔曾经发出 |
| R01.04 | Directory Occupancy 4 | 四个 active contexts、key 独立，无覆盖 |
| R01.05 | Refill MSHR Occupancy 4 | 四个有效 line buffers、context 关联正确 |
| R01.06 | AXI AR Outstanding 4 | 4 个 AR handshake 未收到终止 RLAST；四条地址、32 beats、四个 CPU 正确响应 |
| R01.07 | MSHR full 后新 alloc 请求 | 在真正到达该层时拒绝/等待，无覆盖；若 CPU 先阻塞，另用模块接口证明 |
| R01.08 | Context full 后新 req | 无空闲槽不得分配；解除阻塞后进展；同上区分前端阻塞 |
| R01.09 | Context release + reuse | 新事务不匹配旧 commit；正确处理同周期 alloc/free（若可达） |
| R01.10 | MSHR release + reuse | 新地址/数据/计数覆盖初始化正确，不混入旧 buffer |
| R01.11 | 不同 RID 交错 R beats | 每 ID 内顺序正确，不同 ID 数据 demux 正确 |
| R01.12 | 后发 read 先完成 | AXI completion 与 CPU/Directory completion 各自正确匹配；不要求非法 CPU 顺序 |
| R01.13 | 多 ready MSHR 竞争单 Writer | 选中的 line/way/word 正确；不串写或跳写 |
| R01.14 | Writer 已选 line 但下一 beat 未到 | 不读未到达 Word；等待或按 RTL 合法策略进展 |
| R01.15 | 长 AR/R/CPU stall 后释放 | payload stable、无丢失、有限等待后 drain |
| R01.16 | 连续饱和→释放→再饱和 | 多轮最终所有资源归零，无泄漏或 ID alias |

**组合场景 S01:** 4 cold misses + 4 AR held + R channel interleave + randomized CPU response stalls + third request attempt + repeated allocation after drain。一次覆盖 R01.01–16 中实际出现的多个点。第三请求必须合法保持 valid/payload，不能在尚未握手时换地址；不能因为发了第五笔 offer 就认定下游拒绝。

**观测指标：**分别输出 `l1_miss_active[core]`、`dir_active_count`、`mem_mshr_active_count`、`axi_ar_outstanding_count` 的峰值、直方图和同周期 joint occupancy；CPU accepted-not-responded 与内部 miss active 分开。四个峰值即使都等于 4，也不能自动宣称四层同周期全满；需要单独 joint bin 与事件轨迹证明。统计 AXI accepted AR 与合法 RLAST，Reset 时按 epoch 清理。

**交叉：**L1 occupancy × directory occupancy；directory × memory MSHR；MSHR × AXI outstanding；MSHR × interleaving/reorder；MSHR × CPU response stall；writer busy × next beat absent；slot reuse × completion。当前单 Writer 不允许每周期同时填四条 Line，合法反压下最大一个 64-bit beat/周期，吞吐量不能等同于 MSHR 数量。

## 6. R02 — Non-blocking Mix & Ordering（P0）

核心：先暖缓存若干 resident lines，再启动 long-latency Primary Read Miss；在 SEND_REQ/WAIT_GRANT 许可窗口随机注入 hit 或第二 miss，切换同 Line、同 Set、不同 Set、目标 set 满/有 invalid way、pending store、Snoop 等条件。正常 hit 后再发 miss 也做对照。用合法外部请求形成状态，不通过 force 强行造 HUM。对被禁止的路径检查不发生错误接受，而不是把阻塞视为功能缺失。

| ID | 覆盖目标 / 激励 | PASS 条件 |
|---|---|---|
| R02.01 | 连续 resident Hits | 正常串行响应、地址数据一致 |
| R02.02 | Hit 后紧接 Miss | 正常请求接口顺序，不强求专用 Miss-under-Hit |
| R02.03 | Primary Read Miss + 独立 Hit | 真正 HUM accept，Hit 可先响应 |
| R02.04 | 同一 Miss 期间连续 3/多次 Hit | 同一 response buffer 反复消费/复用，无丢失 |
| R02.05 | HUM response stall | valid/data/addr/id 稳定至 handshake |
| R02.06 | HUM 同周期消费旧响应+接受新 Hit | 两笔事务皆正确，若不可达记录原因 |
| R02.07 | Primary Read Miss + Secondary Read Miss | 不同 L1 Set、free way；两路径正确 |
| R02.08 | 同核两笔 Miss + 第三 Miss offer | 不分配第三条 miss 路径；待资源释放正确处理 |
| R02.09 | Secondary busy + 新 resident Hit | 禁止 HUM bypass；不得错误读回 |
| R02.10 | Pending Write Miss + Read Hit | 禁止该旁路，等待安全条件 |
| R02.11 | Pending Upgrade + 后续 Load | 顺序按 LSU 契约，不能错误超越 |
| R02.12 | Store A 后 Load A（含 mask） | 读取最新可见 byte，不返回旧数据 |
| R02.13 | 不同 Line、相同 L1 Set 的 HUM | 其他条件满足时合法 bypass，不干扰待分配 way |
| R02.14 | 与 Primary 同 Line 的后续请求 | 不走非法 HUM；若 lookup hit 条件本身不可达，记录互斥证据 |
| R02.15 | Secondary Miss 同 L1 Set | 不接受到 Secondary；正常后续路径完成 |
| R02.16 | Secondary 目标 Set 满 | 不允许该路径非法 replacement；正常重试 |
| R02.17 | HUM 与新/活动 Snoop 竞争 | 准入/仲裁正确、无旧值 |
| R02.18 | 长 Miss 期间多次 Hit 使 Txn ID 回绕 | 活动 ID 无歧义，response 匹配、无重复 |
| R02.19 | Primary Early Restart（W0–W7） | 所需 word 有效且权限成立后可提前响应 |
| R02.20 | Secondary Early Restart（W0–W7） | 对应 secondary data/id 正确，不错路由 |
| R02.21 | Early Response 后继续剩余 Refill | 完整八 Word、无第二次 CPU response |
| R02.22 | Early Response 后新请求 | 按内部资源/阶段正确接受或阻塞；不视为必然 idle |
| R02.23 | CPU 已响应但 Grant Commit 未完成 | Context/txn 安全保持至正确 commit；不提前释放 |

**组合 S02-A：**暖 resident lines → long miss → 多 HUM hit（随机 ready）→ drain；随机选择旧 miss 仍未完成的 ID wrap 压力。**S02-B：**primary miss → second miss → 第三 miss/hit offer → 按不同顺序完成；包含 same-set/full-way 负例。**S02-C：**store/upgrade 与 load race；**S02-D：**L2 hit/owner/memory refill 路径上随机 critical word、grant stream gap、CPU response stall。各模板在一个 Case 内按权重组合。

内部 CWF 顺序按 `word_index = (start_word + beat_count) % 8`；最后一拍由传输次数定义，不是固定 Word7。外部 Memory 仍为 INCR。分开记录 critical word capture、CPU response handshake、last data beat、metadata commit、grant commit、Context release；Early Restart 的证据是实际响应先于整行/commit 的相应事件（受 CPU ready 影响）。不要求每一轮都提前响应，但应有无阻塞证明及反压条件的稳定性检查。

## 7. R03 — MESI / Directory Contention（P0）

前置通过真实 Load/Store 建立 I/I、E/I、M/I、S/I、S/S 及镜像；monitor 确认稳定状态后，用合法 CPU 请求和 set pressure 产生 Get/Upgrade/Put/Snoop，而不是由 CPU agent 直接发送内部 opcode。通过随机相对时序（例如 0–16 cycles）以及 backpressure 控制竞争窗口。正确性模型允许符合接口契约的多种合法仲裁顺序；不以请求发出先后机械预测并发写结果。

| ID | 覆盖目标 / 激励 | PASS 条件 |
|---|---|---|
| R03.01 | I/I 双核同时 Load 同 Line | 正确共享/独占授予与转换；两次读取正确 |
| R03.02 | 双核同时 Store 同 Line | 独占授权互斥，最终值符合可观察顺序 |
| R03.03 | S/S 双核同时 Upgrade | 不双 M；冲突后合法恢复 |
| R03.04 | E→M Silent Store × remote GetS | 无旧数据、最终合法 S/E/M 组合 |
| R03.05 | E→M Silent Store × remote GetM | 唯一写权限，交接最新数据 |
| R03.06 | M owner × remote GetS | M→S、正确 owner data recovery |
| R03.07 | M owner × remote GetM | 旧 owner I、新 owner M，最新 data |
| R03.08 | Owner Transfer 后反向 Transfer | 归属/数据随事务正确迁移 |
| R03.09 | 多次 ownership ping-pong | 无资源泄漏、数据值正确、进展 |
| R03.10 | 单 Sharer Upgrade | 合法授予，不误失效自己 |
| R03.11 | 双 Sharer 权限竞争 | target mask/ack/commit 正确 |
| R03.12 | PutS × GetS | clean release race 不丢 sharer |
| R03.13 | PutE × GetM | clean owner release/获取正确 |
| R03.14 | PutM × GetS | dirty data 保留、无错误 memory fetch |
| R03.15 | PutM × GetM | dirty owner 转移后数据正确 |
| R03.16 | PutM 与 Owner-data Snoop 历史死锁 | 复现合法重叠，解除有限 stall 后全部 drain；保留固定 replay |
| R03.17 | 同 Line 的活动 Context 冲突 | 正确互锁，不破坏权限 |
| R03.18 | 不同 Line、同 L2 Set 竞争 | 按当前 set interlock/例外准入 |
| R03.19 | Clean Put + L2 Hit 准入例外 | 指定条件可达时允许；其他条件不满足时正确 block |
| R03.20 | Different-set Snoop × Refill | 真实时间重叠且数据/权限正确 |
| R03.21 | False Sharing：同 Line 不同 Word | 两核不同 Word 修改均保存，ownership 反复迁移 |
| R03.22 | 同 Word 不同 Byte Mask 写 | byte merge 正确、未写 byte 保留 |
| R03.23 | Grant Commit Stall × 新权限请求 | 不提前释放；合法等待与继续 |
| R03.24 | Snoop Miss / owner missing / replay | 按 RTL 合法 recovery/ACK retry 路径取得权威 L2 数据 |

**组合 S03：**随机选择 owner core、state、peer opcode，先建立 owner/shared，再由 conflict set pressure 触发 Put，同期 peer 访问；加入 snoop/response stall 和 independent refill。该模板可覆盖 PutS/E/M × GetS/GetM、死锁/retry、权限及数据一致性多个点。历史 owner-retry 定向源码已有，复用其观测条件。

**Cross：**initial MESI pair × request type × source direction × address relation × stall; Put kind × owner snoop × transfer stage; grant/commit phase × conflicting request; same-set clean put × lookup hit。状态检查在稳定边界采样，暂态必须根据协议 pending targets/ownership 契约判断，不能要求所有瞬间均符合稳态 metadata 关系。SWMR、inclusion、owner/sharer、data integrity 和 forward progress 均独立检查。

## 8. R04 — Replacement / Writeback / Refill（P0）

L1 4 ways：同 Set 访问至少 5 条有效不同 line；L2 8 ways：至少 9 条同 Set line。采用 `0x2000` 或 `0x8000` stride；用真实合法访问和 monitor 观察 victim，不能只用访问次数推断必然驱逐。预先给全部 8 Words 设置独特数据，再用不同 byte mask 更新。强制产生 clean、dirty、live-owner、shared victim 等类别；随机混合另一 core 访问、AXI stalls、MMIO/APB。必要时 drain/重新访问所有目标地址验证完整 line。

| ID | 覆盖目标 / 激励 | PASS 条件 |
|---|---|---|
| R04.01 | L1 存在 invalid way | 优先空位而非无谓驱逐 |
| R04.02 | L1 RR pointer 多轮分配 | 指针按实际策略更新并回绕 |
| R04.03 | L2 RR pointer 多轮分配 | 8-way 指针回绕，符合策略 |
| R04.04 | 不同 Set replacement | 指针独立，互不污染 |
| R04.05 | L1 S victim | PutS / metadata 合法，无脏写回 |
| R04.06 | L1 E victim | PutE / clean owner 释放正确 |
| R04.07 | L1 M victim | PutM 全 64B 数据正确写入 L2 |
| R04.08 | Clean L2 victim 无 live owner | 正确驱逐，不无故 writeback |
| R04.09 | Dirty L2 victim | AW/W/B 完整且更新 backing memory |
| R04.10 | DIR_S victim | Back invalidate 所有相关 sharers |
| R04.11 | DIR_U victim | 回收 owner 最新数据，旧副本失效 |
| R04.12 | L2 dirty=0 + L1 owner M | 不将旧 L2 数据直接丢弃或写回为最新 |
| R04.13 | L2 dirty=1 + L1 owner E | 正确处理独立两级 dirty 责任 |
| R04.14 | L1/L2 replacement overlap | victim 保留/更新正确，无资源死锁 |
| R04.15 | Dirty L1 PutM × memory refill | 写端口仲裁、data preservation |
| R04.16 | L2 writeback × other AXI read | AR/R 与 AW/W/B 关联正确，无数据串线 |
| R04.17 | Fill Writer × PutM port conflict | 独占端口合法，无 write collision |
| R04.18 | Owner-data stream × grant stream | 路由、beat、last 与仲裁正确 |
| R04.19 | 同 Set 长时间压力 | 不产生重复有效 tag、错误 victim 或饥饿（公平前提） |
| R04.20 | Replacement × same-line Snoop replay | 重放不重复完成或丢失 dirty data |
| R04.21 | AW/W/B 分阶段反压 | payload 稳定、W global order、B ID 正确 |
| R04.22 | 多次修改→L1 PutM→L2 eviction | 最终 backing memory 最新数据，非仅 CPU readback |
| R04.23 | 4 KiB 边界附近 INCR | 最后合法 line `...FC0` 与下一页 `...000` 各自 8 beats；任何单个 AXI burst 不跨 4KiB（修正此前“跨近边界”措辞） |
| R04.24 | Refill 后全 Word/Byte readback | 每个 word signature、所有 mask merge 正确 |

**组合 S04：**Store A（8 Words 随机）→ 同 L1 Set pressure → 观察 PutM → 同 L2 Set pressure → 观察 dirty writeback，另一 core 并发 cold read 和 owner snoop，AXI AW/W/B/R 独立限速；最后直接 backing memory 与 CPU 读回双重检查。一个 Seed 执行多组，覆盖 dirty/clean、owner/sharer 和全部 way。

**Cross：**victim state × L2 dirty × owner presence × snoop; replacement level × writeback phase × refill; victim way × pointer wrap; AXI read outstanding × writeback phase; mask × owner migration × final memory check。不得期待 write-back cache 在所有普通 Store 后立即更新 DDR；只有合法回收/写回完成后核对对应 memory。

## 9. R05 — Cross-agent Chaos（P1，高风险交叉 P0）

复用 `test_mixed_agent_random.py` 和现有 CR checked-cross 基础设施；不是重建四套 Agent。CPU 双核、AXI backing memory、MMIO slave、APB master 分别调度。MMIO request/response 与 AXI memory access 属于不同路径；APB 寄存器访问按实际 map、读写属性、setup/access 契约生成。确保同一 core 的 CPU port 只由一个 scheduler 驱动。若 MMIO 必须占用 CPU port，不能假设四个 CPU Miss 活动时一定能新接受 MMIO，先判定合法性；APB 独立端口可以在合法条件下并发。

### 9.1 CR01–CR10 随机 breadth（已存在代表性证据，扩展而非重做）

| CR | 已有主题 | 本轮随机扩展 / 必须相关事件 |
|---|---|---|
| CR01 | Owner transfer × refill × APB | 双向 owner、W0–W7、占用深度、实际三个窗口重叠 |
| CR02 | Shared upgrade × MMIO pending | MMIO req/resp stall、upgrade source、snoop/ack |
| CR03 | Dirty L1 victim × AXI writeback stall | AW/W/B 各阶段、不同 data/mask、真实 PutM→victim chain |
| CR04 | Dirty L2 victim × Snoop × APB | M/E/S owner/sharer、dirty 状态、APB 操作类型 |
| CR05 | Same-set Directory conflict × AXI stall | set relation、active contexts、阻塞/释放顺序 |
| CR06 | Dual cold miss × OoO AXI R × APB | 2/3/4 outstanding（合法可达）、RID interleave、APB 时序 |
| CR07 | HUM × remote snoop | 不同 Line、HUM response stall、owner 状态、两个方向 |
| CR08 | Reset × Directory/Snoop pending | 多活动事务，按 reset contract 确认取消和恢复 |
| CR09 | AXI error × fail-stop × reset | R/B error、ID、beat、occupancy、恢复契约 |
| CR10 | Ownership ping-pong × MMIO/APB | 多次转移、随机 byte mask、跨接口竞争 |

### 9.2 新增高阶 Cross 候选（所有均需可达性分类）

| ID | 覆盖目标 | 观察与通过标准 |
|---|---|---|
| R05.01 | 4 active Context × APB | 同时 active + APB handshake；寄存器语义正确 |
| R05.02 | 4 MSHR × MMIO pending | 若可达真实 overlap；否则证明 CPU/MMIO 准入阻塞而非造假 |
| R05.03 | Secondary Miss × remote Snoop × AXI stall | 各真实窗口，正常进展与数据 |
| R05.04 | HUM × CPU response stall × remote owner transfer | response stable、owner 数据正确 |
| R05.05 | Dirty victim × AXI interleave × APB | victim/writeback + R interleave + APB 相关事件 |
| R05.06 | Owner transfer × refill × MMIO | 同一窗口的三类事务及正确归属 |
| R05.07 | Same-set interlock × Context reuse | 阻塞、旧 context free、新 context 分配的真实链 |
| R05.08 | Early Restart × APB × CPU response stall | early capture/handshake 语义、APB read/write contract |
| R05.09 | Txn ID reuse × AXI response reorder | 仅合法 ID 复用、旧响应不误配 |
| R05.10 | Writeback × Refill × Snoop × APB | 高风险四阶，实际 overlap + 独立 checks |

另加基础接口覆盖维度：双核 MMIO 争用及响应 backpressure、读写/mask/合法地址分类、MMIO 不产生 backing AXI 请求（排除同期无关事务）；APB 只读写、未映射 read/合法 read、reset/status 语义；最新 `external_port_cases.svh` 已有定向源码，随机化方向/延迟/并发背景。对于非法/unsolicited response 进入 R06，不能混为合法 traffic。

**组合 S05：**随机选择 CR 模板 → 建立 prelude → start CPU traffic → 在 monitor 目标窗口启动 APB/MMIO 或调节 AXI stall → 确认时间 overlap → 全部 checker 通过 → 记录实际 cross evidence。不要在所有 CPU 操作完成后才访问 APB 并记作并发。判定事件关联要用地址、source、txn id/context、epoch 和起止周期，不能仅靠全局两个事件曾经出现。

## 10. R06 — Error / Reset / Recovery（P1；数据完整性 P0）

沿用 `test_randomized_recovery.py` 与已有 SV/AXI 负向案例。分三类：A 合法 reset 取消、B 合法 AXI error responses（SLVERR/DECERR 依接口契约）、C 非法协议 fault injection（malformed ID/LAST 等）。每个 seed 可含多个独立 epoch，注入前确认实际目标事件；恢复时同步 reset DUT/driver/model 的行为必须遵守项目 contract。不得假设 reset 保存尚未写回的 dirty cache data；以已提交 backing memory 和 reset contract 构造 expected。对已成功 Early Response，后续错误不能要求“从未响应”；应明确允许的 fail-stop/取消及已返回事务的语义。

| ID | 覆盖目标 / 激励 | PASS 条件 |
|---|---|---|
| R06.01 | 1 Miss 活动时 Reset | 按 reset contract 清理及重新访问 |
| R06.02 | 2 Miss 活动时 Reset | 两笔事务取消/保留规则正确 |
| R06.03 | 3/4 Miss 活动时 Reset | 实际多占用后注入，所有受影响 tracker 清理 |
| R06.04 | 部分 R beats received 时 Reset | 不将部分 line 当有效数据 |
| R06.05 | Fill Writer busy 时 Reset | writer/slot/metadata 清理，无旧 fill 泄漏 |
| R06.06 | Secondary FSM active 时 Reset | 取消与重新分配正确 |
| R06.07 | HUM response stalled 时 Reset | 旧响应不逃逸到新 epoch |
| R06.08 | Early Response 已完成、commit pending 时 Reset | 不重复响应；内部事务按契约终止 |
| R06.09 | Snoop pending 时 Reset | snoop/ack/target state 恢复正确 |
| R06.10 | PutM / writeback 中 Reset | 按已接受写入与 reset 契约恢复，不擅自承诺 dirty 保留 |
| R06.11 | MMIO/APB active 时 Reset | outstanding/status/response 清理按契约 |
| R06.12 | RRESP Error 在 beat 0–7 | 实际错误握手、正确分类、fail-stop/response 行为 |
| R06.13 | 多 read outstanding，其中一笔错误 | 错误归属、其他在途按契约处理，不错误 success |
| R06.14 | BRESP Error | 实际 B error、writeback 失败处理与 reset recovery |
| R06.15 | Early RLAST（非法） | 已有定向源码；随机 ID/beat/occupancy，错误检测 |
| R06.16 | Missing/late RLAST（非法） | 第八拍 last 缺失/额外拍可被检查；无无限成功；纯无响应仅由 timeout/契约判断 |
| R06.17 | Unknown/illegal RID/BID（非法） | 区分尚未发出的 ID 和合法 reordered ID；错误归属，无伪成功 |
| R06.18 | Fatal 后新事务 offer | 按 fail-stop 契约阻止新请求 |
| R06.19 | Fatal 时其他在途 AXI | 观察 drain/stall/cancel 规则，不强求未定义行为 |
| R06.20 | Reset 后原 Txn ID 复用 | 新 epoch 唯一匹配，不接收旧响应 |
| R06.21 | Reset 后 MSHR slot 复用 | address/data/status 全新初始化 |
| R06.22 | Reset 后正常读写/MESI 回归 | 多地址、多核数据正确，无残留 fatal |

**组合 S06：**R01/R02/R03/R04/R05 合法模板作为 prelude，随机 target phase + fault kind（每 epoch 一种主故障以便定位）；监控命中后注入 → 观察 expected fault/取消 → reset → retry/合法验证 → drain。通过 coverage feedback 扩展不同 occupancy、core、beat、error 类型组合。复用最新 Early RLAST / wrong RID / unsolicited MMIO 定向源码，并为 B ID、late/missing LAST、不同 occupancy 做差异审计。

注意环境故障注入与 DUT 错误必须分离计数。负向 Case 的 PASS 表示检测并恢复符合契约，而非“所有 error=0”。合法 Case 才要求非预期 protocol/fatal/data error=0。

## 11. Coverage Model、Checker 与可审计证据

### 11.1 覆盖组（复用原有 53 Functional / 35 Cross，按差异追加）

| Group | Bins / 分类 | 采样条件 |
|---|---|---|
| CG01 CPU | core × read/write × hit/miss | accept 与正确 response 或契约取消 |
| CG02 L1 concurrency | primary/HUM/secondary/blocked × pending read/write | 实际准入或观察到的阻塞原因 |
| CG03 Address relation | same word, same line, same L1 set, same L2 set, independent | 关联两笔活动请求，明确重叠分类 |
| CG04 MESI | initial/final state × Get/Put/Upgrade/Snoop/Grant | 稳态/暂态分别建模，commit 后 checker |
| CG05 Directory | DIR_I/S/U × owner × sharer mask × dirty | checked metadata / permission commit |
| CG06 Context | 0–4 occupancy × alloc/free/reuse × conflict | 真实有效位与匹配事件 |
| CG07 Refill MSHR | 0–4 occupancy × receive/fill/done/free | 每 entry 生命周期，接收和填充独立记录 |
| CG08 AXI | AR/R/AW/W/B × ID/order/stall/outstanding | 合法握手与协议 checker；错误独立 |
| CG09 Early Restart | primary/secondary × W0–W7 × source path × ready | 捕获、响应、最后 beat、commit 事件 |
| CG10 Victim | L1/L2 × invalid/clean/dirty × owner/sharer | 真实 replacement，数据和权限检查 |
| CG11 Transaction ID | core × txn id × wrap/reuse × completion | 独立 key tracker，ID 活动唯一性 |
| CG12 Data | 64-bit patterns × byte masks × word index | 独立逐 byte 比较 |
| CG13 Recovery | phase × occupancy × reset/error × epoch | 目标实际出现，错误与恢复 checked |
| CG14 Cross-agent | CPU/MMIO/APB/AXI × overlap | 真实时间窗口、相关事务与 checker |

风险矩阵（P0 优先 / P1 补充；禁止的组合验证 BLOCK，不能要求其自然发生）：

| 机制 | Normal | AXI stall | CPU stall | Snoop | PutM | Reset |
|---|---|---|---|---|---|---|
| 1 Miss + HUM | P0 | P0 | P0 | P0 | P1 | P1 |
| 2 Miss / core | P0 | P0 | P0 | P1 | P1 | P1 |
| 3 Miss / system | P0 | P0 | P1 | P1 | P1 | P1 |
| 4 Miss / system | P0 | P0 | P0 | P0 | P0 | P0 |
| MSHR full | P0 | P0 | P1 | P1 | P1 | P0 |
| Early Restart | P0 | P0 | P0 | P0 | P1 | P0 |

不是所有单元格都必然可达（例如四个 L1 miss 活动时另一笔 PutM 的来源/准入）。把每个 bin 分类为 required legal、required rejection、fault-only、unreachable pending review。必要时拆解为合法子目标，不用完整笛卡尔积充数。

### 11.2 独立 Checker 清单

| Checker | 最低要求 | 建议关联 |
|---|---|---|
| CPU Data Scoreboard | 每个 read 返回正确 word；mask merge；并发可见性契约 | R02–R05 |
| Outstanding Tracker | 每个 accepted request 最终合法响应一次或契约取消 | 所有 |
| MESI / SWMR | 合法状态转换；任一 Line 不存在互斥冲突权限 | R02–R04 |
| Directory | owner/sharers 与 L1 在稳定边界一致，暂态按协议检查 | R03/R04 |
| Inclusion | L1 有效 line 与 L2 条目对应；检查合法暂态例外 | R03/R04 |
| MSHR Lifecycle | alloc/receive/fill/notify/free 独立、无覆盖 | R01/R04/R06 |
| Txn ID | source+txn 匹配、context/AXI ID 正确映射、无早复用 | R01/R02/R03 |
| AXI Protocol | valid/ready 稳定，INCR、LEN=7、SIZE=3、4KiB，ID/LAST/order | R01/R04–R06 |
| Refill Data | 每 line 八个 word，无重复/缺失/错位；内部 CWF 单独计数 | R01/R02/R04 |
| Dirty Data | PutM/owner data/writeback 不丢失最新 byte | R03/R04 |
| Ordering | 同地址 RAW、pending store 互锁与实际 LSU 契约 | R02/R03 |
| Liveness | 公平响应和有限 stall 下最终进展；记录阻塞链 | 所有 |
| Reset | epoch 隔离、取消与重新分配、无旧响应 | R06 |
| Error | 故障真实握手、正确分类、禁止不应成功的事务 | R06 |
| MMIO/APB | owner、地址/mask/响应稳定、寄存器语义、隔离 | R05/R06 |

**Checker 独立性要求：**expected data 来自 reference model / backing memory 初始值与合法写入，而非 DUT 返回值；若无法唯一确定两个并发写入的可见顺序，应由接口契约和独立可观察事件约束允许结果，或先限定不产生歧义的随机场景。不要复制 DUT FSM 作为唯一 reference。协议断言与数据 scoreboard 互补。不要通过放宽 checker 或增加 timeout 掩盖 bug。

### 11.3 MSHR Lifecycle 独立 Tracker（重点）

建议按 slot 保存 `epoch, alloc_seq, line_addr, context_id, axi_id, received_mask/count, written_mask/count, completion_seen, released`。事件序列为 allocate → receive/fill（两者可重叠）→ 完成通知 → free。不同层的完成必须独立；不要把 CPU Early Response 当成 L1/Directory/Memory resource 都释放。

```python
# 伪代码：以下是 checker contract，不是现有接口或现有源码。
on_alloc(slot, addr, ctx, axi_id):
    require(slot_is_free(slot))
    begin_new_generation(slot, addr, ctx, axi_id, epoch)

on_r_handshake(axi_id, data, last):
    slot = lookup_active_read(axi_id, epoch)
    check_expected_data_and_incr_beat(slot, data, last)
    record_received_word(slot)

on_l2_fill(slot, word, data):
    require(word_received(slot, word))  # 同周期 bypass 若合法则按事件语义处理
    require(not_already_written(slot, word))
    check_target_and_data(slot, word, data)
    record_written_word(slot, word)

on_refill_done(slot, ctx):
    require(all_8_words_received_and_written(slot))
    require(ctx_matches_allocation(slot, ctx))
    record_done_once(slot)

on_free(slot):
    require(done_or_contractual_cancel(slot))
    end_generation(slot)
```

验证正常路径下每个 slot 的 alloc/free 对数、每条 line 的 8 R beats 与 8 fill writes、正确 context 路由。Reset/fault 的取消是独立分支，不能要求失败事务拥有完整 8 beats。利用真实事件决定哪些检查必须在同一周期先后处理。禁止内部 force 伪造生命周期。

### 11.4 Checker 自身负向验证

复用现有 mutation / checker injection 基础，增补最小单元测试：交换 RID 或 context、重复 CPU response、丢一个 beat、错 word offset、错误 mask、提前 free、stale epoch、错误 owner、未观察 overlap 就声称 cross hit。每种注入必须由对应独立 checker 报出明确 failure signature；此类故障注入计数不归入正常 DUT bug 数。历史 4/4 mutation 和 9/9 checker 注入有独立范围，本轮不要假定新增 checker 已验证。

### 11.5 Checked evidence 规范

所有新增 bin 的 credit = 实际观测事件 + 正确关联（source/addr/id/context/epoch/time）+ checker PASS。记录 evidence：

```json
{
  "scenario_id": "R01.06",
  "seed": 49152,
  "source_sha": "<git HEAD>",
  "build_scope": "CoherentCacheAxiSubsystem / exact flags",
  "start_cycle": null,
  "end_cycle": null,
  "observed_event_ids": [],
  "checker_results": {},
  "status": "PLANNED"
}
```
上面只是 schema 示例，没有实测数据。若场景未真正发生，报告 `NOT_HIT`，不是 PASS；若 testcase 通过但目标 cross 未命中，要单独报告。故障测试在 expected-error 检查与 post-reset 恢复通过后才 credit。分开报 stimulus count、accepted requests、responses、checked events、cross bins、unique seeds；不要将其相加成事务总数。

## 12. Campaign 规模与覆盖反馈

| Case | Smoke seeds | 初始完整 seeds | 每 seed 建议规模 |
|---|---:|---:|---|
| R01 | 10 | 100 | 100 episodes（初期 20 起） |
| R02 | 10 | 200 | 1000 ops |
| R03 | 10 | 200 | 1000 ops |
| R04 | 10 | 100 | 1000 ops |
| R05 | 10 | 200 | 1000 rounds |
| R06 | 10 | 100 | 10 recovery epochs |
| 合计 | 60 | 900 | 700,000 R02–R05 配置 ops/rounds，10,000 R01 episodes，1,000 R06 epochs；统计单位不同 |

这些是新增/扩展 Campaign 的初始预算，不是硬性签核证明，也不是 900 个独立手写 Case。使用现有 pytest seed 参数化、环境变量与 Makefile 扩展；按实际运行时间调整。Smoke 先验证 driver、checker 和 replay 可用，随后 P0 再全量；每次运行保存所有实际 seed/config 和失败日志。

Coverage-driven closure 流程：

1. 当前 HEAD 完整 baseline regression + 各独立 coverage datasets，生成差异表（不使用旧报告当本轮结果）。
2. 运行 60 seeds smoke，优先确认已有四并发定向、R01 随机饱和及新 tracker 的合法性。
3. 运行 P0 families，并检查每个 required bin 的实际命中与独立 checker。
4. 对稀缺场景提高**对应模板**概率，例如 4 outstanding、owner retry、Early Restart × reset；先用合法 prelude 引导，不靠无约束随机地址碰撞。
5. 保留固定 replay seeds；至少一套独立 seed pool 作为 holdout，避免只对已知 seed 调整环境。
6. 若合法 required bin 长期未命中，定位是 stimulus 不足、driver 限制、monitor 缺失还是设计不可达；给出 wave/RTL/contract 依据。禁止直接删除 bin 或新增 waiver 让报告变绿。
7. 建议风险关键 bins 在多个独立 seeds、两个 core 方向和至少两种时序配置下复现；具体次数由审核认可，不把任意次数阈值当完备证明。
8. 每个 failure 保存完整 trace、精确 commit/tool config、最小复现；减小随机序列时保留合法 prelude 和关键 overlap，重新执行确认相同 failure signature。已成功的固定 regression 不因优化随机权重而删除。

性能证据单独统计：occupancy histogram / joint peak、read latency mean/P95/P99、ops/cycle、AXI beats/cycle、writer stall reason。理想情况下用相同地址、latency、seed 做 blocking vs nonblocking 对照，不能用人工延长 Memory latency 的压力场景直接宣传应用性能。关注单 Writer 的 head-of-line blocking，只作为测量和诊断，不在本轮增加硬件。

## 13. 实施组织、命令与验收交付

建议增量组织（所有新增路径需先检查仓库现有同功能模块）：

```text
 tests/full_system/
   test_outstanding_saturation_random.py     # R01
   test_nonblocking_mix_random.py           # R02
   test_coherence_contention_random.py      # R03
   test_replacement_refill_random.py        # R04
   test_mixed_agent_random.py               # R05: extend
   test_randomized_recovery.py              # R06: extend
 dv/agents/coherent_cpu_agent.py             # per-core outstanding scheduler
 dv/agents/axi4_backing_memory_agent.py      # reuse / extend stalls and reorder
 dv/sequences/                              # scenario templates + address constraints
 dv/checkers/                               # independent lifecycle / txn tracking
 dv/coverage/full_system_coverage_plan.json  # append reviewed bins and mapping
 reports/full_system/concurrency_closure/
   baseline_manifest.json
   requirement_traceability.csv
   occupancy_summary.json
   checked_cross_matrix.csv
   seed_summary.csv
   uncovered_bins.json
   checker_negative_results.json
   replay/                                  # exact commands / trace / wave index
   closure_report.md
 docs/dv/ai_assisted_concurrency_closure_testplan.md
```

### 13.1 现有命令（冻结历史报告中已记录）

```bash
make doctor
make COHERENCE_JOBS=2 coherence_verify
make COHERENCE_JOBS=2 coherence_full_system_verify
make COHERENCE_JOBS=2 coherence_hit_under_miss
make COHERENCE_JOBS=2 coherence_full_system_cross_closure
make COHERENCE_JOBS=2 coherence_full_system_stress
make COHERENCE_JOBS=2 coherence_coverage_audit
make COHERENCE_JOBS=2 coherence_full_system_evidence_gate
make COHERENCE_JOBS=2 coherence_full_system_replay_closure
make COHERENCE_JOBS=2 coherence_release_regression
make COHERENCE_JOBS=2 coherence_release_gate
```

以最新 Makefile 核对实际入口、依赖和生成目录；上面不代表本次已执行。新命令建议 `coherence_concurrency_smoke`、`coherence_concurrency_stress`、`coherence_concurrency_evidence_gate`（待实现，不能把命令当作已经存在）。所有报告保留原始日志与 source fingerprint；同构建同 metric 才能 merge。新增 Python/Toffee random suite 要有自己明确的数据集 provenance，不得把 Python coverage 数值直接灌入 SV/Verilator natural 数据集。

### 13.2 Gates（按顺序验收）

| Gate | 验收标准 |
|---|---|
| G0 Baseline | 固定 HEAD、工具/flags、原测试结果和 raw denominators；审计最新已存在定向用例 |
| G1 Driver + R01 | 实际四 AR 在途定向证据复用；Toffee 每核两笔路径；独立测 L1/Directory/MSHR/AXI occupancy、joint occupancy；达不到预期先定位原因而非硬改 DUT |
| G2 R02–R04 | 合法随机通过、负向准入检查、内部 CWF/early response、dirty/owner/replacement 数据正确；新 checker 负向自测通过 |
| G3 R05–R06 | 高风险跨接口/错误与 reset 场景 checked；expected errors 分开；recovery/epoch/no-leak 满足 contract |
| G4 Coverage closure | 所有新增 required legal/rejection/fault bins 有对应合法证据；不能命中的有明确分类与独立审批；natural/raw/white-box 分开，报告新增/未解决点 |
| G5 Regression & RC | 原八个 regression gate 与新增 gate 全部在固定指纹通过；0 unexpected errors；失败可重现；独立人工 waiver/zero-count disposition 未完成则保持 RC |

交付物必须有：119 个 requirement IDs 的 traceability（含 existing/new/extend/unreachable、test name、checker、bin、seed、evidence path、review status）；现有 CR01–10 扩展映射；各资源峰值与分布；旧/新 coverage 对照；所有失败/replay/修复/waiver 记录；完整回归命令。**不把“0 unexpected errors”或 100% bins 当作证明不存在 bug；不把 component BMC 声称为完整系统无界证明。**

## 14. AI-assisted DV Workflow（项目包装的技术核心）

### 14.1 推荐表述

**AI-assisted, coverage-driven verification of a dual-core MESI cache subsystem using an open-source Python/Toffee + Verilator flow.**

中文：基于开源工具链的 AI 辅助覆盖率驱动验证。AI 参与场景生成、随机约束、testbench 代码、日志诊断、覆盖率反馈和回归脚本；工程师负责规范、合法性边界、独立参考模型与 checker 审核、结果和签核决策。不要说 AI 本身证明 RTL 正确；仿真器、checker、SVA/formal 和可追溯报告才是证据。若没有统计 AI 贡献或实际自动闭环，不写“100% AI 验证”“全自动签核”“几乎全程由 AI 独立完成”。

```mermaid
flowchart LR
  H[Engineer: spec / risk / acceptance] --> AI[AI: scenario / constraints / code]
  AI --> REV[Review diff + checker independence]
  REV --> SIM[Toffee / Verilator / SBY]
  SIM --> E[Wave / logs / coverage / trace]
  E --> A[AI: gap triage / candidate replay]
  A --> H
  H --> G[Independent approval / release gate]
```

### 14.2 分工与可展示的 AI 工程贡献

| 工作 | AI 可以做 | 人/工具必须负责 |
|---|---|---|
| 需求审查 | 从 RTL/spec/旧 tests 提取候选场景、分类重复 | 工程师确认协议与真实实现边界 |
| 场景生成 | constrained sequences、address pools、seed 配置、合法 prelude | 人审查合法性，driver 以真实 handshake 执行 |
| Checker 开发 | 提供独立算法、SVA、negative tests 草案 | 工程师审核独立性；仿真/形式工具实际判定 |
| 执行 | 在具有实际终端权限的 agent 生成/运行命令、解析日志 | 真实工具产生日志；无权限不得伪造执行 |
| Debug | 关联 trace、提出根因、减小失败 seed | 用 RTL/波形和可重放实验验证根因 |
| Coverage closure | 生成 gap 分析、调整权重、候选 waiver 分类 | 独立人审 waiver；保持 raw 数据、分母与 evidence |
| 签核 | 自动整理报告、可追溯矩阵和风险清单 | 人工批准、正式 gate、版本一致性 |

建议保存 `ai_iteration_log.jsonl`（task ID、prompt/constraint 摘要、source SHA、候选 diff、review decision、实际命令、log hash、覆盖变化、人工修改），不存敏感凭证。若要量化 AI 贡献，记录 AI 起草/人工修改/接受的测试数量、可重放执行次数、真实新增 checked bins、真实 bug/replay 数，以及人工审核时间；不凭主观印象填写 AI 占比。重点展示一次真实闭环案例，而不是提示词截图：例如 R01 occupancy 不足→AI 提出 driver bottleneck 假设→修改 driver→同 seed 复跑→独立 occupancy 证据→coverage 增量。

### 14.3 可直接交给 coding agent 的任务说明

```text
You are a DV implementation agent for NutShell release/v1.3.
1. Pin the actual HEAD, inspect RTL, test drivers, existing SV and Python/Toffee cases, coverage plan and report provenance. Read this testplan.
2. For every R01–R06 ID, classify existing checked/source, extend, new or unreachable pending review. Preserve all original requirements and CR01–10.
3. Reuse check_parallel_refills_and_reset and existing AXI/MMIO/APB/fault tests. Do not duplicate their directed functionality merely to increase case count.
4. Extend the CPU scheduler to support legal per-core outstanding requests. Implement passive event correlation and independent lifecycle checkers; validate checkers with negative tests.
5. Implement six parameterized scenario families, randomizing legal address/data/timing/stalls while explicitly targeting high-risk windows. Use external interfaces for legal tests; isolate negative/fault injection.
6. Do not change product RTL, add WRAP, change MSHR depth, or weaken checks to make tests pass. If a real RTL bug appears, report reproduction and propose a separate reviewed fix.
7. Run actual smoke/regressions, preserve seeds/configs/raw logs/trace and exact commands. No fabricated PASS or coverage. Do not claim all four occupancy counters equal 4 without evidence.
8. Update coverage plan and produce checked evidence; classify uncovered points and do not approve waivers yourself. Run existing release regression and report remaining blockers honestly.
```

### 14.4 简历与面试建议（待完成后用真实数字替换）

- Designed an AI-assisted, coverage-driven DV workflow for a dual-core L1/L2 MESI subsystem using Python/Toffee, Picker and Verilator; generated constrained-random scenarios and prioritized coverage gaps with reproducible seeded regressions.
- Built/reused independent data, coherence and transaction-lifecycle checkers to verify HUM/MUM, multi-context directory, MSHR reuse, AXI backpressure and cross-agent interactions.
- Automated evidence correlation, failure replay and coverage closure while retaining human review of unreachable states and waiver decisions.

这些是推荐叙述方向，不是对未完成 R01–R06 的完成声明。已有冻结版本数字可以注明来源和 scope；新增 119 个计划点不能写成 119 个已通过的测试，900 seeds 不能写成已执行，且不应将 AI workflow 等同于原生 SystemVerilog UVM 或完整 CPU verification。

## 15. 执行 Checklist 与资料索引

- [ ] 记录当前 release/v1.3 HEAD，核对最新 frozen report 指纹差异。
- [ ] 对全部 119 项及 CR01–10 做 existing evidence / extend / new / rejection / unreachable 分类。
- [ ] 运行已有集成四并发定向 test，保存 4 AR / 32 beats / 4 responses 的实际结果。
- [ ] 复用/扩展 per-core outstanding driver 和独立生命周期 checker；checker negative tests。
- [ ] 完成 R01、R02、R03、R04 的 smoke 与风险驱动随机。
- [ ] 扩展 R05、R06，确认真实 overlap、reset contract 和错误证据。
- [ ] 执行完整 Campaign，反馈覆盖缺口并复跑 holdout seeds。
- [ ] 输出 traceability、occupancy、checked coverage、replay、所有 raw datasets 和实际回归日志。
- [ ] 原有八个 gate 和新增 gate 均运行；所有剩余风险明示，保持人工 waiver approval。
- [ ] 更新 AI-assisted workflow 证据与项目描述，只使用真正实现和执行的结果。

### 源码和历史报告（仓库内可追溯）

以下相对路径以本次审计的 [release/v1.3 HEAD](https://github.com/cwu766485-ctrl/open_verif_learning/tree/3932487065141b0e8356b5d007d3e63027bbc629) 为定位基础。历史报告内容仍对应它们自身标明的 SHA。

- [最新提交：MMIO/APB 和 malformed read](https://github.com/cwu766485-ctrl/open_verif_learning/commit/3932487065141b0e8356b5d007d3e63027bbc629)
- [集成四并发和 owner retry 源码](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/dv/blocks/coherent_cache_axi_subsystem/tb/include/coverage_directed.svh)
- [外部端口及 malformed read](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/dv/blocks/coherent_cache_axi_subsystem/tb/include/external_port_cases.svh)
- `rtl/cluster/DualL1MesiCluster.sv`、`rtl/directory/DirectoryMshrBank.sv`、`rtl/bus/axi/MemoryRefillMshrBank.sv`、`rtl/bus/axi/LineMemoryAxi4Adapter.sv`、`rtl/top/CoherentCacheSubsystem.sv`：前序课程和测试计划的 RTL 基线；实施时逐项复核具体准入/完成契约。
- [最终冻结回归报告](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/reports/final/final_regression_summary.md)
- [最终冻结覆盖率报告](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/reports/final/final_coverage_report.md)
- [Full-system coverage plan](https://github.com/cwu766485-ctrl/open_verif_learning/blob/3932487065141b0e8356b5d007d3e63027bbc629/dv/coverage/full_system_coverage_plan.json)
- `docs/dv/closure_phase2_1_phase3_execution_2026-11-07.md`、`reports/full_system/stress_campaign_summary.md`、`docs/coherence_benchmark_v4_results_2026-10-29.md`：历史随机 breadth 和性能证据。

**本次工作边界：**文档依据前序完整测试规划和可访问的最新发布分支源码/提交/报告整理；未逐点重新执行 119 项，未生成新仿真日志、未改 RTL 或推送仓库。具体 Checker/API/新增 Makefile 名称为实施建议，需结合本地环境核实。实际执行结果与所有 waiver 审批仍由项目门禁决定。
