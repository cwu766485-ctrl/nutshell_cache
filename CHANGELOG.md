# Changelog

All notable changes to the NutShell MESI Cache Subsystem are documented in this file.

## [v1.6.1 DV release] — 2026-12-12 (Tag `v1.6.1`, branch `dv/v1.6-concurrency-closure`)

- `release_check.py` PASS on tested commit `3392936` (CI run 48917275111): Line 1280/1280, Branch 793/794 (approved `LineMemoryAxi4Adapter.sv:368 else`), Toggle Raw 41166/43808 with the unhit set equal to `docs/toggle_review_v1.6.csv`, RTL-derived FSM CLOSED. Package: `reports/release_v1.6.1/`. The V1.6 package and tag are unchanged. ASIC LEC/STA/power sign-off has not been re-run on the V1.6.1 RTL.

- Added the concurrency-closure testplan and six random families R01–R06 (`tests/full_system/test_*_random.py`, `make coherence_concurrency_all`): outstanding saturation, non-blocking mix, MESI/Directory contention, replacement/refill, cross-agent chaos (CPU/MMIO/APB/AXI) and error/reset/recovery; 100 seeds each pass. Traceability of 119 R IDs + CR01–CR10 in `docs/dv/concurrency_traceability.csv`.
- Removed the original single-L1 NutShell cache and everything that only served it: `rtl/legacy_l1/` and `rtl/Cache.files.f`, `tests/l1/` and `tests/base_test.py`, the SimpleBus agents/protocol/transactions, the single-L1 reference model, scoreboard, protocol checkers, functional coverage collector and waivers, `dv/testbench/`, the single-L1 formal harnesses and Stage3 mutation runner, the DCache/CPU-microbench/CoreMark benchmark and results, and the unused `src/` copy. `make test/benchmark/report/gen_dut/wave` are gone; `make formal` now aliases `coherence_formal`. Checker fault injection keeps its 6 subsystem/generic cases (was 9). Everything removed is available at tag `v1.6`.
- Cleaned up documentation: removed 32 redirect stubs, the duplicated course material and the 12-06 audit snapshots; updated README/CHANGELOG/verification reports for the V1.6 release.
- Fixed BUG-R05-001 in `rtl/interconnect/CpuMmioRouter.sv`: with a same-core MMIO pending, a cache response was presented with the MMIO address/txn ID (wrong data, duplicate response). The router now hides same-core cluster responses while MMIO is pending and admits MMIO only when no cluster response is visible. RTL changed after v1.6: coverage and ASIC sign-off must be re-run.
- Split the 700-line `Makefile` into `mk/{formal,sv,python,full_system,coverage,concurrency}.mk` (included from the root `Makefile`; `make -n` output of all 82 targets unchanged); `mk/` is part of the release/evidence source fingerprints.
- R01 now uses the shared `concurrency_common.Scheduler`/`WordModel` (adds SWMR and per-source error reporting); R05 adds the directed template `test_r05_mmio_under_four_busy_mshrs` for R05.02, which shows MMIO is not admitted while the issuing core has two refills in flight (peak 3 MSHRs with MMIO pending) — R05.02 is recorded as structurally unreachable under the current RTL (owner-approved 2026-12-11).

## [v1.6 DV release] — 2026-12-09 (Tag `v1.6`, package `509f040`)

- Closed V1.6 coverage under the v1.3.2 policy: Line 1280/1280, Branch 793/794 (one owner-approved unreachable branch, `LineMemoryAxi4Adapter.sv:368`), Toggle raw 41166/43808 with 2600 constant and 42 owner-approved points (`docs/toggle_review_v1.6.md`), RTL-derived FSM CLOSED. `scripts/release_check.py` PASS on `2069c20`; package in `reports/release_v1.6/`.

## [v1.6] — 2026-12-08 (`nutshell_v1.6_asic_lec_power`, Formality LEC & PrimeTime PX Power Signoff)

