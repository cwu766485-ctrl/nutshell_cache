# NutShell 双核 MESI Cache (V1.6 28nm ASIC LEC & Power)

[![Cache CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/workflows/coherence.yml/badge.svg?branch=main)](https://github.com/cwu766485-ctrl/nutshell_cache/actions/workflows/coherence.yml?query=branch%3Amain)

面向数字 IC 设计与 ASIC/FPGA 集成的双核目录式 MESI 一致性缓存子系统 Soft IP。`main` 当前为 **V1.6.1**（见下文）；**v1.3.2**（Tag `v1.3.2`）为功能冻结与 DV 覆盖率闭环基线；**v1.4**（`nutshell_v1.4_soft_ip_preparation`）完成 Soft IP 顶层封装、工艺无关 10×4096×64 同步 SRAM 抽象、VCS+SVA 全量回归、VC Formal FPV 与 SpyGlass Lint/CDC/RDC 审计；**v1.5**（`nutshell_v1.5_asic_syn_sta`）完成 TSMC 28nm HPC+ 三阶段自底向上 DC 综合与 5-Corner PrimeTime 250 MHz STA 签核；**v1.6**（`nutshell_v1.6_asic_lec_power`）完成 Formality 三阶段 LEC、8 场景 GLS SAIF PrimeTime PX 功耗分析与安全时钟门控优化（`tt0p9v25c` 总功耗下降 **88.0%–92.1%**）及全量重新签核。[V1.6 签核报告](reports/v1.6/v1.6_lec_power_report.md) · [V1.5 签核报告](reports/v1.5/v1.5_syn_sta_report.md) · [V1.4 签核报告](reports/release_v1.4/v1.4_signoff_report.md) · [v1.3.2 发布清单](reports/release_v1.3.2/manifest.json) · [冻结测试 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377)

**V1.6 DV 发布 PASS**（Tag `v1.6`，发布包提交 `509f040`，测试提交 `2069c20`）：Line `1280/1280`、Branch `793/794`（1 个已批准不可达分支）、Toggle Raw `41166/43808`（2600 个恒定位与 42 个已批准未激励点经所有者 2026-12-09 批准），RTL-derived FSM `CLOSED`。[V1.6 发布 Manifest](reports/release_v1.6/manifest.json) · [V1.6 Toggle 审查](docs/toggle_review_v1.6.md)

**V1.6.1 DV 发布 PASS**（Tag `v1.6.1`，分支 `dv/v1.6-concurrency-closure`，测试提交 `3392936`）：V1.6 + [BUG-R05-001](docs/dv/bugs/BUG-R05-001_mmio_response_alias.md) 修复（同核 MMIO 在途时 Cache 响应被冒充为 MMIO 响应，修复位于 `CpuMmioRouter.sv`）。按 [并发收敛 Testplan](docs/dv/ai_assisted_concurrency_closure_testplan.md) 新增 R01–R06 六族随机并发测试（各 100 seed 全部通过）。新 RTL 上覆盖率与 V1.6 相同口径闭合：Line `1280/1280`、Branch `793/794`、Toggle 未命中点与已批准清单一致、FSM `CLOSED`。[V1.6.1 发布 Manifest](reports/release_v1.6.1/manifest.json)。ASIC（LEC/STA/功耗）签核仍基于 V1.6 RTL，需在 Synopsys 环境对新 RTL 复签。[并发收敛报告](docs/dv/concurrency_closure_report.md) · [追溯矩阵](docs/dv/concurrency_traceability.csv)

## 架构

```mermaid
flowchart LR
  C0["Core 0 · 32 KiB L1D (1×4096×64 SRAM)"] <--> D["4 Directory Contexts · 256 KiB inclusive L2 (8×4096×64 SRAM)"]
  C1["Core 1 · 32 KiB L1D (1×4096×64 SRAM)"] <--> D
  D <--> M["4 Refill MSHRs · AXI4"]
  C0 --> X["MMIO Router"]
  C1 --> X
  D --> A["APB Performance CSR"]
```

规范对外集成顶层为 [`NutShellCacheIpTop`](rtl/top/NutShellCacheIpTop.sv)（单一 `clk` 与同步低有效 `rst_n`）。每核支持受限读 hit-under-miss 和一个 secondary read miss，L2 为双核提供独立 grant 读流、critical-word-first 和 early restart；L1/L2 数据阵列经 [`SramSpWrapper`](rtl/sram/SramSpWrapper.sv) 解耦为 `Behavioral` / `TSMC28` / `FPGA BRAM` 三种实现。 [产品规格](docs/design/SPECIFICATION.md) · [RTL 架构](docs/design/RTL_ARCHITECTURE.md) · [集成指南](docs/design/INTEGRATION_GUIDE.md)

## 验证与审计结果

| 阶段 / 口径 | 范围与结果 | 权威报告 |
| --- | --- | --- |
| **V1.6 并发收敛（进行中）** | R01–R06 各 100 seed PASS；119 个 R 编号中 56 COVERED / 16 EXERCISED / 11 EXISTING / 32 PARTIAL / 3 GAP；BUG-R05-001 已修复，复签中 | [并发收敛报告](docs/dv/concurrency_closure_report.md) |
| **V1.6 DV 发布** | Line `1280/1280` · Branch `793/794` · Toggle Raw `41166/43808`（审批后 100%）· FSM `CLOSED` | [V1.6 Manifest](reports/release_v1.6/manifest.json) |
| **V1.6 Formality LEC & PT PX 功耗** | **Gate 1–9 PASS**：Baseline & Post-CG 三阶段 LEC 0 Failing（10× SRAM 审计 PASS）；8 场景 GLS SAIF `100.00%` 标注；6,416 ICG（`99.65%` FF，排除 Directory/Snoop），`tt0p9v25c` 总功耗 **`8.03–12.80 mW`**（`-87.96% ~ -92.11%`），5-Corner `250 MHz` STA + 30/30 VCS 复签全通 | [V1.6 签核报告](reports/v1.6/v1.6_lec_power_report.md) · [功耗对比](reports/v1.6/power/cg_ab_comparison.csv) · [门控分解](reports/v1.6/power_cg/cg_hier_breakdown.csv) |
| **V1.5 28nm DC 综合 & 5-Corner STA** | **Gate 1–9 PASS**：总面积 `1.314 mm²`（10× SRAM `48.11%`，0 Latch / 0 GTECH / 0 Unconstrained）；`250 MHz`（`4.00 ns`）5/5 Corner Setup 0 违例（最差 `-40°C` 余量 `+0.39 ns`） | [V1.5 签核报告](reports/v1.5/v1.5_syn_sta_report.md) · [工艺库清单](reports/v1.5/v1.5_library_manifest.md) · [频率扫描](reports/v1.5/sta/frequency_sweep.csv) |
| **V1.4 VCS + SVA 回归** | **30/30 PASS**（11 Block + 7 Subsystem + 9 AXI + 3 `NutShellCacheIpTop` 含 Behavioral / FPGA BRAM / TSMC28 真实宏） | [VCS 回归汇总](reports/v1.4/dv/vcs_regression_summary.csv) |
| **V1.4 VC Formal (FPV)** | 5 个目标共 **29 条断言 0 Falsified**（20 Proven，9 Bounded 深度 15–32） | [VC Formal 汇总](reports/v1.4/formal/vc_formal_summary.md) |
| **V1.4 SpyGlass 审计** | `lint_rtl` / `cdc_setup_check` / `cdc_verify_struct` / `clock_reset_integrity` / `rdc_verify_struct` / `SramSpWrapper` **6/6 目标 0 Fatal, 0 Error** | [SpyGlass 审计](reports/v1.4/spyglass/spyglass_audit_summary.md) |
| **v1.3.2 Source-level Union** | LCOV Line `1157/1157` · Branch `709/710` · Toggle Raw `32806/35328` / Adjusted `32806/32932` | [验证报告](docs/verification/VERIFICATION_REPORT.md) |
| **v1.3.2 FSM Gate** | Native FSM-clean State `14/14` · Arc `12/12` · 逐实例 RTL-derived FSM `CLOSED` | [需求追溯](docs/verification/VERIFICATION_PLAN.md) |

## 性能样本

- **V1.5 250 MHz（`4.00 ns`）实测物理延迟（Pre-layout STA）**：基于 V1.4 同步 SRAM 周期数与 V1.5 5-Corner 签核频率，Warm L1 Hit 为 **`4.0 ns`**（accept-to-resp 1 cy / req-to-resp 2 cy = `8.0 ns`），L1 Miss / L2 Hit（10 cy）为 **`40.0 ns`**，512 KiB 工作集（25 cy）为 **`100.0 ns`**。
- **V1.4 同步 SRAM 复测**：Warm L1 Hit 保持 **1.0 cycle accept-to-resp**（含请求沿 2.0 cycles，零惩罚），`Hit-under-Miss` 为 `1.0` cycle，双核冷缺失并行加速比在 100 cy 内存延迟下达 **1.85×**，5-seed AXI v3 均达到 `peak_read_outstanding = 2`。
- **v1.3.2 寄存器阵列基线**：warm L1 平均 2 cycles，64/256 KiB 工作集 11 cycles，512 KiB 工作集 26 cycles、1.882 B/cycle。 [测量配置和原始数据](docs/performance/BENCHMARK.md)

## 快速开始

V1.4 Synopsys 流程（VCS / VC Formal / SpyGlass）及开源 Verilator / Python / SymbiYosys 基线流程均保留在根目录脚本与 Makefile 中：

```bash
# V1.6 Formality LEC、8 场景 GLS SAIF/PT PX 功耗分析与时钟门控优化复签
bash scripts/run_v16_fm_lec.sh
bash scripts/run_v16_power_saif.sh
bash scripts/run_v16_pt_px.sh
bash scripts/run_v16_cg_opt.sh
bash scripts/run_v16_pt_sta_cg.sh

# V1.5 TSMC 28nm HPC+ DC 综合与 PrimeTime 5-Corner STA / 频率扫描
bash scripts/run_v15_build_sram_dbs.sh
bash scripts/run_v15_dc_synth.sh
bash scripts/run_v15_pt_sta.sh
bash scripts/run_v15_pt_freq_sweep.sh

# V1.4 Soft IP 验证、形式验证、基准与 SpyGlass 审计
bash scripts/run_v14_vcs_regression.sh
bash scripts/run_v14_vc_formal.sh
bash scripts/run_v14_benchmark.sh
bash scripts/run_v14_spyglass.sh

# v1.3.2 开源回归基线（按 .github/workflows/coherence.yml 配置环境）
source scripts/env.sh
make doctor
make COHERENCE_JOBS=2 coherence_verify
make coherence_rtl_fsm_gate
```

## 文档导航与边界

- [设计、DV、性能与维护总览](docs/README.md) · [项目一页纸](docs/project/PROJECT_SUMMARY.md) · [并发缺陷案例](docs/case_studies/BUG_CASE_STUDIES.md)
- [发布校验与历史证据](reports/README.md) · [变更记录](CHANGELOG.md) · [项目来源和许可证](NOTICE.md)

当前边界是双核数据缓存子系统与已定义的 LSU/AXI4/APB3/MMIO 握手。V1.4 已完成 Soft IP 封装、SRAM 抽象与 Lint/CDC/RDC 签核；V1.5 已完成 Pre-layout 28nm DC 综合与 5-Corner PrimeTime 250 MHz STA；V1.6 已完成 Formality LEC、8 场景 PrimeTime PX 功耗签核与安全时钟门控优化（Pre-layout 口径）。 [ASIC 文档](docs/asic/README.md)
