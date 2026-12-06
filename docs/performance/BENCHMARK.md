# Benchmark 方法与可复现结果

当前维护入口适用 v1.3.2。下表是仓库保留的 v1.3 历史仿真样本，原始 v4 JSON 由提交 `488a85c` 签入并未携带完整测试 SHA。发布清单另行绑定 v1.3.2 测试提交。 [v4 JSON](../../benchmarks/results/coherence_benchmark_v4.json) · [v4 CSV](../../benchmarks/results/coherence_benchmark_v4.csv) · [发布清单](../../reports/release_v1.3.2/manifest.json)

| B01–B08 示例 | 平均延迟（cycles） | 完成 ops/cycle | 模型 B/cycle |
| --- | ---: | ---: | ---: |
| Warm L1 read | 2.00 | 0.327 | 0.000 |
| 64 KiB / 256 KiB working set | 11.00 | 0.053 | 0.000 |
| 512 KiB working set | 26.00 | 0.029 | 1.882 |
| Ownership ping-pong | 16.77 | 0.056 | 0.000 |
| False sharing，同 line | 10.28 | 0.103 | 0.000 |
| 不同 line 对照 | 2.03 | 0.615 | 0.000 |

测试使用两路 LSU agent、模型内存和 10 ns 仿真时钟。延迟是受理到响应的采样，ops/cycle 是所选窗口的 CPU 完成数除以模拟周期，B/cycle 是同一口径的背端流量。L1 hit rate 以读事件为分母，L2 refill hit rate 以被接受的目录 refill lookup 为分母。工作负载定义、测量窗口、每核统计和样本使用下方记录。 [Benchmark 源测试](../../tests/coherence/test_benchmark_v4.py) · [采集器](../../benchmarks/collect_coherence_v4.py)

- v3 与 AXI v3 包含各自的 workload 和 baseline。 [v3 JSON](../../benchmarks/results/coherence_benchmark_v3.json) · [AXI v3 JSON](../../benchmarks/results/axi_top_benchmark_v3.json)
- ISS trace IPC 用指令轨迹和模拟周期定义，直接读取 workload 配置及 JSON。 [Trace replay](../../reports/workloads/trace_replay.json)
- ASIC Fmax 由综合/STA 的时钟路径与角点证据判断，物理 PPA 还需面积、功耗活动、布线和工艺条件。 [ASIC 状态](../asic/README.md)

```bash
source scripts/env.sh
make coherence_benchmark_v4
make COHERENCE_JOBS=2 coherence_benchmark_v3
make coherence_hit_under_miss
```

## V1.4 同步 SRAM 性能复测结果

V1.4 将 L1/L2 数据阵列切换为 10× `4096×64` 单端口同步 SRAM (`SramSpWrapper`) 后，使用 VCS 原生基准测试（[`V14CacheBenchmark_tb`](../../dv/blocks/v14_benchmark/tb/V14CacheBenchmark_tb.sv)）与 5-seed AXI v3 流量复测结果如下（注：`V14CacheBenchmark_tb` 口径为 **accept-to-resp**，Warm L1 Hit `1.0` cycle 等价于含请求周期的 `2.0` cycles）：

| 工作负载 | V1.3.2 基线 | V1.4 同步 SRAM | 原始数据 |
| --- | ---: | ---: | --- |
| `B01_warm_l1` (128 reads) | 2.0 cy inclusive | **1.0 cy** accept-to-resp (`263` cy) | [v14_sram_benchmark.csv](../../benchmarks/results/v14_sram_benchmark.csv) |
| `B03_working_set_sweep` (32 / 64 / 256 / 512 KiB) | 2.0 / 11.0 / 11.0 / 26.0 cy | **1.0 / 10.0 / 10.0 / 25.0 cy** accept-to-resp | [v14_sram_benchmark.json](../../benchmarks/results/v14_sram_benchmark.json) |
| `B06_dual_core_parallel_miss` (2/20/50/100 cy) | 1.62× / 1.88× / 1.93× / 1.95× | **1.47× / 1.63× / 1.76× / 1.85×** | [v14_sram_benchmark.csv](../../benchmarks/results/v14_sram_benchmark.csv) |
| `B09_hit_under_miss` (`MEM_DELAY=50`) | 1.0 cy accept-to-resp | **1.0 cy** accept-to-resp | [v14_sram_benchmark.csv](../../benchmarks/results/v14_sram_benchmark.csv) |
| `AXI Top v3` 5-seed 平均 (`ops/cycle` / `B/cycle`) | `0.0435` / `0.9686` | **`0.0407`** / **`0.9077`** (`peak_rd=2`) | [axi_top_benchmark_v3_v14_sram.csv](../../benchmarks/results/axi_top_benchmark_v3_v14_sram.csv) |

```bash
bash scripts/run_v14_benchmark.sh
```
