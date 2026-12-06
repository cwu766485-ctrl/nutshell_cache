# NutShell 双核 MESI Cache

[![Cache CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/workflows/coherence.yml/badge.svg?branch=main)](https://github.com/cwu766485-ctrl/nutshell_cache/actions/workflows/coherence.yml?query=branch%3Amain)

面向数字 IC 设计与验证的双核缓存子系统。稳定基线为 **v1.3.2**，发布清单为 **PASS**。`main` 承载稳定版本，v1.4 在独立分支推进综合准备与 STA。 [发布清单](reports/release_v1.3.2/manifest.json) · [冻结测试 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377) · [v1.4 开发](https://github.com/cwu766485-ctrl/nutshell_cache/tree/nutshell_v1.4_asic_syn_sta)

## 架构

```mermaid
flowchart LR
  C0["Core 0 · 32 KiB L1D"] <--> D["4 Directory Contexts · 256 KiB inclusive L2"]
  C1["Core 1 · 32 KiB L1D"] <--> D
  D <--> M["4 Refill MSHRs · AXI4"]
  C0 --> X["MMIO Router"]
  C1 --> X
  D --> A["APB Performance CSR"]
```

每核支持受限读 hit-under-miss 和一个 secondary read miss，L2 为两个核提供独立的 grant 读流、critical-word-first 和 early restart。写 miss、同 set 竞争、共享 line write 与 victim 流遵守各自的准入和仲裁约束。 [产品规格](docs/design/SPECIFICATION.md) · [RTL 架构](docs/design/RTL_ARCHITECTURE.md)

## 验证与覆盖率

Python/Toffee、Picker 和 Verilator 驱动双核事务，独立模型与 scoreboard 校验数据、权限和生命周期。另有 12 个 SV 块级验证入口，以及 SVA、有界形式验证、mutation、压力和可回放失败轨迹。 [验证架构](docs/verification/DV_ARCHITECTURE.md) · [需求追溯](docs/verification/VERIFICATION_PLAN.md)

| v1.3.2 口径 | 结果 |
| --- | ---: |
| Source-level Union LCOV Line | 1157/1157 |
| Source-level Union Branch | 709/710 |
| Source-level Union Toggle Raw / Adjusted | 32806/35328 · 32806/32932 |
| Native FSM-clean State / Arc | 14/14 · 12/12 |
| 逐实例 RTL-derived FSM | CLOSED |

源码合集按覆盖点去重。独立顶层、Natural、White-box 与 Fault Injection 的结果在报告中分别列出。 [覆盖范围、批准和剩余风险](docs/verification/VERIFICATION_REPORT.md)

## 性能样本

历史 v1.3 Benchmark v4 的可追溯仿真样本中，warm L1 平均 2 cycles，64/256 KiB 工作集 11 cycles，512 KiB 工作集 26 cycles、1.882 B/cycle。 [测量配置和原始数据](docs/performance/BENCHMARK.md)

## 快速开始

按 CI 配置准备 Python 3.12、Picker、Verilator 和 SymbiYosys，再从仓库根目录执行。 [工具配置](.github/workflows/coherence.yml)

```bash
source scripts/env.sh
make doctor
make COHERENCE_JOBS=2 coherence_verify
make coherence_rtl_fsm_gate
```

## 文档导航与边界

- [设计、DV 和性能文档总览](docs/README.md) · [项目一页纸](docs/project/PROJECT_SUMMARY.md) · [并发缺陷案例](docs/case_studies/BUG_CASE_STUDIES.md)
- [发布校验与历史证据](reports/README.md) · [变更记录](CHANGELOG.md) · [项目来源和许可证](NOTICE.md)

当前边界是双核数据缓存子系统和已定义的 LSU/背端握手。Coherence litmus 以测试驱动的发射约定为准。SRAM 宏映射、Fmax、STA 和物理 PPA 仍属于 v1.4 的实现工作。 [ASIC 文档](docs/asic/README.md)
