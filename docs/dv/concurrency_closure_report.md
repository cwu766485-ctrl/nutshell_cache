# V1.6 并发收敛（R01–R06）结案报告

- 基线：v1.6（509f040），分支 `dv/v1.6-concurrency-closure`
- 依据：[ai_assisted_concurrency_closure_testplan.md](ai_assisted_concurrency_closure_testplan.md)
- 追溯矩阵：[concurrency_traceability.csv](concurrency_traceability.csv)（119 个 R 编号 + CR01–CR10）
- 缺陷：[BUG-R05-001](bugs/BUG-R05-001_mmio_response_alias.md)（Fixed，`rtl/interconnect/CpuMmioRouter.sv`）
- 产品 RTL 仅修改 `CpuMmioRouter.sv`（BUG-R05-001），检查未放宽。因 RTL 变化，V1.6 覆盖率与 ASIC sign-off 证据需要在新源码上重做。
- R01–R06 共用 `tests/full_system/concurrency_common.py` 中的 `Scheduler` / `WordModel`。

## 1. 回归结果

| 族 | 测试 | Seeds × Episodes | 结果 |
|---|---|---|---|
| R01 Outstanding 饱和 | `test_outstanding_saturation_random.py` | 100 × 20 | 100 PASS（已改用共享 Scheduler，新增 SWMR 检查 14,952 次） |
| R02 非阻塞混合 | `test_nonblocking_mix_random.py` | 100 × 50 | 100 PASS |
| R03 一致性竞争 | `test_coherence_contention_random.py` | 100 × 40 | 100 PASS |
| R04 替换/回填 | `test_replacement_refill_random.py` | 100 × 12 | 100 PASS（seed 0x5A04–0x5A67） |
| R05 跨 Agent 混沌 | `test_cross_agent_chaos_random.py` | 100 × 20 | 100 PASS；另有 14 个定向用例 PASS（BUG-R05-001 回归 2 个，R05.02 模板 12 个） |
| R06 错误/复位/恢复 | `test_error_reset_recovery_random.py` | 100 × 24 epoch | 100 PASS |

最终回归（2026-12-11，源码 `c372358`，即 BUG-R05-001 修复、单 L1 代码删除和 Makefile 拆分之后）：上表 R01–R06 全部重跑；同时 `coherence_verify`（RTL mutation 4/4）、`coherence_rtl_fsm_gate`（14/14 状态、12/12 转移）、`coherence_full_system_coverage`（108 passed，Required bins 53/53、crosses 35/35）、`coherence_full_system_evidence_gate` 和 `coherence_full_system_stress`（280 seeds）均通过。R06 第一次运行因主机内存不足被内存保护中止（非测试失败），内存恢复后单独重跑 100 seed 通过。

复现：`make coherence_concurrency_r0N R0N_SEED_COUNT=100`，或 `make coherence_concurrency_all`。逐 seed 证据 JSON 输出到 `reports/full_system/concurrency_closure/r0N/`（该目录已被 gitignore，可按需重新生成）。

## 2. 关键证据（100 seed 合计）

**R01**
- 2000/2000 个 episode 都达到联合满载 (cpu0, cpu1, MSHR, ctx, AR) = (2, 2, 4, 4, 4)，满载周期共 101,892。
- 饱和期间第三笔请求始终不被接受（严格断言）。

**R02**
- Hit-under-miss 2287 次，在 Primary 完成前接受的 Secondary Miss 995 次，第三 Miss offer 837 次，双 Miss 同时在途 34,119 周期。
- Early Restart 在 W0–W7 每个 word 各约 500 次。
- 两核 txn_id 0–7 都使用过。

**R03**
- 共 85,212 个请求，SWMR 检查 436,598 次。
- 初始状态 II/EI/IE/MI/IM/SS 各约 650 次；同 word 的 RR/RW/WR/WW 竞争各约 400 次。
- Put 与 Get 真实重叠：PutM×GetM 130 次、PutM×GetS 115 次、PutE×GetM 5 次、PutE×GetS 5 次。
- ping-pong 776 次。

**R04**
- 共 223,508 个请求，SWMR 检查 350,405 次。
- AXI 写回 32,854 次，逐 word 检查写回值 262,832 个，flush 后内存比对 77,592 个 word。
- L1 victim 状态分布：S 14,720 / E 9,384 / M 22,838。
- 带 snoop 失效的 L2 victim：S 12,327 / E 9,568 / M 24,126。