- Added 3-stage compositional Synopsys Formality LEC flow (`scripts/asic/fm_lec_{l2_meta_way,l1_array,top}.tcl`, `scripts/run_v16_fm_lec.sh`) and 10× `TS1N28HPCPL2SVTB4096X64M4MWBASO` black-box pin/tie-off auditor (`scripts/audit_sram_blackbox.py`), passing both V1.5 Baseline and V1.6 Clock-Gated netlists (`0` failing, `0` aborted).
- Added 8-workload cache/coherence power testbench (`dv/blocks/v16_power_workloads/tb/V16PowerWorkload_tb.sv`), zero-delay GLS SAIF + `vcd2saif` generator (`scripts/run_v16_power_saif.sh`), and PrimeTime PX averaged-mode profiler (`scripts/asic/pt_px_power.tcl`, `scripts/run_v16_pt_px.sh`, `scripts/parse_v16_power.py`) achieving `100.00%` net/cell SAIF annotation (`1,121,599 / 1,121,599` nets).
- Added cycle-identical enable guards in `rtl/bus/apb/CachePerformanceCsr.sv` and 3-stage clock-gated DC synthesis (`scripts/asic/dc_synth_cg*.tcl`, `scripts/run_v16_cg_opt.sh`): inserted `6,416` ICGs gating `129,698 / 130,153` (`99.65%`) registers while explicitly excluding `DirectoryController`, `MesiL1SnoopArbiter`, and `CoherenceRequestArbiter` instances (`8` cells). Reduced `tt0p9v25c` (`250 MHz`) total power by **`87.96%–92.11%`** (`idle`: `101.80 → 8.03 mW`; `mixed_random`: `105.40 → 12.40 mW`) and cell area by `5.08%` (`1,313,603 → 1,246,849 μm²`).
- Re-signed off Post-CG Formality LEC, 5-Corner `250 MHz` PrimeTime STA (`0` Setup violations across all 5 corners, [scripts/run_v16_pt_sta_cg.sh](scripts/run_v16_pt_sta_cg.sh)), and VCS+SVA `30/30 PASS` regression, consolidated in [V1.6 LEC & Power Report](reports/v1.6/v1.6_lec_power_report.md).

## [v1.4] — 2026-12-06 (`nutshell_v1.4_soft_ip_preparation`, Soft IP Preparation & SRAM Abstraction)

- Added canonical flat external Soft IP top [`NutShellCacheIpTop`](rtl/top/NutShellCacheIpTop.sv) (`clk`, active-low synchronous `rst_n`, `cpu0_*`/`cpu1_*`, `mmio_*`, full AMBA AXI4 `m_axi_*`, AMBA APB3 `s_apb_*`, `fatal_error`/`protocol_error`/`error_status`) and `rtl/NutShellCacheIp.files.f`.
- Added technology-independent single-port synchronous SRAM wrapper layer (`rtl/sram/SramSpWrapper.sv`, `SramSpBehavioral.sv`, `SramSpTsmc28.sv`, `SramSpFpgaBram.sv`) mapping the 320 KiB L1+L2 data arrays onto 10 × `4096x64` macros (`TS1N28HPCPL2SVTB4096X64M4MWBASO` for TSMC 28nm HPC+).
- Converted `MesiL1Array` and `SharedL2DirectoryArray` data storage from flip-flops to synchronous `SramSpWrapper` banks with 4-client single-port arbitration, 1-word stall hold registers, and L2 per-beat `line_wr_written_beats_q` owner-overlap hazard protection while preserving zero-penalty 2-cycle L1 read hits.
- Fixed `CachePerformanceCsr.sv` `count2` return-width lint (`W416`), added `ifndef SYNTHESIS` guards for simulation assertions in `CoherentCacheSubsystem.sv`, and cleaned `line_align` width handling in `CoherenceProtocol.sv`.
- Verified **30/30 PASS** in Synopsys VCS + SVA (`scripts/run_v14_vcs_regression.sh`) across Behavioral, FPGA BRAM, and real TSMC 28nm Verilog macro models; **0 falsified** across 5 VC Formal FPV targets (`reports/v1.4/formal/vc_formal_summary.md`); **0 Fatal / 0 Error** across 6 SpyGlass Lint/CDC/RDC goals (`reports/v1.4/spyglass/spyglass_audit_summary.md`).
- Re-measured V1.4 synchronous SRAM performance benchmarks (`benchmarks/results/v14_sram_benchmark.{json,csv}` and `axi_top_benchmark_v3_v14_sram.{json,csv}`).
- Consolidated V1.4 & v1.3.2 documentation under `docs/` with [Specification](docs/design/SPECIFICATION.md), [Integration Guide](docs/design/INTEGRATION_GUIDE.md), and [V1.4 Sign-Off Report](reports/release_v1.4/v1.4_signoff_report.md).

