# 验证计划与需求追溯

适用 v1.3.2。SPEC ID 对应 [产品规格](../design/SPECIFICATION.md)。本表给出维护入口，附录保留既有 Test ID、checker、coverage bin、实际测试名和版本化证据。

| Spec ID | 验证义务 | Testpoint / testcase | Checker | Coverage bin / evidence |
| --- | --- | --- | --- | --- |
| SPEC-GEO | 地址拆分、数据与 way/Snoop 查找 | L1/L2 Array、B03/B04，同 set/不同 tag | line address、数据、替换顺序 | [L1 计划](../../dv/blocks/mesi_l1_array/testplan.md) · [L2 计划](../../dv/blocks/shared_l2_directory_array/testplan.md) |
| SPEC-COH | GetS/GetM/Upgrade/Put、Snoop 和 Grant commit | SC01–SC06、D01、过期 Upgrade/Put 与 victim race | MESI model、数据对照、owner/sharer invariant | [功能 bin 表](../../dv/coverage/python_coherence_map.json) · [逐出竞态](../../dv/blocks/coherent_cache_subsystem/tb/include/legal/eviction_race_cases.svh) |
| SPEC-CONC | H-u-M、M-u-M、MSHR 饱和、跨接口并发 | CR01–CR07、CR10、四 context Block、B06 | lifecycle、独立给定/返回数据、accepted-order、反压 | [Full-system scenarios](../../tests/full_system/) · [Directory Bank 计划](../../dv/blocks/directory_mshr_bank/testplan.md) |
| SPEC-IO | AXI 五通道、R/B ID、MMIO 绕行、APB | AXI 顶层、Bus Blocks、CR02、CR03、CR05、CR06、CR09、CR10 | beat/last、payload stability、背端错误与 APB decode | [AXI 计划](../../dv/blocks/coherent_cache_axi_subsystem/testplan.md) · [Bus Block 计划](../../dv/blocks/bus_blocks/testplan.md) |
| SPEC-REC | 复位取消、fail-stop、retry、进度及 checker 灵敏度 | CR08、CR09、RTL mutation、bounded formal、FSM | reset epoch、fault checker、SVA、每实例状态迁移 | [Formal](../../formal/README.md) · [FSM 矩阵](../../reports/release_v1.3.2/fsm_transition_matrix.csv) |
| SPEC-CONC | 优化前后的同配置性能 | B01–B08、Hit-under-Miss、P2 A/B | 完成事务数、计时窗、模型数据 | [Benchmark](../performance/BENCHMARK.md) |

场景名是追溯标识。附录中的覆盖和数量保留各自的历史测试提交。当前发布指标见 [验证报告](VERIFICATION_REPORT.md)。

## MESI 原始计划与检查器映射

