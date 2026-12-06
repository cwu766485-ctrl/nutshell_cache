# RTL 性能优化演进

当前架构适用 v1.3.2。过去各轮的基线配置和结果保留在 [历史索引](../archive/archive_index.md)。读表时使用 [Benchmark 口径](BENCHMARK.md)。

| 优化 | 设计变化及验证边界 |
| --- | --- |
| Hit-under-Miss | 允许独立读命中绕过在途 primary 读 miss；在途写阻断 bypass，保持写入可见性。 [Hit-under-Miss A/B](../../benchmarks/results/rtl_opt_p1_hit_under_miss_ab.json) |
| Direct Issue | 可直接发射的请求绕过旧 replacement-check 周期，保留冲突检查和 way 分配。 |
| Fill Bypass | L2 refill 写入和 Grant 路径按可用 beat 重叠；已开始的共享写流保持拥有权。 |
| Early Restart | 请求字到达即可响应，元数据与 commit 独立完成，checker 分别观察。 |
| Critical-word-first | 每核 grant 读流从请求 beat 启动并回绕；背端 AXI burst 保持行对齐。 |
| Put 关键路径 | 干净 victim 可先本地失效并与 Put 退休重叠，opcode 与事务 ID 决定反向路由。 |
| Owner-to-requester overlap | owner 数据先写 L2，满足条件后 requester 可开始读取，仍检查晚到 Snoop 响应。 [Snoop/fill A/B](../../benchmarks/results/p2_clean_snoop_fill_ab.json) |
| Per-core Grant Port | 两目标核分别持有 grant 读流；victim、填充和写端口的约束保留。 |
| Secondary Read Miss | 每核增加一个读槽，要求不同 set、可用 way 和无准入冲突。 [MLP A/B 源测试](../../tests/coherence/test_mlp_ab.py) |

功能与性能共用的契约包括响应和 metadata commit 分离、ID 关联及受反压的数据稳定性。跨版本比较须在同一 workload、计时窗、内存延迟与反压下读取原始数据。 [产品规格](../design/SPECIFICATION.md) · [v4 采集结果](../../benchmarks/results/coherence_benchmark_v4.json)