## [v1.3.2] — 2026-12-04 (`v1.3.2_dv_release`)

- Moved to the standalone `nutshell_cache` repository; based on the performance-optimized v1.3 RTL.
- Fixed a deadlock between an L2-victim eviction and the owner L1's Put of the same line (stale Put handling).
- Fixed a false protocol error when an L2-victim eviction invalidates a line whose Upgrade is still queued.
- Added [directed CPU-traffic races](docs/case_studies/BUG_CASE_STUDIES.md) for both bugs; the PutM race hangs on the pre-fix RTL.
- Split the white-box and fault-injection block of the subsystem testbench: its largest compile unit drops from 9.4 GB to 4.9 GB of memory.
- Subsystem testbench builds generate and compile in separate steps; peak build memory with two jobs drops from over 12 GB to 4.2 GB.
- `coherence_dense_set_stress` raised to 50 seeds x 400 operations, which reproduces both bugs on v1.3.
- Added `scripts/coverage_union.py` and the [v1.3.2 coverage report](docs/coverage_v1.3.2.md): line 1157/1157, branch 709/710, FSM closed, toggle 32806/35328.
- Added random scoreboarded traffic for the AXI adapter and the L2 array, and an APB read-data check of every counter bit.
- Grouped all 2522 unhit toggle points with reasons in the [toggle review](docs/toggle_review_v1.3.2.md): 2396 constant, 126 not exercised; approved by the project owner on 2026-12-04.
- Added the v1.3.2 release package in `reports/release_v1.3.2/`, checked by `scripts/release_check.py`. `reports/final/` remains the v1.3 evidence; its gate requires every dataset to close on its own and stays OPEN.

## [v1.3 integration RC] — 2026-12-02

- Added checked AXI response reordering, dirty writeback and refill overlap, response cancellation on reset, all-set replacement, and APB/MMIO address and data sweeps.
- Exercised permission and error routing through every Directory MSHR context.
- Refreshed the eight independent coverage datasets and bound structural proof proposals to canonical point IDs.
- Restored the original educational Cache package alongside the MESI Cache project.
- Isolated the coherence, per-instance FSM, and full-system CI campaigns following a runner shutdown.
- Release review remains open. Historical evidence is in the [coverage report](reports/final/final_coverage_report.md) and [regression summary](reports/final/final_regression_summary.md).

## [v1.3-rc1] — 2026-12-01 (Release Candidate — `final-dv-signoff`)

### Frozen Product RTL
- Product RTL functionality frozen at v1.3 (18 product RTL sources in `rtl/Coherence.files.f`, Source Fingerprint `624c86272c6ef7a9aaa0b0cd45d94759c03f5aa308aca9f667d05658dbb765d0`, frozen commit `488a85cd05d124f6f3c08a8cf4de6611411e5d18`).

