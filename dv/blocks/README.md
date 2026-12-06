# Block-Centric Verification

适用 v1.3.2。12 个独立 SV Block / Subsystem 入口各保留一份主要 Testplan。Make 从 RTL 目录解析 filelist。

| DUT | Plan | Make target |
| --- | --- | --- |
| LineMemoryAxi4Adapter / CachePerformanceCsr | [bus_blocks](bus_blocks/testplan.md) | `make coherence_bus_blocks` |
| CoherenceRequestArbiter | [coherence_request_arbiter](coherence_request_arbiter/testplan.md) | `make coherence_request_arbiter` |
| CoherentCacheAxiSubsystem | [coherent_cache_axi_subsystem](coherent_cache_axi_subsystem/testplan.md) | `make coherence_axi_e2e` |
| CoherentCacheSubsystem | [coherent_cache_subsystem](coherent_cache_subsystem/testplan.md) | `make coherence_regression` |
| DirectoryController | [directory_controller](directory_controller/testplan.md) | `make coherence_directory` |
| DirectoryMshrBank | [directory_mshr_bank](directory_mshr_bank/testplan.md) | `make coherence_directory_mshr_bank` |
| DualL1MesiCluster | [dual_l1_mesi_cluster](dual_l1_mesi_cluster/testplan.md) | `make coherence_cluster` |
| MesiL1Array | [mesi_l1_array](mesi_l1_array/testplan.md) | `make coherence_l1_array` |
| MesiL1Controller | [mesi_l1_controller](mesi_l1_controller/testplan.md) | `make coherence_l1_controller` |
| MesiL1SnoopArbiter | [mesi_l1_snoop_arbiter](mesi_l1_snoop_arbiter/testplan.md) | `make coherence_snoop_arbiter` |
| SharedL2DirectoryArray | [shared_l2_directory_array](shared_l2_directory_array/testplan.md) | `make coherence_l2_array` |
| SharedLineEngine | [shared_line_engine](shared_line_engine/testplan.md) | `make coherence_shared_line_engine` |
