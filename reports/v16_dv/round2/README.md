# NutShell V1.6 Round 2 DV

> **已取代**：Round 2 的 OPEN 结论已由 [V1.6 发布包](../../release_v1.6/manifest.json) 关闭，本页保留为历史记录。

- Product and test commit `b6c0d666bdc1fb726e5360bbc1425e0a232f71a8`
- RTL tree `9df3d203eb964c9a198e4109974046f867a4fa50`
- Verification input fingerprint `66ca706ff6c0462b3ff34259534bbc9dee6ff9e42e4ce05734c0b9699ef3dca8`

| Evidence | Location |
| --- | --- |
| Baseline failures, dual-core traces and corrected response ownership | [Bug case study](bug_case_study.md) |
| Required functional and cross coverage | [Gate output](evidence/functional-gate.log.gz), [functional checker matrix](functional_testpoint_to_checker.csv), [targeted profile checker matrix](testpoint_to_checker.csv) |
| Code and historical Toggle gaps | [Native code report](native_coverage_report.md), [strict gate report](coverage_report.md), [per-instance FSM matrix](evidence/fsm/transition_matrix.csv) |
| Canonical decisions and candidate proof | [Waiver list](waiver_list.csv), [Grant proof and pending review](waiver_proof.md) |
| Proposed union and per-instance obligations | [Coverage policy proposal](coverage_policy_proposal.md) |
| Open-source verification inputs and gate state | [Checked regression results](verified_regression.md), [strict target summary](regression_summary.md), [candidate release manifest](candidate_release_manifest.json), [strict gate manifest](release_manifest.json) |
| Measured warm L1 response and Python workload metrics | [Performance benchmark](performance_benchmark.md) |
| System Formal observer binding | [Formal scope](formal_scope.md) |
| Commercial tool reruns after the RTL fix | [Rocky requalification checklist](rocky_requalification.md) |

## 简历可引用数据

修复 NutShell V1.6 同步 SRAM 双核 MESI Cache 的 LSU 写响应背压缺陷，保持两核无背压读命中与 M 态写命中的 1 周期响应。以 Picker/Toffee、Verilator 和 SVA 验证，恢复必测 Functional 53/53、Cross 35/35，完成 280 项压力回归且零失败，实测命中 124/126 个历史 Toggle 点。整体覆盖率发布门禁仍为 OPEN。
