# 文档目录与维护职责

| 入口 | 内容 |
| --- | --- |
| [项目首页](../../README.md) | 当前概览、各版本结果、快速开始和主要文档 |
| [设计](../design/) | 产品规格、集成指南、RTL 层级、10×4096×64 SRAM 存储 |
| [验证](../verification/) | DV 架构、统一 RTM、v1.3.2 / V1.4 / V1.6 验证与签核报告 |
| [并发收敛](../dv/concurrency_closure_report.md) | V1.6 之后的 R01–R06 并发测试、追溯矩阵与缺陷报告（`docs/dv/`） |
| [独立块](../../dv/blocks/README.md) | 12 个基线 testplan，以及 3 个 V1.4 Soft IP / SRAM / Benchmark 块 |
| [性能](../performance/) | 仿真计量、原始结果和优化 |
| [缺陷案例](../case_studies/BUG_CASE_STUDIES.md) | 已记录缺陷及对应的修复前后证据 |
| [项目展示](../project/) | 一页纸与面试材料 |
| [ASIC](../asic/) | SRAM、综合、STA、LEC 与功耗状态 |
| [发布证据](../../reports/README.md) | 各版本发布包、历史门禁和校验方式 |
| [历史索引](../archive/archive_index.md) | 旧版本、证据和历史快照 |

## 维护规则

- 发布包（`reports/release_*`）中、以及受 SHA256 或 manifest 哈希保护的文件，保持原字节不变。
- 历史证据（`reports/final/`、`reports/full_system/`、`reports/v16_dv/`）保留原结论；被后续发布取代时，只在页首加注说明。
- 2026-12-10 整理：
  - 删除 32 个只做跳转的兼容桩，引用它们的链接（含 SVA 与测试源码注释）已改为直接指向目标文档；
  - 删除原单核 L1 的全部代码：`rtl/legacy_l1/`、`tests/l1/`、SimpleBus 验证环境、旧参考模型与 scoreboard、单 L1 formal harness、DCache/CoreMark benchmark 结果；可在 tag `v1.6` 查阅；
  - 删除课程资料副本 `docs/letures/`，以独立学习仓库为准；
  - 删除 12-06 的一次性审计快照（库存表、迁移清单、链接检查结果、一致性报告、变更摘要）及生成它们的 `check_documentation.py`。