**R05**
- APB 访问 306,729 次。按 AXI 周期统计，APB 与以下事件真实重叠：ctx=4 16,200 次、MSHR=4 11,123 次、refill 138,785 次、写回 47,776 次、snoop 5,689 次、MMIO 81,165 次。
- MMIO 共 19,640 笔，全部数据已检查；其中 19,046 笔发出时同核还有 Cache 请求在途（修复后不再规避）。MMIO 与写回重叠 42,498 周期，与 snoop 重叠 1,498 周期。
- SWMR 检查 241,506 次。
- 定向用例：BUG-R05-001 回归 2 例；R05.02 模板 12 例（见第 4 节）。

**R06**
- 2400 个 epoch 全部恢复。12 种相位各 200 次：1–4 MSHR 在途、partial R、写回、snoop、Put、MMIO、CPU 响应反压、RRESP 错误、BRESP 错误。
- 复位时 ctx 占用的分布：0 有 391 次、1 有 1053 次、2 有 387 次、3 有 345 次、4 有 224 次。
- 复位取消的事务：AXI 读 2549 笔、写 200 笔、CPU 请求 4324 个、MMIO 200 笔。
- 复位后内存回退到旧值的 word 共 12,396 个；每一个都是程序序真实写过的值。

## 3. 追溯统计（119 个 R 编号）

| 状态 | 数量 | 含义 |
|---|---|---|
| COVERED | 56 | 有专门的证据计数器或断言 |
| EXERCISED | 16 | 在有检查的随机流量中出现，没有专门计数 |
| EXISTING | 11 | 由已有测试或定向用例覆盖 |
| PARTIAL | 32 | 只有部分证据，矩阵里写明缺什么 |
| GAP | 3 | R02.16 Secondary 目标 Set 满；R06.08 Early Response 已完成、commit 未完成时复位；R06.16 Missing/late RLAST |
| UNREACHABLE_APPROVED | 1 | R05.02（4 MSHR × MMIO）：定向模板证实当前 RTL 下不可同时出现，owner 于 2026-12-11 批准按结构不可达处理 |

CR01–CR10 都由已有定向用例覆盖（已验证实例），R05/R06 在随机时序上做了扩展。

除 R05.02（owner 已批准）外，没有条目被声明为不可达或豁免。

## 4. 发现与待决事项

1. **BUG-R05-001（RTL 缺陷，Fixed）**
   - 同核 MMIO 在途时，Cache 响应会以 MMIO 地址交付给 CPU。
   - 已在 `CpuMmioRouter.sv` 修复：MMIO 在途时屏蔽同核 cluster 响应；cluster 响应可见时不接纳 MMIO。
   - 回归：`test_r05_mmio_behind_same_core_pending_miss` / `_held_response`；R05 随机激励不再规避同核 MMIO。
2. **R05.02（4 MSHR × MMIO 在途）：结构不可达（已批准）**
   - 定向模板 `test_r05_mmio_under_four_busy_mshrs`：3 种顺序（4 miss 后发 MMIO；本核 2 miss 后发 MMIO 再补对端；本核 1 miss 后发 MMIO 再补对端）× 2 核 × 读/写，共 12 例，全部数据检查通过。
   - 本核有 2 笔 refill 在途时 MMIO 不被接纳（`mmio_candidates` 需要 `cluster_cpu_req_ready`）；MMIO 在途时本核 Cache 请求被阻塞，所以 MMIO 在途期间 MSHR 实测峰值为 3，`cycles_mmio_x_mshr4` 为 0。
   - 这是设计上的准入顺序，不是激励缺口。owner 于 2026-12-11 批准按结构不可达处理；若今后放宽 MMIO 准入条件，需要重新打开该条目。
3. **R04.03 观察（不算缺陷）**
   - 用 32 条 line flush 之后，仍有约 30% 的 line 驻留在 L2（`lines_resident_after_flush` 4825 次）。
   - 说明 L2 替换顺序不是简单轮转。CPU 读回的数据都正确，需要设计方确认替换策略。
4. **R03.12**
   - PutS 与 GetS 的真实时间重叠为 0，只观测到串行情形。
5. **R05.10**
   - 写回、Refill、Snoop 三者同时落在一次 APB 窗口内的次数为 0，只有两两重叠。
6. **DV wrapper 说明**
   - 汇总的 `protocol_error` 包含 `fatal_error` 和 `memory_adapter_error`。R06 在 fail-stop 期间只检查真正的协议子错误。
7. **尚未完成的 testplan 项**
   - 11.4 的 checker 负向测试；
   - L1 内部 Miss occupancy 观测（目前只在 CPU 层计数）；
   - 上表中 PARTIAL 和 GAP 条目的补强。
