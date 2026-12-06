# 文档审计报告

本次审计从 v1.3.2 证据提交 0fae89a 开始。文档清单通过独立 Git 索引的 git ls-files 生成，包含 Markdown、PDF、TXT/RST、测试计划，以及写入 Git 的 release、coverage、formal、benchmark 和历史证据。测试或测量基线按已有记录填写。缺少经证实的测试 SHA 时留空。

- [基线文档清单](document_inventory.csv) 记录作用、版本、来源、最后更新日期、权威级别、重复副本、过时声称、入/出链接、脚本引用和迁移风险。
- [迁移清单](document_migration_map.csv) 记录兼容入口和归档位置。未提出删除候选。
- [链接检查](documentation_link_check.json) 给出可复核的基线问题、活动入口结果和冻结例外。
- [一致性报告](documentation_consistency_report.md) 和 [变更摘要](documentation_change_summary.md) 提供合并审查入口。

正式 release 包、受哈希保护的历史证据和 benchmark 原始数据保留字节与原路径。旧 Phase 1 的生成入口仍由既有工具管理。课程树在独立学习仓库核对一致后，从产品主导航中转至历史索引。
