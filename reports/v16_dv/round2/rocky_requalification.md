# Rocky ASIC requalification

The V1.6 ASIC evidence applies to the original RTL tree. The Round 2 RTL tree changes `DualL1MesiCluster` and the L1 SRAM operation sequence for stores. Mark the affected results **STALE** for the candidate. Retain V1.3.2 and the original V1.6 signoff directory as baseline evidence. Run in a separate Rocky checkout and store new logs, netlists and reports under a candidate-specific directory.

| Stage | Status | Candidate checks and entry points |
| --- | --- | --- |
| VCS and SVA | STALE | Rebuild the block, subsystem, AXI and IP-top suites on supported SRAM backends. Bind the updated packed-response assertions. Repeat the two-core Store stability, contention, reset and warm-latency cases. `scripts/run_v14_vcs_regression.sh` |
| SpyGlass | STALE | Recheck Lint, CDC and RDC on the new lock, reset and actual SRAM read and retirement handshake cones. `scripts/run_v14_spyglass.sh` |
| Design Compiler and PrimeTime | STALE | Regenerate hierarchical and clock-gated candidates, verify SRAM mapping, analyze the SRAM-read issue and mux-to-LSU paths at the original five corners and 250 MHz. `scripts/run_v15_dc_synth.sh`, `scripts/run_v16_cg_opt.sh`, `scripts/run_v15_pt_sta.sh`, `scripts/run_v16_pt_sta_cg.sh` |
| Formality | STALE | Compare the candidate RTL against its own baseline and clock-gated netlists. Record the source hash and macro/revision mapping. `scripts/run_v16_fm_lec.sh` |
| PrimeTime PX | STALE | Regenerate SAIF with the candidate netlist and rerun existing workloads and annotation checks. Include Store-heavy runs because the candidate issues actual SRAM reads. `scripts/run_v16_power_saif.sh`, `scripts/run_v16_pt_px.sh` |

Record tool versions, licenses, complete RTL SHA, library/constraint fingerprints, corner-specific setup/hold results, LEC failing-point count, power annotation and regression acceptance in the candidate manifest. The open-source environment lacks the licensed tools for these stages.
