# V1.6 开源 DV 覆盖率

开发分支基于 `nutshell_v1.6_asic_lec_power` 的 `aefb461f447a6546a8683b9dc672872ca9223528`。Verilator 使用产品 filelist 中的同步 `SramSpBehavioral` 后端。v1.3.2 的冻结证据见 [发布清单](../release_v1.3.2/manifest.json)。

| 证据 | 内容 |
| --- | --- |
| [覆盖率报告](coverage_report.md) | 历史 126 点按组统计，正式数据集的 Raw 与 Adjusted 口径 |
| [逐点矩阵](coverage_gap_matrix.csv.gz) · [历史点映射](historical_126.csv) | RCP ID、原始计数、源文件及数据 SHA256、逐点状态 |
| [测试与 Checker](testpoint_to_checker.csv) | 各激励的检查义务和通过状态 |
| [回归汇总](regression_summary.md) · [发布清单](release_manifest.json) | 同指纹运行、原始覆盖及回归日志哈希 |
| [待审证据](reachability.md) · [Waiver 清单](waiver_list.csv) | 结构依据、归纳证明与有效的逐点独立审批 |

```sh
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_v16_targeted_coverage
make COHERENCE_JOBS=2 coherence_v16_release_regression
make coherence_v16_coverage_report
make coherence_v16_release_gate
```

AXI 定向测试把合法场景、White-box 计数器边界和故障注入分别采集。历史义务可以引用同一 elaborated top 下经核对的独立 Profile 点。官方 Raw 统计保留原计数，Adjusted 每个点只计一次。各 Profile 的原始 `.dat`、LCOV Lines 和运行日志存于本地 `run/`，与发布清单中的哈希对应。

批准 `PROVEN_UNREACHABLE` 或 `APPROVED_WAIVER` 时，在 [review_decisions.json](review_decisions.json) 的 `decisions` 中以 RCP ID 为键登记。记录包含当前源码指纹、产品源 SHA、数据集指纹、证据路径及 SHA、理由、风险、独立 reviewer 和 approver。归纳、结构等完整证明需有 `proof_ref` 及 `proof_method`，批准例外需有 `approval_ref`。签核要求所有必测点、功能及交叉覆盖和 RTL FSM 检查通过。
