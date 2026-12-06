# NutShell 双核 MESI Cache · 项目一页纸

**v1.3.2 (DV 闭环) & V1.4 (Soft IP 与 SRAM 抽象)**。两个 32 KiB L1D 与 256 KiB inclusive L2，目录式权限管理，AXI4 memory、MMIO 与 APB CSR。每核支持受限 hit-under-miss 和一个 secondary read miss。四个 Directory Context、四个 refill MSHR、每核独立 grant read port、关键字优先和提前响应。V1.4 封装唯一对外顶层 [`NutShellCacheIpTop`](../../rtl/top/NutShellCacheIpTop.sv)，并将 320 KiB 数据阵列解耦为 10×`4096×64` 工艺无关同步单端口 SRAM (`SramSpWrapper`)，支持 Behavioral / TSMC 28nm / FPGA BRAM 三种后端。 [规格](../design/SPECIFICATION.md) · [架构](../design/RTL_ARCHITECTURE.md) · [集成指南](../design/INTEGRATION_GUIDE.md)

**验证与签核。** v1.3.2 开源平台使用 Picker/Verilator + Python/Toffee、独立模型、SVA、bounded formal 与 mutation，发布源码合集 Line 1157/1157、Branch 709/710、Adjusted Toggle 32806/32932、Native FSM 14/14 State / 12/12 Arc、RTL-derived gate CLOSED。V1.4 在 Synopsys 工具链上完成 **VCS+SVA 30/30 PASS**（含真实 TSMC 28nm 宏模型）、**VC Formal 29 条断言 0 Falsified** 与 **SpyGlass Lint/CDC/RDC 6/6 目标 0 Fatal/0 Error**。 [验证报告](../verification/VERIFICATION_REPORT.md) · [V1.4 签核报告](../../reports/release_v1.4/v1.4_signoff_report.md) · [测试提交 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377)

**并发问题定位。** 从 Directory lookup 归属和握手一致性定位事务丢失；从 L2 victim 与 L1 Put 的循环等待定位同 line 队列互锁；用合法 CPU 流量重放排队 Upgrade 遭逐出的恢复问题。 [缺陷复盘](../case_studies/BUG_CASE_STUDIES.md)

**实测样本。** 仓库保留的 v1.3 Benchmark v4 数据中，warm L1 平均 2 cycles，64/256 KiB 工作集 11 cycles，512 KiB 样本 26 cycles、1.882 B/cycle。数据为双 LSU 仿真，ASIC 综合与 STA 属于 v1.4。 [Benchmark 口径和数据](../performance/BENCHMARK.md) · [ASIC 状态](../asic/README.md)
