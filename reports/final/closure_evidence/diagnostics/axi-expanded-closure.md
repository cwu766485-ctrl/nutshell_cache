# AXI 追加隔离覆盖

与冻结候选使用相同的五个 seed、同一独立 top 和审计编译参数。保留原顺序刺激，并增加并发 Secondary、双核脏数据移交，以及共享 victim 的地址位扫描。每轮由原有 CPU 数据 scoreboard、事务 ID、Snoop 次序和 AXI burst checker 检查。

五个 seed 和 directed 仿真均通过。完整 Point ID 集合稳定，共 36,559 点。新增 1 个 Branch 和 106 个 Toggle，无原命中点损失。请求及背压均通过 CPU 或 AXI 接口驱动。详细新增项见 [Point Delta](axi-expanded-closure.csv)。

| Branch | Toggle | Line |
| ---: | ---: | ---: |
| 627/708 | 30,786/34,696 | 990/1,129 |

[已验证测试补丁](axi-expanded-closure.patch) 保存在补充证据中。当前发布回归继续使用冻结候选的原测试输入，所以待签核统计仍按发布候选记录。
