# ASIC 综合与 STA 状态 (V1.4 → V1.6)

V1.4 Soft IP 准备与 SRAM 抽象分支为 [nutshell_v1.4_soft_ip_preparation](https://github.com/cwu766485-ctrl/nutshell_cache/tree/nutshell_v1.4_soft_ip_preparation)（基于 v1.3.2 功能冻结基线）；28nm DC 综合与 PrimeTime 多 Corner STA 属于 **V1.5** 阶段工作（在 `nutshell_v1.5_asic_syn_sta` 分支完成实测）。

| 工作项 | 阶段 | 状态 | 已有或所需证据 |
| --- | --- | --- | --- |
| SRAM 映射 (`SramSpWrapper`, 10×`4096×64`) | V1.4 | **PASS** | `Behavioral` / `TSMC28` (`TS1N28HPCPL2SVTB4096X64M4MWBASO`) / `FPGA BRAM` 锁步比对 0 失配，[集成指南](../design/INTEGRATION_GUIDE.md) |
| Banking 与同步端口仲裁 (L1 4-client + L2 Per-Way) | V1.4 | **PASS** | `MesiL1Array_tb` / `SharedL2DirectoryArray_tb` / `DualL1MesiCluster_tb` 全部通过，[VCS 汇总](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| Lint / CDC / RDC 审计 | V1.4 | **PASS** | SpyGlass `rtl_handoff` 6/6 目标 **0 Fatal, 0 Error**，[审计报告](../../reports/v1.4/spyglass/spyglass_audit_summary.md) |
| 综合准备 (`NutShellCacheIpTop` + Filelists) | V1.4 | **PASS** | [`NutShellCacheIpTop`](../../rtl/top/NutShellCacheIpTop.sv)、[NutShellCacheIp.files.f](../../rtl/NutShellCacheIp.files.f)、[V1.4 签核报告](../../reports/release_v1.4/v1.4_signoff_report.md) |
| 28nm DC 综合 & PrimeTime 多 Corner STA | V1.5 | **PASS** | Gate 1–9 全部闭合：三阶段自底向上综合（`3.00 ns` 目标，`1.314 mm²`，10× SRAM，0 Latch / 0 GTECH）+ 5-Corner PT STA（`250 MHz` 5/5 Corner Setup 0 违例）+ 4 频点 Sweep，[V1.5 签核报告](../../reports/v1.5/v1.5_syn_sta_report.md) · [工艺库清单](../../reports/v1.5/v1.5_library_manifest.md) · [频率扫描 CSV](../../reports/v1.5/sta/frequency_sweep.csv) |
| Formality LEC & Power Analysis | V1.6 | **PLANNED** | RTL-vs-Netlist LEC 通过、SAIF/VCD 逻辑与 SRAM 功耗分析报告 |

## V1.5 复现流程（TSMC 28nm HPC+）

1. **生成 5-Corner SRAM `.db`**（输出至 `/tmp/nutshell_v15_sram_db/`）：
   ```bash
   bash scripts/run_v15_build_sram_dbs.sh
   ```
2. **三阶段自底向上 Design Compiler 综合**（输出网表/DDC 至 `/tmp/nutshell_v15_dc/`，报告至 `reports/v1.5/dc/`）：
   ```bash
   bash scripts/run_v15_dc_synth.sh
   ```
3. **PrimeTime 5-Corner STA**（默认 `STA_CLK_PERIOD=4.00` / `250 MHz`，覆盖 `ssg0p81v125c`, `ssg0p81vm40c`, `tt0p9v25c`, `ffg0p99v0c`, `ffg0p99v125c`，报告至 `reports/v1.5/sta/`）：
   ```bash
   bash scripts/run_v15_pt_sta.sh
   ```
4. **PrimeTime 5-Corner × 4 频点 Sweep**（`200 / 250 / 277.8 / 333.3 MHz`，输出 `reports/v1.5/sta/frequency_sweep.csv`）：
   ```bash
   bash scripts/run_v15_pt_freq_sweep.sh
   ```

## NDA 与仓库边界

- 所有 TSMC28 `.lib`/`.db` 库文件、综合后门级网表（`.v`）及 `.ddc`/`.svf` 中间文件均保存在 `/tmp/nutshell_v15_sram_db/` 与 `/tmp/nutshell_v15_dc/`，严禁提交至 Git 仓库。

`PLANNED` 表示待执行，`IN_PROGRESS` 表示已启动且有运行记录，`MEASURED` 表示有工具实际产物，`PASS` 表示满足验收条件，`BLOCKED` 表示缺少可核实前提。 [阵列与接口](../design/RTL_ARCHITECTURE.md) · [Benchmark 计量](../performance/BENCHMARK.md)
