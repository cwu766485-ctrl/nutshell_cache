# 面试深挖 · v1.3.2 / V1.4 Soft IP

## 一笔读 miss 怎样完成

从 L1 lookup、request arbiter 和 Directory context 开始。L2 hit 由目的核的 grant 读口从关键字开始读；L2 miss 还要分配 refill MSHR、按 AXI ID 收集八拍并占用 L2 共享写流。指出 CPU early restart 和最终 metadata/commit 的两个时点。 [RTL 架构](../design/RTL_ARCHITECTURE.md)

## 为什么四个 Directory Context 不能直接换算成四笔 CPU miss

分别讲 per-core primary/secondary、仅读且不同 set 的准入、Directory 同行/同 set 争用、独立 grant 读口与共享 refill/writeback。讨论在途 store 对 hit-under-miss 的影响。 [产品规格](../design/SPECIFICATION.md)

## 怎样证明覆盖率有意义

列出 Natural、White-box、Fault Injection、独立顶层和源码合集的采集口径。说明同一源码在不同实例或顶层的命中如何去重。演示调整后 Toggle 如何排除已批准的常量，仍保留 126 个未激励点。Native 与 RTL-derived FSM 分开解释。 [发布覆盖报告](../verification/VERIFICATION_REPORT.md)

## 怎样复现并发问题

画出 L2 victim 和 L1 Put 的等待环，讲发起中的 Put 为何需要 stale 恢复。比较两种 stale Upgrade：旧案例是满 set refill way 选择，新案例是 L2 eviction 后目录 I 的恢复分支。说明如何核对失败 seed、skew、victim、回读和协议错误。 [案例与测试](../case_studies/BUG_CASE_STUDIES.md)

## 怎样区分验证与实现证据

解释独立模型、SVA、bounded formal、checker mutation 各自的失效检测能力。解释为什么 SWMR/inclusion 与显式 LSU 发射顺序下的 coherence litmus 属于不同义务。解释仿真带宽和 ISS trace IPC 的定义，以及 SRAM 端口映射前需要哪些 STA 输入。 [验证架构](../verification/DV_ARCHITECTURE.md) · [Benchmark](../performance/BENCHMARK.md) · [ASIC](../asic/README.md)
