# V1.4 Benchmark Testplan

- **DUT**: [`CoherentCacheSubsystem`](../../../rtl/top/CoherentCacheSubsystem.sv) (`L1_SETS=128, L2_SETS=512, SramSpWrapper`)
- **Testbench**: [V14CacheBenchmark_tb.sv](tb/V14CacheBenchmark_tb.sv)
- **Output**: [v14_sram_benchmark.csv](../../../benchmarks/results/v14_sram_benchmark.csv)

| ID | 负载 | 指标 |
| --- | --- | --- |
| `BENCH-01` | `B01_warm_l1` & `B03_working_set_sweep` (32–512 KiB) | 1.0 cy accept-to-resp Warm L1 Hit，L2 命中/缺失窗口周期 |
| `BENCH-02` | `B06_dual_core_parallel_miss` vs `serial` (2/20/50/100 cy) | 双核并行加速比 |
| `BENCH-03` | `B07_ownership_ping_pong`、`B08_false_sharing`、`B09_hit_under_miss` | 延迟、Snoop 计数与 Hit-under-Miss 零退化 |
