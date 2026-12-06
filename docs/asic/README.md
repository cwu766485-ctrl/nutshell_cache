# ASIC 综合与 STA 状态 (V1.4 → V1.6)

V1.4 Soft IP 准备与 SRAM 抽象分支为 [nutshell_v1.4_soft_ip_preparation](https://github.com/cwu766485-ctrl/nutshell_cache/tree/nutshell_v1.4_soft_ip_preparation)（基于 v1.3.2 功能冻结基线）；28nm DC 综合与 PrimeTime 多 Corner STA 属于 **V1.5** 阶段工作（在 `nutshell_v1.5_asic_syn_sta` 分支推进）。

| 工作项 | 阶段 | 状态 | 已有或所需证据 |
| --- | --- | --- | --- |
| SRAM 映射 (`SramSpWrapper`, 10×`4096×64`) | V1.4 | **PASS** | `Behavioral` / `TSMC28` (`TS1N28HPCPL2SVTB4096X64M4MWBASO`) / `FPGA BRAM` 锁步比对 0 失配，[集成指南](../design/INTEGRATION_GUIDE.md) |
| Banking 与同步端口仲裁 (L1 4-client + L2 Per-Way) | V1.4 | **PASS** | `MesiL1Array_tb` / `SharedL2DirectoryArray_tb` / `DualL1MesiCluster_tb` 全部通过，[VCS 汇总](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| Lint / CDC / RDC 审计 | V1.4 | **PASS** | SpyGlass `rtl_handoff` 6/6 目标 **0 Fatal, 0 Error**，[审计报告](../../reports/v1.4/spyglass/spyglass_audit_summary.md) |
| 综合准备 (`NutShellCacheIpTop` + Filelists) | V1.4 | **PASS** | [`NutShellCacheIpTop`](../../rtl/top/NutShellCacheIpTop.sv)、[NutShellCacheIp.files.f](../../rtl/NutShellCacheIp.files.f)、[V1.4 签核报告](../../reports/release_v1.4/v1.4_signoff_report.md) |
| 28nm DC 综合 & PrimeTime 多 Corner STA | V1.5 | **PLANNED** | SDC 时钟/IO 约束、TSMC 28nm `.db` 挂载、多 Corner 时序报告、未约束路径审计 |
| Formality LEC & Power Analysis | V1.6 | **PLANNED** | RTL-vs-Netlist LEC 通过、SAIF/VCD 逻辑与 SRAM 功耗分析报告 |
| PPA 评估与 ASIC 证据发布 | V1.5/V1.6 | **PLANNED** | 需完成 V1.5/V1.6 后以实测综合面积、Fmax 与功耗报告支撑（V1.4 不编造 PPA 数据） |

`PLANNED` 表示待执行，`IN_PROGRESS` 表示已启动且有运行记录，`MEASURED` 表示有工具实际产物，`PASS` 表示满足验收条件，`BLOCKED` 表示缺少可核实前提。 [阵列与接口](../design/RTL_ARCHITECTURE.md) · [Benchmark 计量](../performance/BENCHMARK.md)
