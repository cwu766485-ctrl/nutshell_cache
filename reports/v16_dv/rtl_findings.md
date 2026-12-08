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
