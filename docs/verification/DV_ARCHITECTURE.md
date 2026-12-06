# DV 平台架构

适用 v1.3.2。双核 line-memory 与 AXI 两个顶层分别由 Picker 导出到 Python/Toffee，经 Verilator 驱动。Python 平台采用 UVM-style 的 agent、sequence、monitor、scoreboard 和 coverage 职责分工，调度由 pytest/Toffee 负责。独立块使用 SystemVerilog testbench、tasks 和 assertions。标准 SystemVerilog UVM 属于可选后续平台。

| 层 | 责任 |
| --- | --- |
| Stimulus/driver | [Agents](../../dv/agents/) 驱动双 LSU、AXI/line memory、MMIO、APB；[Sequences](../../dv/sequences/) 编排定向、并发、约束随机和回放。 |
| Reference model | [Models](../../dv/models/) 从已接受事务、记忆状态和外部模型计算期望值；DUT monitor 提供关联事件。 |
| Monitor / scoreboard | [Monitors](../../dv/monitors/) 记录 CPU、Directory、MSHR 和返回拍；[Scoreboards](../../dv/scoreboard/) 比较地址、ID、数据、状态和顺序。 |
| Protocol / lifecycle | [Checkers](../../dv/checkers/) 检查 ready/valid、恰好一次完成、ID 路由、数据 beat、reset epoch、MSHR 生命周期。 |
| Gray-box / SVA | 合法刺激通过公开端口驱动；monitor 只读内部事件完成归因。绑定 [SVA](../../dv/sva/) 检查 SWMR、inclusion、owner/目录与协议。 |
| Coverage | [Coverage](../../dv/coverage/) 维护功能、cross、Verilator 原始数据集和 RTL-derived FSM。功能 bin 以 checker 通过的样本命中。 |
| Fault injection / mutation | 故障注入测试 checker 灵敏度。真实 RTL mutation 重建临时 DUT，用命名失败检查验证检测力。 |
| Formal | [SymbiYosys](../../formal/) 按 harness 验证组件与缩小几何的系统义务，记录约束和深度。 |
| Stress / replay | [Full-system tests](../../tests/full_system/) 的独立 agent 场景可通过 seed、trace、失败上下文和 minimization 复现。 |

```bash
source scripts/env.sh
make doctor
make COHERENCE_JOBS=2 coherence_verify
make coherence_full_system_evidence_gate
make coherence_full_system_replay_closure
make coherence_rtl_fsm_gate
```

[独立块目录](../../dv/blocks/README.md) · [要求追溯](VERIFICATION_PLAN.md) · [发布结果与测量范围](VERIFICATION_REPORT.md)

## Legacy 单 L1 与兼容入口

单 L1 保留 SimpleBus agent。协议契约单测无需 DUT，验证非法 CPU 命令、未配对或重复返回及 reset 后过期响应。RTL timing 测试在背端和 CPU 响应端施加反压，检查 valid 和 payload 稳定性。长随机用例由 `make test_slow` 和 `make mega_random` 进入。双核 Python 旧导入入口保留，实际场景按功能分文件。 [协议契约单测](../../tests/unit/test_protocol_contract.py) · [RTL 时序测试](../../tests/l1/test_timing.py) · [兼容入口](../../tests/coherence/test_subsystem_python.py)

## Gray-box 可观察性与替代方案

All probes below are read-only wrapper connections to existing
`CoherentCacheSubsystem` monitor/metadata outputs. The Python monitor never
assigns these signals and never uses them to calculate expected architectural
data.

| Observation | Wrapper source | Event/checker use | Boundary |
| --- | --- | --- | --- |
| CPU request/response handshakes | Top-level packed CPU interface | CPU lane identity, address, operation, data, ID and transaction lifecycle | Public pins are authoritative for acceptance/completion |
| L1 metadata commits | `cache_core.metadata_commit_*` | Compare observed new MESI state to independent model state | Old state comes from reference history, not DUT output |
| Snoop request and response | `cache_core.monitor_snoop_*` | Core, address, opcode, transaction ID, accepted response | Only accepted request/response edges are recorded |
| Directory commits | `cache_core.monitor_dir_commit_*` | Compare Directory I/S/U state, sharer mask, owner against model | A commit is actual observation; expected is derived independently |
| Directory request/grant | `cache_core.monitor_dir_req_accept_*`, `monitor_dir_grant_accept_*` | Address/opcode/source/destination/transaction correlation | Context IDs are not reconstructed from log adjacency |
| Owner data | `cache_core.monitor_owner_data_*` | Address, source core, beat, data, last | Transfer data is checked by monitor; full AXI/memory data closure remains ongoing |
| L2 lookup/write/fill | `monitor_l2_lookup_*`, `monitor_l2_line_wr_*`, `monitor_l2_fill_active` | Hit/miss and accepted line-write beat counters | Does not imply all data-array contents are observable |
| Engine, victim, MSHR | `monitor_engine_*`, `monitor_victim_*`, `monitor_mem_mshr_valid`, `monitor_directory_active_contexts` | Debug/progress and occupancy statistics | Occupancy alone is not proof of allocation/routing/retirement correctness |
| AXI five channels | Top-level AXI pins | Burst, ID, beat, stall and response lifecycle | AXI slave drives only slave-side READY and R/B responses |
| MMIO / APB | Top-level external ports | MMIO model and CSR access/error checks | APB product interface has no write-data signal because CSRs are read-only |

The existing top-level product module is unchanged. The additional Python
wrapper is a verification artifact and should remain separate from synthesis
source manifests.

## V1.4 Synopsys 商用验证与审计流程 (VCS / VC Formal / SpyGlass)

在保留上述 v1.3.2 开源流程的同时，V1.4 Soft IP 在 Synopsys 工具链上增加了全量签核流程：

- **VCS + SVA 全量回归** (`bash scripts/run_v14_vcs_regression.sh`)：覆盖 11 个 Block TB（含 `SramSpWrapper` 与真实 TSMC 28nm `TS1N28HPCPL2SVTB4096X64M4MWBASO` Verilog 宏的 2000 次随机锁步比对）、7 个 Subsystem + SVA 用例、9 个 AXI4 + SVA 用例，以及 3 个 [`NutShellCacheIpTop`](../../rtl/top/NutShellCacheIpTop.sv) 后端集成用例（Behavioral / FPGA BRAM / TSMC28）。
- **VC Formal FPV** (`bash scripts/run_v14_vc_formal.sh`)：通过标准 IEEE 1800 SVA 包装器（[vcf_harnesses.sv](../../scripts/formal_vcf/vcf_harnesses.sv)）对仲裁器、APB3 CSR、AXI4 Master Adapter 及缩小几何子系统（含同步 `SramSpWrapper`）执行 FPV 证明与有界检验。
- **SpyGlass Lint / CDC / RDC** (`bash scripts/run_v14_spyglass.sh`)：基于 `GuideWare/2023.12/block/rtl_handoff` 对 `NutShellCacheIpTop` 与 `SramSpWrapper` 执行 `lint_rtl`、`cdc_setup_check`、`cdc_verify_struct`、`clock_reset_integrity` 与 `rdc_verify_struct`。
