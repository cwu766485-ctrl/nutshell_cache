# V1.6 开源 DV 覆盖率

> **已取代**：本目录是 V1.6 发布前 Round 1/2 的过程证据，其中的 OPEN/待审结论已由 [V1.6 发布包](../release_v1.6/manifest.json)（Tag `v1.6`，release_check PASS）关闭。内容保留原样作为历史记录。

开发分支基于 `nutshell_v1.6_asic_lec_power` 的 `aefb461f447a6546a8683b9dc672872ca9223528`。Verilator 使用产品 filelist 中的同步 `SramSpBehavioral` 后端。v1.3.2 的冻结证据见 [发布清单](../release_v1.3.2/manifest.json)。

| 证据 | 内容 |
| --- | --- |
| [覆盖率报告](coverage_report.md) | 历史 126 点按组统计，正式数据集的 Raw 与 Adjusted 口径 |
| [逐点矩阵](coverage_gap_matrix.csv.gz) · [历史点映射](historical_126.csv) | RCP ID、原始计数、源文件及数据 SHA256、逐点状态 |
| [测试与 Checker](testpoint_to_checker.csv) | 各激励的检查义务和通过状态 |
| [回归汇总](regression_summary.md) · [发布清单](release_manifest.json) | 同指纹运行、原始覆盖及回归日志哈希 |
| [待审证据](reachability.md) · [审查候选](review_candidates.csv) · [Waiver 清单](waiver_list.csv) | 结构依据、归纳证明与有效的逐点独立审批 |
| [功能与交叉诊断矩阵](functional_gap_matrix.csv) · [回归阻塞](rtl_findings.md) | 通过用例的观察点、失败复现与 ASIC 复签依赖 |
| [原始证据包](evidence/coverage-raw.tar.gz) · [证据哈希](evidence/raw_file_hashes.json) | 原始 Verilator、LCOV、仿真日志、功能采样和跟踪记录 |

```sh
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_v16_targeted_coverage
make COHERENCE_JOBS=2 coherence_v16_release_regression
make coherence_v16_coverage_report
make coherence_v16_release_gate
```

AXI 定向测试把合法场景、White-box 计数器边界和故障注入分别采集。历史义务可以引用同一 elaborated top 下经核对的独立 Profile 点。官方 Raw 统计保留原计数，Adjusted 每个点只计一次。各 Profile 的原始 `.dat`、LCOV Lines 和运行日志存于本地 `run/`，与发布清单中的哈希对应。

批准 `PROVEN_UNREACHABLE` 或 `APPROVED_WAIVER` 时，在 [review_decisions.json](review_decisions.json) 的 `decisions` 中以 RCP ID 为键登记。记录包含当前源码指纹、产品源 SHA、数据集指纹、证据路径及 SHA、理由、风险、独立 reviewer 和 approver。归纳、结构等完整证明需有 `proof_ref` 及 `proof_method`，批准例外需有 `approval_ref`。签核要求所有必测点、功能及交叉覆盖和 RTL FSM 检查通过。


## 当前实测与简历引用

以源码指纹 `e70239e6d713078e381083ced20c01f920c51fe3fd33771688924101b60a0374` 复测。15 个定向及种子 Profile 通过，历史 126 个 Toggle 点实测命中 88 个。36 个 LSU 字节地址点已有条件归纳证明，待确认对齐契约。2 个集成 Grant 地址点也已有归纳证明，审批待独立签署。七个代码覆盖数据集已刷新，完整子系统数据集尚未进入同指纹报告。

AXI 子系统 Raw Line 为 1125/1279，Branch 为 694/790，Toggle 为 34692/39116。按独立已检查 Profile 对精确目标点记账后，AXI Adjusted Toggle 为 34778/39116。

全系统功能回归为 62 通过、8 失败、1 跳过。仅查看通过用例，诊断矩阵观察到 53/53 功能点和 32/35 交叉点。完整功能证据 Gate 尚未通过。独立的受控故障 Replay 用例通过。原始失败、检查器修正和剩余阻塞见 [回归发现](rtl_findings.md)。

可引用表述：基于 Verilator、Picker/Toffee 和 Yosys，对 V1.6 同步 SRAM 双核 MESI Cache 开展开源 DV，构建 APB 计数器边界、AXI DECERR、Secondary Miss 脏写回和双核故障恢复场景，实测覆盖 88/126 个历史遗留 Toggle 点，并建立逐点证据与审批映射。
