# v1.3.2 Verification Report

**v1.3.2 发布判定 PASS**。证据提交 `0fae89a1d7f99d9eeaae5930292281291b023543`，测试提交 `35ab4963eb2e8b7ee5198028f94b2a5c76cc623c`。源码指纹 `fce2a1186ae186565d248e6e1a73c430153524deeee3bdb22554ca296ed81c35`。 [权威 Manifest](../../reports/release_v1.3.2/manifest.json) · [测试提交 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377)

| 指标 | v1.3.2 发布结果 |
| --- | ---: |
| Source-level Union LCOV Line | 1157/1157 |
| Source-level Union Branch | 709/710 |
| Source-level Union Raw Toggle | 32806/35328 |
| Source-level Union Adjusted Toggle | 32806/32932 |
| Native FSM-clean State / Arc | 14/14、12/12 |
| RTL-derived FSM Gate | CLOSED |

**Scope。** Natural 只使用自然场景。White-box 与 Fault Injection 的诊断配置可命中防御性路径。每个 independent dataset 对应自己的 elaborated top 和测试程序。Source-level Union 按 RTL 文件和覆盖点身份去重，同一位置只要任一 scope 命中就计入。其 100% Line 适用于源码合集。下面保留三个可单独对照的顶层结果。 [冻结覆盖说明](../coverage_v1.3.2.md)

| 顶层数据集 | Line | Branch | Toggle Raw |
| --- | ---: | ---: | ---: |
| 主子系统 White-box / Fault Injection | 1081/1081 | 633/634 | 27682/29854 |
| 主子系统 Natural | 927/1081 | 554/634 | 26809/29854 |
| AXI 顶层 | 1002/1157 | 626/710 | 30692/34712 |

**Waiver 与剩余风险。** 所有者于 2026-12-04 批准 AXI adapter 写缓冲不可达分支，并审查 Toggle 的 2,396 个恒定位和 126 个未激励的点。Adjusted Toggle 只排除前者。Native FSM 从 FSM-clean 样本提取，RTL-derived gate 检查逐实例状态、转移、复位和非法编码恢复。 [批准项](../toggle_review_v1.3.2.md) · [FSM 矩阵](../../reports/release_v1.3.2/fsm_transition_matrix.csv)

**Formal 与历史结果。** Formal harness 按具体假设、配置和 BMC 深度评审。历史 53/53 Functional、35/35 Cross 属于源提交 `92d6373cf1bb25e3efe8a82bba9c6dde162de5e9` 的集成记录。同一历史报告记录 280/280 Stress 和 9/9 checker fault injection。Formal 目标数量应以该 harness 和实际运行记录为准。同一数值的另一份记录来自提交 cb66e44454b25acc1e188a8c0c6894ea4e35f927 的生成快照。旧逐数据集 Release Gate 的 OPEN/PENDING 判定保留原样。v1.3.2 使用独立的源码合集发布策略。 [Formal 说明](../../formal/README.md) · [92d6373 历史签核记录](../archive/consolidation/dv/final_verification_report.md) · [cb66e44 生成快照](../../reports/full_system/full_system_coverage_closure.md) · [历史报告导航](../../reports/README.md)

```bash
source scripts/env.sh
make coherence_coverage_audit
make coherence_rtl_fsm_gate
python3 scripts/coverage_union.py
python3 scripts/release_check.py
```

在发布 Tag 的独立 checkout 重跑发布流程，以保留当前冻结包。已有证据校验方式见 [发布证据导航](../../reports/README.md)。

---

## V1.4 Soft IP 签核与验证证据 (`nutshell_v1.4_soft_ip_preparation`)

在保留 v1.3.2 `main` 冻结证据的前提下，V1.4 在同步 SRAM 改造与 `NutShellCacheIpTop` 封装后完成了 Synopsys VCS+SVA、VC Formal 与 SpyGlass 全量回归与审计：

| 审计/回归门禁 | 工具与范围 | 结果 | 权威报告 |
| --- | --- | --- | --- |
| VCS + SVA 全量回归 | VCS `V-2023.12-SP1`（11 Block + 7 Subsystem + 9 AXI + 3 `NutShellCacheIpTop` 后端） | **30/30 PASS**（0 失败） | [vcs_regression_summary.csv](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| VC Formal FPV | VC Static `V-2023.12-SP2`（5 个目标共 29 条断言） | **20 Proven, 9 Bounded (15–32), 0 Falsified** | [vc_formal_summary.md](../../reports/v1.4/formal/vc_formal_summary.md) |
| SpyGlass Lint / CDC / RDC | SpyGlass `V-2023.12-SP1` `rtl_handoff`（6 个目标） | **6/6 PASS (0 Fatal, 0 Error)** | [spyglass_audit_summary.md](../../reports/v1.4/spyglass/spyglass_audit_summary.md) |
| V1.4 综合签核报告 | 10/10 Checklist 闭环 | **PASSED / SIGNED OFF** | [v1.4_signoff_report.md](../../reports/release_v1.4/v1.4_signoff_report.md) |
