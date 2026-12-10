# BUG-R05-001：同核 MMIO 在途时，Cache 响应被冒充为 MMIO 响应

| 项 | 内容 |
|---|---|
| 状态 | **Open**，RTL 未修改（按 testplan 14.3，只报告不改产品 RTL） |
| 发现于 | R05 cross-agent chaos 随机测试，seed 0x5A05，基线 v1.6（509f040） |
| 模块 | `rtl/interconnect/CpuMmioRouter.sv` |
| 严重度 | 高：CPU 收到地址正确、数据错误的读响应；同一请求还会再收到第二个响应 |
| 复现 | `tests/full_system/test_cross_agent_chaos_random.py::test_r05_bug_mmio_aliases_same_core_cache_response`（strict xfail；修复后会变成 XPASS，提示去掉 xfail） |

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

## 建议修复（供设计方评估，未实施）

方案 A，最小改动：MMIO 在途时屏蔽同核 cluster 响应。

```
cpu_resp_valid[core] = !reset && !fatal_error &&
  ((cluster_cpu_resp_valid[core] && !(mmio_owner_pending && mmio_owner_q == core)) ||
   mmio_resp_to_core[core]);
```

方案 B：只有该核 Cache 侧没有在途事务时才接受 MMIO（需要 cluster 提供 idle 信号）。这样能保持 CPU 端的程序序，但会降低吞吐。

两种方案都应同时确认：MMIO 与同核在途 Cache 读之间的响应顺序，是否被 CPU 接口契约允许乱序。

## 验证侧处理

- R05 随机激励暂时规避：只有当该核没有任何 Cache 请求在途时才发 MMIO（`mmio_op` 中的等待）。
- 受此影响，R05.02「4 MSHR × MMIO pending」在规避约束下未观察到真实重叠。这不是不可达结论，修复后应去掉规避并重测。
- 原有 `test_seeded_cpu_mmio_apb_axi_overlap` 只把 MMIO 和 Cache 放在不同核上，因此没有覆盖到这个场景。