原始基线来自 [冻结文档](https://github.com/cwu766485-ctrl/nutshell_cache/blob/0fae89a1d7f99d9eeaae5930292281291b023543/docs/testplan_to_coverage_matrix.md)。

This document connects each planned verification item to an executable test,
the checker responsible for detecting a fault, and the artifact retained for
review. The long constrained-random sweep is intentionally separate from the
normal CI gate.

### Test plan to implementation

| Priority | Requirement | Test / entry point | Independent checker / evidence |
| --- | --- | --- | --- |
| P0 | Directory lookup race and Grant/Snoop admission regressions | `tests/coherence/test_randomized.py`, `test_directory_arbitration.py`, and `test_snoop_fill_concurrency.py`: fixed replay `0x5eed`, conflict offset sweep, and clean Snoop during refill | Independent byte-accurate MESI model; accepted Snoop/data/Directory commit monitors; both core directions run for clean invalidation during refill |
| P0 | Dirty owner Snoop concurrent with L2 refill | `test_dirty_owner_snoop_and_refill_share_l2_write_port_safely` | Eight-beat owner-data comparison, reference Directory comparison, no simultaneous refill/owner write-port acceptance; runs with either core as owner |
| P0 | Dense same-L2-set victim race | `make coherence_dense_set_stress` (also in `make coherence_verify`) | 20 seeds × 200 operations with nine same-set lines, dual-lane traffic and memory backpressure; independent MESI/data/Directory checkers; ownership requests serialize per L2 set and same-set Put is allowed to retire L1 victims |
| P1 | Snoop ACK recovery through authoritative L2 | `tests/coherence/test_recovery.py::test_python_snoop_ack_retries_from_authoritative_l2` | Deterministic offset sweep covers E/M owner in both core directions; monitor matches ACK target and transaction ID, then checks one L2 hit refill, no DRAM/owner-data path, correct data, exactly-once Grant, and independent MESI/Directory commit |
| P0 | Directory MSHR/context progress under backpressure | `tests/coherence/test_mshr_arbitration.py::test_python_mshr_contexts_progress_under_memory_backpressure`; `make coherence_directory_mshr_bank`; `make coherence_formal` | Two simultaneous different-set misses occupy separate refill MSHRs and Directory contexts while memory request/response and CPU response stalls are active; module checks held payloads, routing, reset, and bounded progress under explicit fairness |
| P1 | Replacement replay under Put/Snoop conflict | `tests/coherence/test_mshr_arbitration.py::test_python_replacement_replays_after_same_line_snoop` | Six Core × owner-state combinations cover PutS/PutE/PutM; accepted transaction monitors, sampled REPLACE_REPLAY state, independent final data/Directory model, and per-cross coverage |
| P1 | Stale Upgrade after peer invalidation | `test_python_stale_upgrade_recovers_after_peer_invalidation` | Both L1s begin in S; Core1 wins Upgrade and invalidates Core0 while Core0's Upgrade is queued; Core0 then recovers as data-bearing GetM. Check accepted request/grant order, all eight owner-data beats, final data/Directory state, and no protocol error |
| P0 | MESI checker sensitivity and RTL mutation | `make coherence_python_verify`; `make coherence_rtl_mutation` | Python fault injection checks checker rejection; four real RTL mutants across L1 MESI, Directory MSHR arbitration, and AXI adapter must fail through the corresponding SV block checker |
| P1 | Coverage gap review | `make coherence_regression`; `python3 -m dv.coverage.coherence_gap_review` | `docs/coverage_audit_phase1.md` reconciles line-only LCOV by exact RTL Source Manifest: 158 unhit lines (148 Product RTL, 10 Testbench, 0 Generated/Other), with each Product RTL gap linked to its source line; native Branch/Toggle/FSM metrics are reported separately |
| D01 | Coherence vs memory-ordering litmus | `test_python_message_passing_litmus` and `test_python_generation_counter_litmus` | Producer waits for each LSU Store response; consumer checks READY/DATA/ACK on separate lines against an independent scoreboard. This validates coherence visibility under the test driver's ordering contract, not ISA acquire/release, RVWMO, or fence semantics |
| D02 | False-sharing A/B | `test_python_false_sharing_ab` | Same fixed write count, response latency and backpressure; compares separate words in one 64-byte line against separate lines. Reports RTL cycles/op, mean/P95 CPU response latency, L1/L2 hit/miss rates, memory line traffic and simulated read/write/total bandwidth, snoop, GetM/Upgrade counts and final data in `reports/coherence/false_sharing_ab.json` |
| D04 | Testplan/checker/coverage closure | `dv/coverage/python_coherence_map.json`, `make coherence_python_test`, `make coherence_python_verify` | Litmus and A/B testpoints map to independent checker events and cross bins; generated JSON/Markdown closure reports hit/miss status. Required tests are part of the Python/Toffee gate |
| P1 | Extended constrained random | `make coherence_stress` (also included in `make coherence_verify`) | 20 deterministic seeds × 200 mixed transactions; ten addresses conflict in one L1 set while spreading across four L2 sets, plus 16 spread addresses. Replay seed `0x5eed` first forces a dirty M-owner victim and a two-sharer S victim, then random traffic runs with response gaps/backpressure and independent data/Directory checks. Config, coverage counters, and JUnit results are saved under `reports/coherence/stress/` |
| P1 | Independent L1 replacement / Put check | `test_python_l1_replacement_victim_matches_put` | A separate round-robin reference predicts the two victims from six same-set fills and compares each line, core, and PutS/PutE/PutM opcode with the accepted Directory request |
| P1 | L2 live victim coverage by coherence state | `test_python_parallel_misses_l2_hit_and_dirty_writeback` and stress replay `0x5eed` | Dirty M victim must return all eight beats, complete its memory write response, and reload unchanged; a two-sharer S victim must be snooped by both cores, and any conservative owner-data writeback must preserve all eight words |
| P1 | Paired-lane L2 dirty-owner replacement | `tests/full_system/test_paired_l2_replacement.py::test_paired_hit_and_miss_checks_dirty_l2_victim` | A paired hit overlaps an opposite-core cold miss into the same full L2 set; the independent model checks victim identity, Directory owner/sharers, snoop invalidation, eight owner-data beats, AXI writeback and both returned values before sampling `FS.CONCURRENCY.PAIRED_L2_DIRTY_VICTIM` / `FS.CROSS.PAIRED_L2_DIRTY_VICTIM` |
| P1 | Paired cold-miss order and repeated same-set replacements | `tests/full_system/test_paired_l2_replacement.py::test_paired_cold_miss_same_set_uses_directory_accept_order`, `::test_repeated_paired_misses_replace_one_l2_set` | Core 0 is delayed to force the reverse presentation order; independent model replacement sequence must match accepted Directory order. Two paired rounds force four observed victims in one full L2 set. Both use `MshrLifecycleChecker` to associate each slot allocation/retirement with the AXI ID/address, 8 R beats, 8 L2 fill writes, grant and CPU response. Covers `FS.CONCURRENCY.PAIRED_MISS_ORDERING`, `FS.CONCURRENCY.PAIRED_SAME_SET_REPLACEMENTS`, `FS.MSHR.LIFECYCLE_END_TO_END` and corresponding crosses |
| P1 | Integrated refill MSHR lifecycle association | `tests/full_system/test_full_system_coherence.py::test_dual_cold_misses_overlap_and_route_axi_responses` | Two overlapping cold misses use two unique slot/AXI IDs and out-of-order R completions; all slot alloc/retire events in the test scope are correlated to the right address, complete R and L2 refill beat sequences, Directory grant and CPU response. Four-context concurrency remains verified at the Directory MSHR Block boundary, not at the two-lane CPU top |
| P1 | AXI error, reset, ID reuse, ordering and 4 KiB boundary | `make coherence_axi_python_test` | Five-channel memory agent checks R/B ID routing, propagated RRESP/BRESP errors, cancellation of active read/write IDs on reset, ID reuse after retirement/reset, 4 KiB-safe 64-byte bursts, and payload stability under backpressure |
| P1 | Integrated AXI R/B response backpressure | `make coherence_axi_backpressure` | Full cache-to-AXI top holds RREADY and BREADY low for five cycles after a response arrives; checks VALID/ID/data/RESP/LAST stability and successful drain in R-only, B-only, and simultaneous R+B modes |
| P2 | Functional cross closure and bounded progress | `make coherence_python_verify` and `make coherence_formal` | Python feature/cross maps require all listed bins; module harnesses check arbitration, Directory/MSHR, L1 controller safety, plus bounded cold-GetS Grant/commit progress under an always-ready fair environment |

### Mutation sensitivity cases

| Injected fault | Expected detection |
| --- | --- |
| Unnecessary invalidation leaves an M and another valid copy | MESI single-writer invariant |
| Grant changes the transaction ID | Transaction lifecycle ID/address/opcode matcher |
| An owner-data beat is corrupted | Eight-beat owner-data scoreboard |
| Directory retains the wrong sharer bit | Directory/reference-state comparison |
| Grant is delivered twice | Exactly-once transaction lifecycle checker |
| A response payload changes while ready is low | Ready/valid stability checker |

The Python fault-injection runner mutates checker-visible observations and
proves the checker is sensitive to those faults. Separately,
`coherence_rtl_mutation` changes real RTL expressions in the L1 controller,
Directory MSHR bank, and AXI adapter, rebuilds each DUT with its existing module
testbench, and requires the named checker failure. The four mutations are a
targeted sensitivity sample, not exhaustive RTL mutation coverage.
The consolidated result is retained in
`reports/coherence/mutations/rtl_mutation_campaign_summary.json`.

### Debug cases to retain

1. **Directory lookup race.** A new miss could allocate a Directory context
   while the shared L2 lookup port still selected the previous transfer/grant
   address. The fix gates both upstream `valid` and `ready` until the lookup is
   available. The fixed `0x5eed` replay checks the active and incoming line
   addresses, returned data, snoop beats, and committed Directory state.
2. **Grant valid/ready mismatch.** The Directory backpressured a Grant but the
   L1 still saw `valid`, consumed it, and waited for data that the top-level
   engine never launched. Valid and ready now share the same admission
   condition; an offset sweep checks both responses and the reference state.
3. **Snoop valid/ready mismatch during refill.** Snoop valid reached the L1
   while Directory ready was low during an L2 fill, so the L1 consumed a
   request the Directory did not own. Snoop admission is now consistent across
   both sides. Clean invalidations may overlap a refill; dirty owner data must
   wait for the shared array write port.
4. **Refill writer deadlock against owner-data SnoopRead.** A pending SnoopRead
   could take priority in the shared L2 line-write mux while its request was
   still backpressured. That suppressed the active refill writer's `valid`,
   while the SnoopRead itself waited for the refill to release the port. The
   active refill now owns the port through beat 7, and an assertion checks its
   address/beat/valid continuity. The L1 cluster also holds snoops during a
   replacement stream, preventing the snoop array read from blocking an
   eviction already in progress. The fixed 20-seed stress reproduces both
   interleavings.
5. **Replacement-model divergence under random traffic.** The checker had
   predicted L1 victim ways independently from the hardware. Concurrent snoop
   invalidations can change free-way selection, so that prediction sometimes
   reported a false Directory mismatch. The random reference model now learns
   L1 removal from accepted PutS/PutE/PutM protocol requests and still computes
   expected MESI ownership from CPU traffic and those protocol events; it does
   not sample the DUT's Directory state.
   A separate deterministic replacement test keeps the way predictor enabled
   and compares predicted L1 victims with accepted Put addresses/opcodes. The
   model also advances its L2 replacement pointer when an observed PutM returns
   a dirty line, matching the full-line write event that the RTL uses.
6. **Concurrent same-L2-set victim race.** Dense dual-core stress could make a
   live L2 victim overlap another Directory context in the same 512-set index.
   Victim invalidation removed the L1 owner while that context retained its old
   Directory snapshot; a later SnoopRead then received an invalidation ack
   instead of owner data. `DirectoryMshrBank` serializes same-set ownership
   requests while retaining four-context concurrency across distinct sets.
   Same-set Put bypasses that lock so an L1 replacement can complete and
   service an outstanding snoop. The MSHR bench checks ownership backpressure,
   Put bypass, and re-admission after grant commit; dense random replay stresses
   same-set dual-lane traffic.

### Application litmus scope (D01/D02)

`test_python_message_passing_litmus` and the 100-generation DATA/READY/ACK
test use three different cache lines. Each producer Store is completed through
the LSU driver before the next Store is issued. Their result demonstrates
coherence visibility under this explicit driver ordering. The testbench has no
real CPU pipeline, ISA fence, acquire/release instruction, or architectural
memory-model checker, so it must not be used to claim RVWMO or another CPU
memory-ordering guarantee.

The false-sharing A/B keeps the measured number of writes and configured
memory delays/backpressure equal. One case places each core's word in the same
64-byte line; the control places them in separate lines. Each workload is
preconditioned into S/S or per-core E ownership, respectively, and excludes
setup/final readback from the measured window. Reported latency and throughput
are Verilator simulation cycles, not physical clock frequency or silicon PPA.

### Commands

```bash
make coherence_python_verify
make coherence_axi_python_test
make coherence_stress
make coherence_dense_set_stress
make coherence_axi_backpressure
make coherence_rtl_mutation
make coherence_formal
PYTHONPATH=.:./dv python3 -m dv.coverage.coherence_gap_review
```

### Integrated recovery closure and remaining scope

The directed legal Directory, Snoop, MSHR backpressure, and replacement replay
paths are recorded as closed for their stated bounded scenarios in
[`docs/releases/v1.1_verification_backlog.md`](../releases/v1.1_verification_backlog.md).
Uncovered RTL branches remain visible in the source-linked LCOV review and are
not recast as functional coverage closure.
Three representative RTL defect investigations and their passing regressions
are documented in [`docs/case_studies/BUG_CASE_STUDIES.md`](../case_studies/BUG_CASE_STUDIES.md).

`coherence_verify` runs the component, formal, RTL, Python/Toffee, AXI, the
standard 4,000-operation stress sweep, and the dense same-set 4,000-operation
regression. Each stress target can also run independently for replay and local
debugging.

**Same-set stress:** nine read/write lines are placed in one L2 set while
dual-lane requests and memory backpressure are active. Directory allocation
serializes new ownership requests sharing that set, while Put requests bypass
the lock so L1 replacement can retire. Distinct sets can still use all four
contexts. This does not imply four-way same-set miss parallelism.

**Stale Upgrade recovery:** `test_python_stale_upgrade_recovers_after_peer_invalidation`
starts from an independently established S/S line, queues two competing
Upgrade requests, and checks that the second request is serviced as a
data-bearing GetM after the first core becomes the owner. The checker compares
the eight transferred owner beats, accepted request/Grant/Snoop ordering,
final data and Directory state, and protocol-error status. The mapped feature
is `stale_upgrade_recovery` in `dv/coverage/python_coherence_map.json`.

## Full-system 场景及计划 ID

原始基线来自 [冻结文档](https://github.com/cwu766485-ctrl/nutshell_cache/blob/0fae89a1d7f99d9eeaae5930292281291b023543/docs/dv/full_system_scenario_testplan.md)。

Status is about evidence at the integrated `CoherentCacheAxiSubsystem` top:

- **Verified**: this system-level scenario ran and its listed checker passed.
- **Partial**: part of the scenario ran, but a required dimension or checker is
  still missing.
- **Open**: no integrated-top test is claimed. Separate Block/Formal evidence
  does not silently close a system-level scenario.

The scenario IDs follow the full-system DV plan. A coverage ID is credited only
when the test observes the DUT event and its checker passes. Existing coverage
IDs are retained. The ten legal MESI transition bins are all marked required;
the six transitions missing from the earlier integrated slice are now sampled
only after the independent model, observed L1 metadata commit, and CPU
transaction checker agree.

| ID | Scenario / Feature | Sequence or testcase | Checker / observed evidence | Coverage IDs | Status and remaining gap |
| --- | --- | --- | --- | --- | --- |
| SC01 | Cold read/write; I→E, I→M; AXI refill | `test_dual_core_coherence_uses_axi_backing_memory`; `test_cold_store_silent_upgrade_and_remote_getm`; coverage-guided MESI prelude | AXI eight-beat refill, CPU data, observed GetM for a cold store, and I→E/I→M commits checked against the independent model | `FS.MESI.I_TO_E`, `FS.MESI.I_TO_M`, `FS.AXI.READ_BURST` | Verified for cold read and direct cold store |
| SC02 | Local hit/store; E→M/M write; byte mask | `test_cold_store_silent_upgrade_and_remote_getm`; `test_seeded_full_system_coherence` | E→M metadata commit and masked architectural data checked after completed CPU writes | `FS.MESI.E_TO_M`; CPU read/write bins | Verified for E→M and byte-mask data behavior; no dedicated latency bin |
| SC03 | Shared read; E/M→S and SnoopRead | `test_dual_core_coherence_uses_axi_backing_memory`; `test_cold_store_silent_upgrade_and_remote_getm` | Latest owner data, snoop observation, and both L1 commits compared with independent model | `FS.MESI.E_TO_S`, `FS.MESI.M_TO_S`, `FS.MESI.I_TO_S` | Verified for directed E/M sharing paths |
| SC04 | Shared upgrade; S→M and SnoopInvalidate | `test_cold_store_silent_upgrade_and_remote_getm`; random owner prelude | S→M requester commit and S→I peer invalidation commit checked after the CPU transaction completes | `FS.MESI.S_TO_M`, `FS.MESI.S_TO_I` | Verified for exercised upgrade paths |
| SC05 | Remote write / GetM from a remote owner | `test_cold_store_silent_upgrade_and_remote_getm`; coverage-guided MESI prelude | Directory GetM acceptance is observed; former E/M owner commit to I and new M owner state are checked against the independent model | `FS.MESI.E_TO_I`, `FS.MESI.M_TO_I`, `FS.MESI.I_TO_M` | Verified for E and M remote-owner transfers |
| SC06 | Same-line and same-address dual-core conflict / serialization | `test_same_line_dual_core_store_ordering_and_data`; `test_same_address_dual_core_store_serialization` | Same-line distinct-word stores are both read back; exact same-address stores advance the independent model in observed Directory acceptance order and check the final value against the last accepted writer | `FS.CONCURRENCY.SAME_LINE_DUAL_STORE`, `FS.CONCURRENCY.SAME_ADDRESS_DUAL_WRITE` | Verified for paired writes on this two-lane blocking interface |
| SC07 | Same-set replacement conflict | `test_apb_counters_writeback_and_reset_semantics`; `test_l1_replacement_putm_races_remote_snoop`; `test_live_l2_victim_back_invalidates_resident_l1` | Ten dirty addresses mapping to one L2 set force repeated L2 writeback; a fifth same-L1-set request forces a dirty L1 victim; a selected live L2 victim is checked for Core0 back-invalidation and subsequent refill | `FS.RACE.REPLACEMENT_PUTM_SNOOP`, `FS.AXI.WRITE_SERIALIZED`, `FS.L2.LIVE_VICTIM_SNOOP` | Verified for dirty L1/L2 replacement and inclusive back-invalidation of a resident clean sharer |
| SC08 | Different-set parallel misses / context progress | `test_dual_cold_misses_overlap_and_route_axi_responses`; scheduler target `SC08_SC14_DUAL_COLD_MISS_OOO` | Two AR IDs, peak two active refill MSHRs, reverse completion order and both returned data checked | `FS.MSHR.OCCUPANCY_2` | Verified for two simultaneous contexts; not four-context CPU traffic |
| SC09 | Dirty L1 eviction / PutM / owner data | `test_l1_replacement_putm_races_remote_snoop`; `test_apb_counters_writeback_and_reset_semantics` | Forced same-set replacement observes PutM, checks remote owner data, and checks dirty victim contents after backing-memory writeback | `FS.RACE.REPLACEMENT_PUTM_SNOOP`, `FS.AXI.WRITE_SERIALIZED` | Verified for dirty L1 victim and memory preservation |
| SC10 | Dirty/shared L2 victim / inclusive eviction | `test_apb_counters_writeback_and_reset_semantics`; `test_live_l2_victim_back_invalidates_resident_l1` | Dirty victims are checked through full AXI writeback and backing-memory data; a separate clean/shared victim is selected while still resident in Core0 L1, then snoop acceptance, L1 I commit, and a later Core0 AXI refill/data are checked | `FS.AXI.WRITE_SERIALIZED`, `FS.APB.COUNTER_WRITEBACK_RESET`, `FS.L2.LIVE_VICTIM_SNOOP` | Verified for dirty writeback and live inclusive back-invalidation; the resident-sharer case is clean, while dirty writeback is checked separately |
| SC11 | Snoop + Put race | `test_l1_replacement_putm_races_remote_snoop` | Concurrent peer GetS and owner same-set replacement observe PutM and Snoop accept/response in the same window; both CPU data results are checked | `FS.RACE.REPLACEMENT_PUTM_SNOOP` | Verified for dirty L1 replacement/Snoop race |
| SC12 | Owner Snoop concurrent with refill | `test_owner_snoop_overlaps_independent_memory_refill` | Core0 starts a delayed cold-line refill; Core1 then reads a different Core0-owned M line. The checker requires the cold-line AXI AR to remain outstanding through accepted owner Snoop/response, at least two active Directory contexts, both correct CPU values, and no protocol error | `FS.CONCURRENCY.SNOOP_WITH_REFILL` | Verified for the legal cross-line Snoop/refill overlap. An external-memory refill of the same line while an M owner exists is not a legal data-source path: the owner must supply the latest line |
| SC13 | AXI AR/R/AW/W/B stalls | Integrated refill, dirty writeback and error/reset tests; standalone AXI Adapter Python/Block tests | Integrated top checks AW and W source-side stalls, dirty AW/W/B lifecycle, BRESP error and reset cancellation; standalone adapter checks four IDs, out-of-order B and all five AXI channel stalls. Integrated top ties RREADY and BREADY high, so receiver-side R/B stalls are not reachable there | `FS.AXI.WRITE_SERIALIZED`, `FS.AXI.BRESP_ERROR`, `FS.AXI.WRITE_RESET_CANCEL` | Verified for reachable top-level paths plus adapter channel stress; integrated R/B receiver backpressure is explicitly out of scope |
| SC14 | AXI response reordering by ID | `test_dual_cold_misses_overlap_and_route_axi_responses`; `tests/axi/test_axi4_adapter_python.py::test_axi4_four_outstanding_bursts_id_ordering_and_backpressure`; integrated dirty writeback test | Integrated reads complete out of order across two IDs; integrated line engine writebacks serialize AW/W/B and check ID/address/beat association; adapter independently returns four write responses out of order | `FS.AXI.READ_OUT_OF_ORDER`, `FS.AXI.WRITE_SERIALIZED` | Verified at the adapter for write OoO and at the integrated top for its serialized write contract; no integrated B OoO is claimed |
| SC15 | Dual-core MMIO arbitration | `test_mmio_slave_byte_mask_and_apb_readonly_csr` | Paired distinct-address requests, request/response completion and register readbacks checked | `FS.MMIO.CORE_ARBITRATION`; optional `FS.CROSS.MMIO_TWO_CORE_ARB` | Verified for distinct-address pair; same-address arbitration is not tested |
| SC16 | MMIO + cache miss overlap | `test_mmio_request_overlaps_other_core_cache_miss`; cross-agent directed test | MMIO and cache data checked independently; observed event ordering confirms overlapping lifecycles | `FS.MMIO.CACHE_CONCURRENT`, `FS.CROSS.MMIO_WITH_CACHE_TRAFFIC` | Verified |
| SC17 | APB read while AXI refill is outstanding and CSR event/reset semantics | `test_mmio_request_overlaps_other_core_cache_miss`; `test_mmio_read_cache_miss_and_apb_miss_counter_overlap`; `test_apb_counters_writeback_and_reset_semantics`; `test_axi_bresp_error_fails_stop_on_dirty_victim_writeback` | APB overlap checks Miss count; event test checks exact Hit/Miss/Snoop/Completed deltas, positive access-cycle accumulation, dirty-writeback delta against accepted AXI writes, error status, and reset-to-zero for all CSR offsets | `FS.APB.READ_DURING_AXI`, `FS.APB.COUNTER_WRITEBACK_RESET`, `FS.CROSS.APB_WITH_AXI_TRAFFIC`, `FS.XAGENT.MMIO_READ_CACHE_MISS_APB_COUNTER`, `FS.CROSS.MMIO_READ_CACHE_MISS_APB` | Verified for event, error and reset semantics; 32-bit counter wrap/saturation is not tested |
| SC18 | CPU response backpressure/stability | Seeded random tests and directed full-system CPU driver | Driver holds response ready low and checks response valid/payload stability until handshake | CPU read/write bins | Partial: no dedicated Required stall bin or stall-duration cross |
| SC19 | Reset during active transaction; no stale response | Existing read/MMIO reset tests; `test_reset_cancels_integrated_axi_writeback_before_b`; APB counter reset test | Outstanding AXI read, MMIO response, dirty writeback and CSR counters are checked across reset; monitor epoch/cancel records and absence of stale response/completion checked | `FS.AXI.RESET_CANCEL`, `FS.AXI.WRITE_RESET_CANCEL`, `FS.MMIO.RESET_CANCEL`, `FS.APB.COUNTER_WRITEBACK_RESET`, `FS.CROSS.RESET_WITH_OUTSTANDING` | Verified for these transaction/reset points; exhaustive reset phase × channel matrix remains open |
| SC20 | AXI error and fail-stop | `test_axi_read_error_fails_stop_without_success_response`; `test_axi_bresp_error_fails_stop_on_dirty_victim_writeback` | Injected RRESP and BRESP errors are correlated to transactions; fail-stop/error status asserted and no successful CPU response is allowed | `FS.AXI.ERROR_RESPONSE`, `FS.AXI.BRESP_ERROR` | Verified for integrated read and write response errors |
| SC21 | CPU0 + CPU1 + MMIO + AXI + APB lifecycle overlap | `test_mmio_read_cache_miss_and_apb_miss_counter_overlap` | Both CPU lanes, delayed MMIO response, accepted AXI refill/eight R beats and APB read are observed in one run with cycle-order checks and independent data/counter checks | `FS.XAGENT.MMIO_READ_CACHE_MISS_APB_COUNTER`, `FS.CROSS.MMIO_READ_CACHE_MISS_APB` | Verified; R channel uses legal source `RVALID` gaps, not receiver backpressure |
| SC22 | Sustained mixed traffic | Default 10×100 and extended 20×500 seeded random tests | Data/coherence checker runs over CPU reads/writes, masks, pairs and response stalls; 20×500 passed | CPU and selected MESI bins | Partial: long run does not sustain randomized MMIO/APB/error traffic or all channel interactions |
| SC23 | Seeded four-agent CPU/MMIO/APB/AXI overlap | `test_seeded_cpu_mmio_apb_axi_overlap` (4 seeds × 6 operations) | Independent cache and MMIO reference checks, exact APB Miss counter, AXI ID/beat/data validation, observed MESI commits and MSHR/L2 events; checks MMIO accept < AXI AR < APB completion < final R beat < MMIO completion | `FS.STRESS.MIXED_CPU_MMIO_APB_AXI`, `FS.CROSS.MIXED_CPU_MMIO_APB_AXI`, `FS.APB.READ_DURING_AXI`, `FS.CROSS.APB_WITH_AXI_TRAFFIC` | Verified for the tested seed/operation set. CPU lane, read/write, byte mask, and response hold vary by seed; ARREADY stalls and source-side RVALID gaps are injected. Does not claim randomized reset or receiver-side AXI R backpressure |
| SC24 | Resource-aware same-set and distinct-set Snoop/refill timing | `test_seeded_same_and_distinct_l2_set_snoop_refill` (4 seeds; both set relations) | Independent returned-data checks; checks CPU request acceptance during refill, Directory/Snoop acceptance relative to refill end, all eight owner-data beats, M→S commit and no protocol error. Does not use the unqualified `same_set_conflict` probe as proof | `FS.RESOURCE.SNOOP_REFILL_SAME_L2_SET`, `FS.RESOURCE.SNOOP_REFILL_DISTINCT_L2_SET`; matching required crosses | Verified for tested seed/address set. Same-set requests enter Directory after refill retirement; distinct-set Snoop completes during refill. This is a bounded resource-aware experiment, not exhaustive set/way coverage |

### Current run commands

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_verify
make coherence_full_system_coverage
FULL_SYSTEM_RANDOM_SEED_COUNT=20 FULL_SYSTEM_RANDOM_OPERATIONS=500 \
FULL_SYSTEM_RANDOM_BASE_SEED=0x57E55 \
PYTHONPATH=.tooling:.:./dv:./tests python3 -m pytest -q \
  tests/full_system/test_full_system_random.py
```

The full-system coverage closure is scoped to Required entries marked
`implemented` in `dv/coverage/full_system_coverage_plan.json`; it is not full
SC01–SC24 closure and is not RTL source coverage. The integrated functional
closure includes checked state-aware transitions, seeded mixed-agent timing,
and the bounded resource-aware same/distinct-set experiment. The four-context MSHR
and four-ID write-response reordering claims remain at their independent
block/adapter scopes as described above; these totals do not imply four
concurrent CPU misses or integrated B reordering.
The default suite skips the saved-trace replay test when no replay trace is
provided; run `make coherence_full_system_replay_trace` separately to exercise
that path.

The complete evidence snapshot and unresolved scope are in
[`full_system_verification_results.md`](../archive/consolidation/dv/full_system_verification_results.md)
and `reports/full_system/`.

## 接口事务检查

原始基线来自 [冻结文档](https://github.com/cwu766485-ctrl/nutshell_cache/blob/0fae89a1d7f99d9eeaae5930292281291b023543/docs/dv/full_system_interface_transaction_matrix.md)。

| Interface | Producer → Consumer | Acceptance / completion | Backpressure | Reset behavior modeled in this slice | Error boundary |
| --- | --- | --- | --- | --- | --- |
| CPU lane 0/1 | CPU Agent → subsystem; subsystem → CPU Agent | Request and response each require their own `valid && ready`; response matching uses lane/address/write | Independent lane request delay and response ready through the driver | Reset tests cancel delayed AXI/MMIO calls, clear active requests, and check no stale response | CPU-visible fail-stop is checked for AXI RRESP error; other error recovery remains open |
| AXI AR/R | Adapter → backing-memory slave | AR handshake creates an ID context; eight R beats complete at accepted `RLAST` | AR READY is stalled by the slave; R response pacing can insert source-side `RVALID` gaps. `CoherentCacheAxiSubsystem` holds `RREADY` high outside reset, so receiver-side R backpressure is not reachable at this top and remains an Adapter Block test. | AXI agent clears active contexts when reset is observed; memory contents persist | Integrated RRESP fail-stop is tested; other error/recovery combinations remain open |
| AXI AW/W/B | Adapter → backing-memory slave | AW allocates a write; W is consumed in AW order because AXI4 has no WID; B retires the matching ID after eight accepted beats | AW/W READY and B production/consumer READY are independently scheduled | Outstanding AW/W/B contexts are cleared on reset; full system cancellation checker remains planned | Optional BRESP error injection is present in agent configuration; integrated recovery is not yet closed |
| MMIO request/response | Subsystem → MMIO Agent | Request handshake, then a single untagged response handshake | Request READY delay and response-valid delay / response READY stall are modeled | Integration test cancels a delayed response on reset and checks no stale completion | Current interface has no error response field; do not invent one |
| APB3 | APB Agent → CSR | Setup (`PSEL && !PENABLE`), access (`PSEL && PENABLE`), completion at `PREADY` | Bounded wait for `PREADY` | APB reset during access and full CSR reset semantics need dedicated tests | Read-only write and unmapped address return `PSLVERR`; `PWDATA` is absent from product interface |

### AXI transaction checks

- AR/AW must be aligned 64-byte incrementing bursts with `LEN=7`, `SIZE=3`.
- The burst must not cross a 4 KiB boundary.
- Read IDs remain unique until the final beat retires; responses can interleave
  by ID while each ID's beat order remains monotonic.
- W beats are never interleaved across AW transactions and `WLAST` is asserted
  only on beat seven.
- R/B payloads are retained while the corresponding READY is low.
- Backing-memory updates merge accepted WSTRB lanes, allowing later reads to
  observe writes after writeback.

These checks apply to the new Python/Toffee integrated-top agent. Existing
adapter-only AXI regression remains a separate checker and scope.

## Full-system 逐场景追溯

原始基线来自 [冻结文档](https://github.com/cwu766485-ctrl/nutshell_cache/blob/0fae89a1d7f99d9eeaae5930292281291b023543/docs/dv/verification_traceability_matrix.md)。

This matrix records evidence from the integrated Python/Toffee environment and
keeps it separate from raw Verilator RTL coverage. A checked functional or
cross bin requires observed monitor events and an independent checker pass.

Evidence baseline: source SHA `92d6373cf1bb25e3efe8a82bba9c6dde162de5e9`,
local regression snapshot 2026-11-08. The report-only candidate commit and its
GitHub Actions status are recorded separately in
[`final_verification_report.md`](../archive/consolidation/dv/final_verification_report.md).

### CR01–CR10 checked scenario instances

| ID | Scenario | Checked evidence | Status and remaining scope |
| --- | --- | --- | --- |
| CR01 | Dirty owner transfer × independent refill × APB | Directed overlap at cycle 163, four correlated transactions, independent MESI/data/Directory/MSHR and APB count checks; also exercised by mixed-agent seeds. | **Verified instance**; randomized address/stall breadth remains open. |
| CR02 | Shared upgrade × MMIO pending | Seed 49154, checked overlap at cycles 90–92 and MMIO/cache response checks. | **Verified instance**; broader timing and address variation open. |
| CR03 | Dirty L1 victim × AXI writeback stall | Seeds 49155 and 49411; victim/PutM and AXI AW/W/B events checked under writeback stall. | **Verified instances**; longer stall and alternate core variants open. |
| CR04 | Dirty L2 victim × Snoop × APB | Seeds 49156 and 49412; dirty-owner data, victim reclaim, Snoop and APB events correlated. | **Verified instances**; additional victim ways and stall combinations open. |
| CR05 | Same-set Directory conflict × AXI stall | Seeds 49413 and 49415; same-set conflict, AR stall and refill lifecycle checked. | **Verified instances**; wider resource-pressure sweep open. |
| CR06 | Dual cold miss × out-of-order AXI R × APB | Seed 49158; two refill contexts overlap and first two AXI R responses complete in reverse order with ID/data routing checks. | **Verified instance**; repeated response permutations open. |
| CR07 | Hit-under-miss × remote Snoop | Directed overlap cycles 67–78, five correlated transactions; checker verifies independent pending miss and remote-owner Snoop/data transfer. | **Verified instance**; randomized addresses/stalls open. |
| CR08 | Reset × Directory/Snoop pending | Seeds 59248–59251 and stress seeds 59248–59267 exercise pending Directory/Snoop reset epoch and recovery. | **Verified instances**; all reset phases and interface combinations are not exhaustive. |
| CR09 | AXI error × fail-stop × reset | Seeds 59248–59251 and stress seeds 59248–59267 inject read error beats, check no false success, reset and retry. | **Verified instances**; write-channel and all error-beat positions are not exhaustive. |
| CR10 | Ownership ping-pong × MMIO/APB | Seeds 49168 and 49424; ownership transitions and MMIO/APB activity checked by the independent model. | **Verified instances**; broader ping-pong depth and timing open. |

These statuses close the named checked instances, not the Cartesian product of
all Core, address, response-order, stall, error and reset combinations.

### Feature and interface traceability

| Requirement | Testpoint / sequence | Observation | Independent checker | Coverage / status |
| --- | --- | --- | --- | --- |
| Cold cacheable read and AXI refill | `FS-D01`, `test_dual_core_coherence_uses_axi_backing_memory` | CPU handshake, AXI AR/R ID and beats, L1/Directory commits | Backing memory, AXI protocol and MESI/data scoreboards | Required MESI/AXI bins; verified |
| MESI transitions and remote-owner data | `SC01–SC05`, seeded state-aware sequences | GetM, Snoop, owner data and metadata commits | Independent MESI/data model and Directory consistency checker | Required planned transitions; verified for exercised paths |
| Same-address dual-store ordering | `SC06`, `test_same_address_dual_core_store_serialization` | Directory acceptance order and both responses | Acceptance-ordered memory model and final readback | `FS.CONCURRENCY.SAME_ADDRESS_DUAL_WRITE`; verified |
| Paired same-set cold misses | `test_paired_cold_miss_same_set_uses_directory_accept_order` | CPU/Directory accept, AXI IDs/refills and response order | Request-order/data checker | `FS.CROSS.PAIRED_MISS_ORDERING`; verified |
| Repeated paired replacement | `test_repeated_paired_misses_replace_one_l2_set` | Four victim choices over two rounds | Victim-way, invalidation, data and readback checker | `FS.CROSS.PAIRED_SAME_SET_REPLACEMENTS`; verified |
| Refill MSHR lifecycle / out-of-order AXI R | `SC08`, paired-miss tests | Allocation/retirement, AXI ID/beat correlation; peak two active system refills | Per-ID data and lifecycle checker | `FS.MSHR.OCCUPANCY_2`, `FS.AXI.READ_OUT_OF_ORDER`; verified; CPU lanes remain blocking |
| Four Directory contexts | `DirectoryMshrBank` block tests and formal harness | Four contexts, transfer-start backpressure, reset cancellation | Block lifecycle assertions/checker and bounded formal | Block scope only; not four concurrent CPU misses |
| L2 live victim / dirty owner writeback | `SC07/SC10`, dense-set tests | Victim snoop, directory clear, owner beats and memory writeback | Independent directory/data model and memory readback | L2 victim/writeback bins; verified for directed cases |
| Hit-under-miss on instrumented subsystem top | `hit_under_miss_coverage.svh` in `CoherentCacheSubsystem_tb` | Pending cold miss, resident hit response, distinct transaction IDs, 3-cycle response stall, then miss completion | Data/response checker checks both values and response stability | Main subsystem raw LCOV: related source lines 419–422 and 425–427 hit; remaining zero-count branch/points stay open |
| Hit-under-miss in AXI wrapper | `tests/full_system/test_hit_under_miss_axi.py` | ID wrap/stall, remote Snoop while another line is pending, reset cancellation | CPU/AXI ID and data correlation, reset epoch and response checker | H-u-M AXI functional tests; verified; separate raw dataset |
| Four-agent traffic and recovery | Seeded CPU/MMIO/APB/AXI, reset and AXI error tests | Accepted protocol events, overlap intervals, reset epochs and response IDs | Independent reference data/MESI/MMIO/APB models plus AXI checker | Full-system checked functional/cross plan; 53/53 and 35/35 |
| APB CSR counter semantics | `test_apb_counters_writeback_and_reset_semantics` | APB read/write, event deltas and reset | Expected event-counter deltas | Tested semantics verified; complete wrap/saturation space remains open |
| Raw RTL line/branch/toggle/FSM | `make coherence_coverage_audit` | Instrumented source points per elaborated top | Manifest and point-level matrix | Separate datasets; no cross-top sum or Python substitution |

### Contract and limitations

- The CPU wrapper has two packed request lanes and no externally supplied
  request tag. A resident hit can respond before a different pending miss, as
  tested by Hit-under-Miss; arbitrary completion reordering is not specified.
- Full-system coverage uses `dv/coverage/full_system_coverage_plan.json`.
  Coherence block Python bins, full-system bins, block SV results, formal
  properties, and raw Verilator points have different denominators and are not
  added together.
- The stress campaign contains 280 passing environments. Its generated CSV
  records per-seed configuration, observed events and checked-bin deltas.
- A controlled checker expected-data mismatch on seed 61857 was captured and
  replayed on RTL. The operation reducer preserved the legal owner-store
  prelude and reduced the trigger trace from five operations to two. It is
  operation-level reduction, not general cycle-by-cycle interleaving
  minimization.
- Raw RTL coverage remains OPEN: the primary subsystem dataset has 148 missed
  executable lines, 88 missed branches, 24 missed extracted FSM states and 41
  missed extracted FSM arcs. See the raw-run inventory and closure matrix.

### Reproduction

Run from the repository root with the repository tool environment:

```bash
source scripts/env.sh
make COHERENCE_JOBS=2 coherence_verify
make COHERENCE_JOBS=2 coherence_full_system_verify
make COHERENCE_JOBS=2 coherence_hit_under_miss
make COHERENCE_JOBS=2 coherence_full_system_cross_closure
make COHERENCE_JOBS=2 coherence_full_system_stress
make COHERENCE_JOBS=2 coherence_coverage_audit
make COHERENCE_JOBS=2 coherence_full_system_evidence_gate
make COHERENCE_JOBS=2 coherence_full_system_replay_closure
```


## V1.4 Soft IP 与 SRAM 抽象新增验证义务

| Req ID | 验证目标 | 验证方式与脚本 | 验收准则 | 证据入口 |
| --- | --- | --- | --- | --- |
| `SRAM-01` | `SramSpWrapper` 1 周期同步读、`!en` 保持、字节写掩码及无复位契约 | `dv/blocks/sram_sp_wrapper/` 联合 Behavioral / FPGA BRAM / TSMC28 真实宏锁步比对（2000+ 随机操作） | 0 失配 | [vcs_regression_summary.csv](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| `SRAM-02` | `MesiL1Array` 4 客户端单端口仲裁与 1-word 停顿保持；`SharedL2DirectoryArray` Per-Way 仲裁与 `line_wr_written_beats_q` 写后读保护 | `MesiL1Array_tb`、`SharedL2DirectoryArray_tb`、`DualL1MesiCluster_tb`（VCS） | 全部定向抢占/重叠/反压测试通过 | [vcs_regression_summary.csv](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| `IPTOP-01` | 唯一对外顶层 `NutShellCacheIpTop` 端口、低有效复位 `rst_n`、AXI4/APB3/MMIO 与 3 种 SRAM 后端全系统互操作 | `dv/blocks/nutshell_cache_ip_top/`（VCS + SVA，Behavioral / FPGA BRAM / TSMC28） | 3/3 PASS，0 SVA 违例 | [vcs_regression_summary.csv](../../reports/v1.4/dv/vcs_regression_summary.csv) |
| `VCF-01` | 仲裁器、APB3 CSR、AXI4 Adapter 与同步 SRAM 子系统（SWMR / Inclusion / No Fatal Error）形式化性质 | `bash scripts/run_v14_vc_formal.sh`（VC Formal V-2023.12-SP2） | 29 条断言 0 Falsified | [vc_formal_summary.md](../../reports/v1.4/formal/vc_formal_summary.md) |
| `LINT-01` | Soft IP 顶层与 SRAM 包装器 RTL 质量、单时钟/单同步复位完整性 | `bash scripts/run_v14_spyglass.sh`（SpyGlass V-2023.12-SP1 `rtl_handoff`） | 6/6 目标 0 Fatal, 0 Error | [spyglass_audit_summary.md](../../reports/v1.4/spyglass/spyglass_audit_summary.md) |

## V1.6 之后的并发收敛义务

并发组合（多 Miss、Directory Context、MSHR、Snoop、替换、MMIO/APB、错误与复位）的验证义务由 [并发收敛 Testplan](../dv/ai_assisted_concurrency_closure_testplan.md) 定义，共 R01–R06 六族 119 个测试点。逐点状态、证据计数器和缺口见 [追溯矩阵](../dv/concurrency_traceability.csv)，执行命令为 `make coherence_concurrency_all`。