### Coverage Authenticity & Build Separation (WP1–WP4)
- **WP1 Authenticity Audit**: Reconciled Round 5 (2026-11-23) vs Round 28 / v1.3 denominators, distinguishing LCOV source-line records (`1024 → 1053`, 100.0% hit) from Verilator native basic-block `t line` points (`302 → 289`, 100.0% hit) and accounting for L1 module consolidation and `DirectoryController` FSM extraction delta.
- **WP2 Force & Fault Injection Review**: Audited all 69 subsystem test blocks (0 unreleased `force` signals), added `+natural_only` isolation mode to `coverage_gap_cases.svh` and `backpressure_cases.svh`, and added post-reset functional read/write recovery checks to `illegal_state_cases.svh` and `protocol_error_cases.svh`.
- **WP3 Build Separation**: Eliminated wildcard `reports/coherence/*.dat` cross-build merges in `Makefile`; separated datasets into `datasets/natural` (Pure Natural, zero internal `force`: Line `240/289`, Branch `547/632`, Toggle `26781/29838`, FSM State `12/14`, FSM Arc `4/12`), `datasets/fsm` (FSM-Clean: Line `287/289`, Branch `631/632`, Toggle `27668/29838`, FSM State `14/14`, FSM Arc `12/12`), and `datasets/whitebox_fi` (Full White-box + Fault Injection: Line `289/289`, LCOV `1053/1053`, Branch `632/632`, Toggle `27668/29838`).
- **WP4 Toggle Waiver Closure**: Extracted all 2,170 remaining DUT toggle points into `reports/final/coverage_waivers.csv` (`2,151 PENDING_REVIEW` structural unreachables + `19 OPEN_NOT_WAIVED` potentially reachable gaps; 0 self-approved waivers).

### Final Regression, Repository Cleanup & Release Artifacts (WP5–WP7)
- **WP5 Frozen Regression**: All 8/8 `make COHERENCE_JOBS=2 coherence_release_regression` gates PASSED on identical Source Fingerprint (`coherence_verify`, `coherence_full_system_verify`, `coherence_hit_under_miss`, `coherence_full_system_cross_closure`, `coherence_full_system_stress` 280/280 seeds, `coherence_coverage_audit`, `coherence_full_system_evidence_gate` 53/53 bins & 35/35 crosses, `coherence_full_system_replay_closure`); Formal 9/9 PASS; Litmus 20/20 PASS; RTL Mutation 4/4 caught; Benchmark v4 24/24 rows validated.
- **WP5 Release Gate**: `coherence_release_gate` unit tests 18/18 PASS; fail-closed gate decision remains `OPEN` pending independent human waiver review (**Release Candidate** status preserved).
- **WP6 Repository Upgrade**: Promoted `nutshell_cache/` to repository root with `constraints/`, `reports/final/`, `reports/archive/`, and scope-split `dv/blocks/coherent_cache_subsystem/tb/include/{legal,whitebox,fault_injection,reset,common}/`; archived historical round artifacts; verified `.github/workflows/coherence.yml`.
- **WP7 Deliverables**: Generated `final_coverage_report.md`, `coverage_waivers.csv`, `coverage_scope_manifest.json`, `fsm_transition_matrix.csv`, `final_regression_summary.md`, `cleanup_manifest.csv`, `release_manifest.json`, and `SHA256SUMS` under `reports/final/`.

## [v1.2] — 2026-11-28
- Completed RTL performance optimization Rounds 2–5 (L1 secondary read miss, independent per-core L2 grant ports, critical-word-first, owner→requester overlap).
- Added Litmus memory-ordering suite (10 families × 2 modes), SVA invariants (`dv/sva/`), subsystem SWMR BMC formal proof, and bare-metal RV64IM workload trace replay.

## [v1.1] — 2026-11-10
- Added integrated full-system AXI4/MMIO/APB Toffee verification environment, strict evidence gate, controlled failure replay closure, and fail-closed RTL release gate infrastructure.

## [v1.0.1] — 2026-10-29
- Initial dual-L1 MESI coherent cache subsystem with shared inclusive L2/Directory, AXI4 line memory adapter, APB CSRs, and Benchmark v4 baseline.
