# NutShell Cache IP V1.4 — SpyGlass Lint / CDC / RDC 审计报告

- **工具版本**: Synopsys SpyGlass `V-2023.12-SP1` (`GuideWare/2023.12/block/rtl_handoff`)
- **约束与豁免文件**: [nutshell_cache_ip.sgdc](file:///home/ray/workspace/nutshell_cache/scripts/spyglass/nutshell_cache_ip.sgdc), [nutshell_cache_ip.awl](file:///home/ray/workspace/nutshell_cache/scripts/spyglass/nutshell_cache_ip.awl)
- **执行脚本**: [run_v14_spyglass.sh](file:///home/ray/workspace/nutshell_cache/scripts/run_v14_spyglass.sh)

## 1. 审计结果汇总 (6/6 目标全部 0 Fatal, 0 Error)

| 目标 (Goal) | 顶层设计 | Fatal | Error | Waived | 状态 | 报告 |
|---|---|---:|---:|---:|---|---|
| `lint/lint_rtl` | `NutShellCacheIpTop` (`mthresh=131072`, `stop=SramSpWrapper`) | **0** | **0** | 0 | **PASS** | [lint_rtl_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/lint_rtl_summary.rpt) |
| `cdc/cdc_setup_check` | `NutShellCacheIpTop` | **0** | **0** | 3 | **PASS** | [cdc_setup_check_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/cdc_setup_check_summary.rpt) |
| `cdc/cdc_verify_struct` | `NutShellCacheIpTop` | **0** | **0** | 3 | **PASS** | [cdc_verify_struct_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/cdc_verify_struct_summary.rpt) |
| `cdc/clock_reset_integrity` | `NutShellCacheIpTop` | **0** | **0** | 0 | **PASS** | [clock_reset_integrity_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/clock_reset_integrity_summary.rpt) |
| `rdc/rdc_verify_struct` | `NutShellCacheIpTop` | **0** | **0** | 0 | **PASS** | [rdc_verify_struct_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/rdc_verify_struct_summary.rpt) |
| `lint/lint_rtl` | `SramSpWrapper` (`DEPTH=16`, Behavioral + FPGA BRAM) | **0** | **0** | 0 | **PASS** | [sram_wrapper_lint_summary.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/spyglass/sram_wrapper_lint_summary.rpt) |

## 2. 审计发现与修复记录
1. **`W416` 返回值位宽不匹配（已修复 RTL）**：
   - `rtl/bus/apb/CachePerformanceCsr.sv:32` 中 `count2` 函数的 `{30'b0, value[0]} + {30'b0, value[1]}` 为 31-bit，而函数返回类型为 32-bit `logic [31:0]`。已修正为 `{31'b0, value[0]} + {31'b0, value[1]}`，修正后 `lint_rtl` 清零并重新通过 VCS 全量回归与 VC Formal `apb_csr` 5/5 证明。
2. **正当豁免清单 (`nutshell_cache_ip.awl`)**：
   - `Ar_syncrst_setupcheck01`（3 条，位于 `SharedLineEngine.sv` 的 `grant_dst_q` / `grant_addr_q` / `grant_txn_q`）：由于自 V1.2 Round 5 起 `grant_data` 由双核独立 L2 grant 端口服务，[`CoherentCacheSubsystem`](file:///home/ray/workspace/nutshell_cache/rtl/top/CoherentCacheSubsystem.sv) 将 `SharedLineEngine` 的旧 `dir_grant_valid` 绑定为 `1'b0`，故其使能端在复位撤销后合法保持为常量 `0`。
3. **单时钟 / 单同步复位确认**：
   - `clock_reset_integrity` 与 `rdc_verify_struct` 均实现 **0 Fatal、0 Error、0 Warning**，确认全 IP 严格运行在单一 `clk` 域与单一同步复位 `rst_n` 下，无跨时钟域或异步复位跨域风险。
