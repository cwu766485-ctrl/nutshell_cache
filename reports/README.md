# 发布与历史证据

## 当前稳定基线

v1.3.2 由 `main` 与 Tag `v1.3.2_dv_release` 的发布快照承载。测试提交是 `35ab4963eb2e8b7ee5198028f94b2a5c76cc623c`，证据提交是 `0fae89a1d7f99d9eeaae5930292281291b023543`。 [发布 Manifest](release_v1.3.2/manifest.json) · [测试提交 CI](https://github.com/cwu766485-ctrl/nutshell_cache/actions/runs/47303763377)

## V1.6.1 DV 发布（Tag `v1.6.1`）

- [发布 Manifest](release_v1.6.1/manifest.json)：`release_check.py` PASS，测试提交 `3392936`（V1.6 + BUG-R05-001 修复、单 L1 代码删除、Makefile 拆分），CI run 48917275111；Line 1280/1280、Branch 793/794（1 个已批准不可达分支）、Toggle Raw 41166/43808（未命中点与 `docs/toggle_review_v1.6.csv` 一致）、FSM CLOSED。
- [FSM 摘要](release_v1.6.1/fsm_summary.md) · [覆盖汇总](release_v1.6.1/coverage_summary.txt) · 校验：`sha256sum -c reports/release_v1.6.1/SHA256SUMS`。
- 并发收敛证据：[结案报告](../docs/dv/concurrency_closure_report.md) · [追溯矩阵](../docs/dv/concurrency_traceability.csv)。
- ASIC 签核未对 V1.6.1 RTL 重做（下方 V1.6 LEC/功耗报告对应 Tag `v1.6`）。

## V1.6 DV 发布（Tag `v1.6`）

- [发布 Manifest](release_v1.6/manifest.json)：`release_check.py` PASS，测试提交 `2069c20`，Line 1280/1280、Branch 793/794、Toggle Raw 41166/43808（审批后 100%）、FSM CLOSED。
- [FSM 摘要](release_v1.6/fsm_summary.md) · [覆盖汇总](release_v1.6/coverage_summary.txt) · 校验：`sha256sum -c reports/release_v1.6/SHA256SUMS`。
- [v16_dv](v16_dv/README.md) 下的 Round 1/2 记录是发布前的过程证据，其中的 OPEN 结论已被本发布包取代。
- 后续并发收敛（未发布）：[结案报告](../docs/dv/concurrency_closure_report.md)。

## V1.6 Formality LEC & PrimeTime PX 功耗签核 (`nutshell_v1.6_asic_lec_power`)

- [V1.6 LEC 与功耗签核报告](v1.6/v1.6_lec_power_report.md)：V1.6 Gate 1–9 闭环报告（Formality LEC、8 场景 GLS SAIF PrimeTime PX、3×3 模块分解、安全时钟门控优化与 5-Corner STA/VCS 复签）。
- [时钟门控前后功耗对比](v1.6/power/cg_ab_comparison.csv)：`tt0p9v25c` / `ffg0p99v125c` 8 场景对比（`tt0p9v25c` 总功耗下降 `87.96%–92.11%`）。
- [SRAM Black Box 审计](v1.6/lec_cg/sram_blackbox_audit.md)：10× `TS1N28HPCPL2SVTB4096X64M4MWBASO` 引脚与 tie-off 审计 PASS。

## V1.5 28nm ASIC 综合与多 Corner STA (`nutshell_v1.5_asic_syn_sta`)

- [V1.5 综合与 STA 签核报告](v1.5/v1.5_syn_sta_report.md)：三阶段自底向上 DC 综合与 5-Corner 250 MHz PrimeTime STA 签核。

## V1.4 Soft IP 发布证据 (`nutshell_v1.4_soft_ip_preparation`)

- [V1.4 签核报告](release_v1.4/v1.4_signoff_report.md)：V1.4 10/10 清单闭环总览。
- [VCS + SVA 回归汇总](v1.4/dv/vcs_regression_summary.csv)：30/30 PASS（含 Behavioral / FPGA BRAM / TSMC28 宏模型）。
- [VC Formal FPV 汇总](v1.4/formal/vc_formal_summary.md)：5 个目标共 29 条断言 0 Falsified。
- [SpyGlass Lint/CDC/RDC 审计](v1.4/spyglass/spyglass_audit_summary.md)：6/6 目标 0 Fatal, 0 Error。

当前政策以源码点合集、FSM gate 和所有者明确批准的例外判断发布。源码指纹、Raw、Adjusted 和剩余点见维护版报告。FSM 冻结摘要内的旧文件名保留原始字节，正确矩阵直接从此页进入。 [维护版报告](../docs/verification/VERIFICATION_REPORT.md) · [FSM 摘要](release_v1.3.2/fsm_summary.md) · [FSM 矩阵](release_v1.3.2/fsm_transition_matrix.csv)

从仓库根目录校验已有发布包。

```bash
sha256sum -c reports/release_v1.3.2/SHA256SUMS
```

## 历史证据

- [final](final/) 是 v1.3 逐数据集收敛与 RC 记录，保留原始结论和对应文件路径。
- [closure](closure/) 保留旧门禁的 OPEN/PENDING、试跑和 raw log 路径。
- [full_system](full_system/) 保留各自提交绑定的 functional、cross、stress 和 replay 证据。
- [历史索引](../docs/archive/archive_index.md) 提供阶段和性能快照的入口。
