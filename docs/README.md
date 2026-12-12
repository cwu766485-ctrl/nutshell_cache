# NutShell Cache 文档索引

`main` 当前为 V1.6.1（2026-12-12 由 `dv/v1.6-concurrency-closure` 快进合并）；v1.3.2 功能冻结基线见 Tag `v1.3.2`；最新 DV 发布为 **V1.6.1**（Tag `v1.6.1`：V1.6 + BUG-R05-001 RTL 修复 + R01–R06 并发收敛，覆盖率按 V1.6 口径闭合）；ASIC LEC/功耗签核为 **V1.6**（Tag `v1.6`），尚未对 V1.6.1 RTL 复签。

| 主题 | 维护入口 |
| --- | --- |
| 产品与 RTL | [产品规格](design/SPECIFICATION.md) · [RTL 架构](design/RTL_ARCHITECTURE.md) · [SoC 集成指南](design/INTEGRATION_GUIDE.md) |
| 验证与追溯 | [DV 架构](verification/DV_ARCHITECTURE.md) · [验证计划](verification/VERIFICATION_PLAN.md) · [验证报告](verification/VERIFICATION_REPORT.md) · [DV 目录入口](../dv/README.md) |
| 并发收敛（V1.6 后续） | [Testplan](dv/ai_assisted_concurrency_closure_testplan.md) · [结案报告](dv/concurrency_closure_report.md) · [追溯矩阵](dv/concurrency_traceability.csv) · [BUG-R05-001](dv/bugs/BUG-R05-001_mmio_response_alias.md) |
| 性能 | [Benchmark](performance/BENCHMARK.md) · [优化演进](performance/PERFORMANCE_OPTIMIZATION.md) |
| 缺陷复盘 | [Bug case studies](case_studies/BUG_CASE_STUDIES.md) |
| 项目展示 | [项目一页纸](project/PROJECT_SUMMARY.md) · [面试深挖](project/INTERVIEW_DEEP_DIVE.md) |
| 发布与历史 | [发布证据](../reports/README.md) · [V1.6.1 DV 发布 Manifest](../reports/release_v1.6.1/manifest.json) · [V1.6 DV 发布 Manifest](../reports/release_v1.6/manifest.json) · [V1.6 LEC/功耗签核](../reports/v1.6/v1.6_lec_power_report.md) · [V1.4 签核报告](../reports/release_v1.4/v1.4_signoff_report.md) · [历史索引](archive/archive_index.md) · [变更记录](../CHANGELOG.md) |
| 后续实现 | [ASIC 综合与 STA 入口](asic/README.md) |
| 文档维护 | [目录与职责](maintenance/final_documentation_structure.md) |
