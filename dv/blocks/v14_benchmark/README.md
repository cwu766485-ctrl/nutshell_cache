# V1.4 同步 SRAM 性能基准测试块

使用 VCS 原生 [`V14CacheBenchmark_tb`](tb/V14CacheBenchmark_tb.sv) 在全容量（128-set L1 / 512-set L2 + `SramSpWrapper`）下复测 Benchmark v4 核心负载。详细信息见 [testplan.md](testplan.md)。

```bash
bash scripts/run_v14_benchmark.sh
```
