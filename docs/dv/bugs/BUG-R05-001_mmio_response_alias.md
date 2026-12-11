# BUG-R05-001：同核 MMIO 在途时，Cache 响应被冒充为 MMIO 响应

| 项 | 内容 |
|---|---|
| 状态 | **Fixed**（2026-12-10，用户批准修复，采用方案 A + MMIO 准入保护） |
| 发现于 | R05 cross-agent chaos 随机测试，seed 0x5A05，基线 v1.6（509f040） |
| 模块 | `rtl/interconnect/CpuMmioRouter.sv` |
| 严重度 | 高：CPU 收到地址正确、数据错误的读响应；同一请求还会再收到第二个响应 |
| 回归 | `test_r05_mmio_behind_same_core_pending_miss`、`test_r05_mmio_behind_same_core_held_response`（修复前第一个用例以 strict xfail 复现失败） |

## 触发条件

1. 某核有一个 Cacheable 读 Miss 已被接受、尚未响应；
2. 同核随后发 MMIO 请求。Router 接受它的条件只有 `cluster_cpu_req_ready`，不要求该核 Cache 侧空闲；
3. MMIO 在途期间（`mmio_owner_pending && mmio_owner_q == core`），该核的 Cache Miss 先完成，cluster 拉高 `cluster_cpu_resp_valid`。

## 现象

```
cpu_resp_valid[core] = cluster_cpu_resp_valid[core] || mmio_resp_to_core[core];   // 未屏蔽 cluster
cpu_resp_addr[core]  = owner_pending ? mmio_addr_q  : cluster_cpu_resp_addr[core];
cpu_resp_txn_id      = owner_pending ? mmio_txn_q   : cluster_...;
cpu_resp_rdata[core] = mmio_resp_to_core ? mmio_resp_rdata : cluster_cpu_resp_rdata[core];
```

CPU 在该核看到 `valid=1`，地址和 txn_id 是 MMIO 的，数据却是 Cache 的。定向复现中，MMIO 读 0x3000_1100 期望 0x4d4d494f00000001，实际返回 0xcac0000000000001，正是 Cache Word 1 的数据。

由于 `cluster_cpu_resp_ready` 被屏蔽，这个 Cache 响应并没有被消费：真正的 MMIO 响应之后还会再出现一次，Cache 响应也会在 MMIO 结束后再交付。CPU 侧看到的是错误数据加一次多余响应。

## 修复前的方案评估

方案 A，最小改动：MMIO 在途时屏蔽同核 cluster 响应。

```
cpu_resp_valid[core] = !reset && !fatal_error &&
  ((cluster_cpu_resp_valid[core] && !(mmio_owner_pending && mmio_owner_q == core)) ||
   mmio_resp_to_core[core]);
```

方案 B：只有该核 Cache 侧没有在途事务时才接受 MMIO（需要 cluster 提供 idle 信号）。这样能保持 CPU 端的程序序，但会降低吞吐。

两种方案都应同时确认：MMIO 与同核在途 Cache 读之间的响应顺序，是否被 CPU 接口契约允许乱序。

## 修复前的验证侧处理（已撤销）

- R05 随机激励暂时规避：只有当该核没有任何 Cache 请求在途时才发 MMIO（`mmio_op` 中的等待）。
- 受此影响，R05.02「4 MSHR × MMIO pending」在规避约束下未观察到真实重叠。这不是不可达结论，修复后应去掉规避并重测。
- 原有 `test_seeded_cpu_mmio_apb_axi_overlap` 只把 MMIO 和 Cache 放在不同核上，因此没有覆盖到这个场景。

## 实施的修复

`rtl/interconnect/CpuMmioRouter.sv` 共两处改动：

1. **方案 A**：MMIO 在途期间屏蔽同核 cluster 响应的 `cpu_resp_valid`。这些响应的 ready 本来就已被屏蔽，等 MMIO 完成后再按原地址和数据交付。
2. **MMIO 准入保护**：只有该核没有可见的 cluster 响应时，才接受新的 MMIO（`!cluster_cpu_resp_valid[core]`）。否则，已被 CPU 反压的 Cache 响应会在 MMIO 接受后被撤回 valid，违反 VALID/READY 稳定性。修复前，这种情形下地址会被换成 MMIO 地址，同样违规。

响应顺序：MMIO 的响应可能先于同核更早接受的 Cache Miss 返回。这与 hit-under-miss 已有的乱序响应语义一致，CPU 按地址和 txn_id 匹配响应。

验证侧：
- 已删除 R05 随机激励中的规避约束，现在 MMIO 可以在同核 Cache 请求在途时任意发出；
- 新增两个定向回归：同核 Miss 在途时发 MMIO；同核 Cache 响应被反压时发 MMIO，此时 MMIO 必须等待。
