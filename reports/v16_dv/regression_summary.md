# V1.6 DV Regression Summary

| Target | Result |
| --- | --- |
| `doctor` | PASS |
| `coherence_v16_block_audit` | PASS |
| `coherence_coverage_audit` | OPEN |
| `coherence_python_sva` | OPEN |
| `coherence_formal` | OPEN |
| `coherence_formal_system` | OPEN |
| `coherence_rtl_fsm_gate` | OPEN |
| `coherence_verify` | OPEN |
| `coherence_full_system_coverage` | OPEN |
| `coherence_full_system_cross_closure` | OPEN |
| `coherence_full_system_stress` | OPEN |
| `coherence_full_system_evidence_gate` | OPEN |
| `coherence_full_system_replay_closure` | OPEN |
| `coherence_hit_under_miss` | OPEN |
| `coherence_python_litmus` | OPEN |

| Targeted profile | Stimulus | Result |
| --- | --- | --- |
| `v16_counter_boundary` | whitebox | PASS |
| `v16_axi_decerr` | fault | PASS |
| `v16_secondary_grant_fault` | fault | PASS |
| `v16_fault_status` | fault | PASS |
| `v16_replacement_fault` | fault | PASS |
| `v16_core1_stale_put` | natural | PASS |
| `v16_checked_addresses` | natural | PASS |
| `v16_secondary_writeback` | natural | PASS |
| `axi_seed_6699` | natural | PASS |
| `axi_seed_24301` | natural | PASS |
| `axi_seed_12648430` | natural | PASS |
| `axi_seed_195936478` | natural | PASS |
| `axi_seed_219540062` | natural | PASS |
| `axi_existing_directed` | mixed | PASS |
| `shared_line_engine` | mixed | PASS |

## Independently executed diagnostics

| Run | Outcome |
| --- | --- |
| V1.6 integrated system with the existing Picker-generated Verilator wrapper | 62 passed, 8 failed, 1 skipped |
| AXI/APB/MMIO cross suite | 16 passed, 5 failed |
| Standalone controlled-failure replay | 1 passed |
| SVA benchmark V3 and blocking MP litmus | Reproduced the CPU response hold assertion on both cores in separate tests |
| Hit-under-miss response backpressure | Passed after the CPU Checker selected the correct packed data lane |
| Component SBY on the same product RTL | 7 obligations passed in the prior verified run. Latest-fingerprint campaign in progress |
| Full stress, native FSM / RTL-derived FSM and system formal | Launched. Final status pending at this evidence snapshot |

The direct integrated suite used the existing Picker-generated wrapper with identical product RTL. Its raw functional and cross observations are in [functional_gap_matrix.csv](functional_gap_matrix.csv). Faults and failed checkers are described in [rtl_findings.md](rtl_findings.md).
