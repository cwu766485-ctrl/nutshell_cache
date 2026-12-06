# NutShell Cache IP V1.4 — VC Formal (FPV) Verification Summary

- **Tool**: Synopsys VC Static / VC Formal `V-2023.12-SP2` (`vc_static_shell`, `FPV` appmode)
- **Harnesses & TCL**: [vcf_harnesses.sv](file:///home/ray/workspace/nutshell_cache/scripts/formal_vcf/vcf_harnesses.sv), [run_v14_vc_formal.sh](file:///home/ray/workspace/nutshell_cache/scripts/run_v14_vc_formal.sh)
- **Overall Result**: **29 assertions checked across 5 formal targets — 20 Proven, 9 Bounded (depth 15–32 cycles), 0 Falsified, 3/3 Cover properties hit.**

| Target | Harness Top | Assertions | Proven | Bounded (Depth) | Falsified | Covers Hit | Report |
|---|---|---:|---:|---:|---:|---:|---|
| `arbiter_req` | `VcfReqArbTop` (`CoherenceRequestArbiterCore`) | 5 | 5 | 0 | **0** | N/A | [arbiter_req.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/arbiter_req.rpt) |
| `arbiter_snoop` | `VcfSnoopArbTop` (`MesiL1SnoopArbiter`) | 5 | 5 | 0 | **0** | N/A | [arbiter_snoop.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/arbiter_snoop.rpt) |
| `apb_csr` | `VcfApbCsrTop` (`CachePerformanceCsr` + `ApbSlaveSva`) | 5 | 5 | 0 | **0** | N/A | [apb_csr.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/apb_csr.rpt) |
| `axi4_adapter` | `VcfAxi4Top` (`LineMemoryAxi4Adapter` + `Axi4MasterSva`) | 9 | 5 | 4 (depth 15–29) | **0** | 3 / 3 | [axi4_adapter.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/axi4_adapter.rpt) |
| `subsystem_swmr` | `VcfSubsystemTop` (`CoherentCacheSubsystem` `L1_SETS=2, L2_SETS=2` + `SramSpWrapper` + `CoherenceInvariantsSva`) | 5 | 0 | 5 (depth 31–32) | **0** | N/A | [subsystem_swmr.rpt](file:///home/ray/workspace/nutshell_cache/reports/v1.4/formal/subsystem_swmr.rpt) |
| **Total** | — | **29** | **20** | **9** | **0** | **3 / 3** | — |

## Key Formal Properties Verified
- **Request & Snoop Arbiters**: Mutual exclusion (`a_no_dual_ready`), round-robin fairness (`a_rr_fairness`), valid conservation (`a_valid_match`), same-line snoop priority (`a_same_line_snoop_wins`), CPU lock blocking (`a_cpu_lock_blocks_same_snoop`).
- **APB3 CSR**: `PREADY` only in access phase, `PSLVERR` on writes and unmapped offsets, `PRDATA == 0` when idle.
- **AXI4 Master Adapter**: AXI4 `AR`/`AW` 8-beat 64-bit INCR burst legality, `AR` stability (`a_ar_hold`), full `WSTRB` (`a_w_full_strobe`), read outstanding bound (`a_rd_outstanding_bound`), plus bounded checks up to depth 29 on `WLAST`, `W`/`AW` hold, and write outstanding bound.
- **Coherent Subsystem (V1.4 Synchronous SRAM)**: `a_swmr` (Single-Writer / Multiple-Reader), `a_inclusion` (L2 inclusivity), `a_dir_tracks_copy`, `a_dir_owner_of_exclusive`, and `a_no_fatal_error` verified to bounded depth 31–32 cycles with 0 falsifications.
