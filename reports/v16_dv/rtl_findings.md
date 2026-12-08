# V1.6 regression finding

## CPU response stability under backpressure

The V1.6 Behavioral SRAM build reproduces a failure in [`a_cpu_resp_hold`](../../dv/sva/l1_cluster_sva.sv). On the cycle after an unaccepted valid response, at least one of valid, address, direction, data or transaction ID changes. The assertion reproduces on Core 1 in `test_coherence_benchmark_v3` at Verilator time 51553 and on Core 0 in the message-passing blocking litmus at time 921. The benchmark and litmus each reproduced when run alone. An independent hit-under-miss checker failure came from comparing the entire packed two-core response bus against a single Core 0 word. The checker now compares the Core 0 lane.

```sh
source scripts/env.sh
make coherence_python_build_sva
PYTHONPATH=.tooling:.:./dv:./tests python3 -u -m pytest -sv \
  tests/coherence/test_benchmark_v3.py::test_coherence_benchmark_v3
PYTHONPATH=.tooling:.:./dv:./tests python3 -u -m pytest -sv \
  'tests/coherence/test_litmus_suite.py::test_litmus[MP-blocking]'
```

The response mux in [DualL1MesiCluster](../../rtl/cluster/DualL1MesiCluster.sv) prioritizes hit-under-miss, early response, secondary response, then controller response. Investigate whether the selected source or the synchronous SRAM read data changes under LSU backpressure. Obtain a sampled interface trace to determine the exact field and confirm where the violation originates before changing RTL.

VCS, Design Compiler, Formality and PrimeTime are unavailable in this workspace. V1.6 ASIC sign-off artifacts are retained at the original baseline. A product fix affecting the cluster response path requires the impacted functional and SVA regressions, revised synthesis, an updated LEC reference and STA/power revalidation in the licensed environment.

## Integrated AXI regressions

The current full-system suite completed 62 passing, 8 failing and 1 skipped test. The full-system CPU Checker independently observed Core 0 write response data at address `0x00640178` change from `0xb754ee2602020202` to `0x8b5508fddb380303` during backpressure. Address and write direction stayed stable. The cluster drives normal controller response data from the SRAM data path while its read-launch and read-consume handshakes distinguish reads from writes.

Several other failures expect the pre-store word on a write response. The V1.6 public CPU interface table specifies response address, direction and ID but leaves write response data semantics unspecified. The historical full-system test explicitly checks the pre-store word. Its expectation remains in place pending clarification of the integration contract.

The standalone cross run completed 16 passing and 5 failing tests. The three open required cross IDs are `FS.CROSS.SHARED_UPGRADE_MMIO_PENDING`, `FS.CROSS.CR03_DIRTY_L1_VICTIM_AXI_WRITEBACK_STALL` and `FS.CROSS.CR10_OWNERSHIP_PINGPONG_MMIO_APB`. The [diagnostic matrix](functional_gap_matrix.csv) lists observations from passing plan-mapped testcases. The [raw archive](evidence/coverage-raw.tar.gz) retains the current full-system trace and output.
