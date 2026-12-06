# NutShell 双核 MESI Cache · 项目一页纸

**v1.3.2 | RTL 设计与开源 DV**。两个 32 KiB L1D 与 256 KiB inclusive L2，目录式权限管理，AXI4 memory、MMIO 与 APB CSR。每核支持受限 hit-under-miss 和一个 secondary read miss。四个 Directory Context、四个 refill MSHR、每核独立 grant read port、关键字优先和提前响应。 [规格](../design/SPECIFICATION.md) · [架构](../design/RTL_ARCHITECTURE.md)

**验证方法。** Picker/Verilator 和 Python/Toffee 双 LSU agent，独立 MESI/data 模型、scoreboard、协议和 lifecycle checker，配以 SV 独立块、SVA、bounded formal、mutation、定向/随机压力、回放和逐实例 FSM。发布源码合集 Line 1157/1157、Branch 709/710，Raw Toggle 32806/35328，Adjusted 32806/32932。Native FSM 为 14/14 State、12/12 Arc，RTL-derived gate CLOSED。 [验证报告](../verification/VERIFICATION_REPORT.md) · [测试提交 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377)

**并发问题定位。** 从 Directory lookup 归属和握手一致性定位事务丢失；从 L2 victim 与 L1 Put 的循环等待定位同 line 队列互锁；用合法 CPU 流量重放排队 Upgrade 遭逐出的恢复问题。 [缺陷复盘](../case_studies/BUG_CASE_STUDIES.md)

**实测样本。** 仓库保留的 v1.3 Benchmark v4 数据中，warm L1 平均 2 cycles，64/256 KiB 工作集 11 cycles，512 KiB 样本 26 cycles、1.882 B/cycle。数据为双 LSU 仿真，ASIC 综合与 STA 属于 v1.4。 [Benchmark 口径和数据](../performance/BENCHMARK.md) · [ASIC 状态](../asic/README.md)
