# Coherent cache subsystem benchmarks

Every benchmark here measures the dual-core MESI cache subsystem in simulation
with Verilator, Picker and Toffee. The method, cycle definitions and current
numbers are described in [BENCHMARK.md](../docs/performance/BENCHMARK.md).

| Entry point | Measures | Result files in `results/` |
| --- | --- | --- |
| `make coherence_benchmark_v3` | Python subsystem benchmark v3 | `coherence_benchmark_v3*.{json,csv}` |
| `make coherence_benchmark_v4` | Expanded cache/coherence benchmark v4, exported by `collect_coherence_v4.py` | `coherence_benchmark_v4.{json,csv}` |
| `make coherence_axi_e2e` | AXI top benchmark rows, exported by `collect_axi_top_v3.py` | `axi_top_benchmark_v3*.{json,csv}` |
| `make coherence_hit_under_miss` | Hit-under-miss A/B against the checked-in baseline, combined by `collect_hit_under_miss.py` | `rtl_opt_p1_hit_under_miss_*.json` |
| `bash scripts/run_v14_benchmark.sh` | V1.4 synchronous-SRAM rerun | `v14_sram_benchmark.{json,csv}`, `axi_top_benchmark_v3_v14_sram.{json,csv}` |

`coherence_benchmark_v2.*`, `p2_clean_snoop_fill_ab.*` and the
`coherence_python_*_coverage.json` files are earlier snapshots. They are kept
so later results can be compared against them.

The checked-in v3/v4 results were measured on the v1.3 register-array RTL.
Running the targets on the V1.4+ synchronous-SRAM RTL rewrites them with
different numbers; the V1.4 figures are kept separately in
`v14_sram_benchmark.*`.

The standalone single-L1 DCache benchmark and its CPU microbench and CoreMark
baselines were removed on 2026-12-10, together with the single-L1 RTL. They are
still available in the Git history and at tag `v1.6`.
