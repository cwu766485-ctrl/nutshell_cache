# Tests

Python/Toffee pytest suites for the coherent cache subsystem. SystemVerilog
block and subsystem benches live next to their DUTs under
[`dv/blocks/`](../dv/blocks/README.md). Shared Python agents, monitors,
checkers, scoreboards and coverage are kept in one place under `dv/`. Make
targets are the build and run entry points.

| Directory | Contents | Main targets |
| --- | --- | --- |
| `coherence/` | Dual-L1 MESI subsystem (Python wrapper): directed, random, litmus, stress and benchmark tests | `coherence_python_verify`, `coherence_stress`, `coherence_benchmark_v4` |
| `axi/` | `LineMemoryAxi4Adapter` Python tests | `coherence_axi_python_test` |
| `full_system/` | AXI/MMIO/APB integrated top: sign-off scenarios, recovery, replay and the R01–R06 concurrency families | `coherence_full_system_*`, `coherence_concurrency_*` |
| `apb/` | Pointer to the APB CSR bench in `dv/blocks/bus_blocks/` | `coherence_bus_blocks` |
| `checkers/`, `unit/` | Checker negative tests and DUT-free unit tests (coverage gates, release tooling, ISS) | run directly with pytest |

The original single-L1 cache suite (`tests/l1/`) was removed on 2026-12-10,
together with its RTL. It is still available at tag `v1.6`.
