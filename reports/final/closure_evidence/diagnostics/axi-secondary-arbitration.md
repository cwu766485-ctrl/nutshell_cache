# AXI 并发 Secondary 仲裁等待

隔离测试先在两核各保持一笔主请求，然后同拍提交两个 Secondary Miss。测试确认两核同时接受请求且共享 Directory 不会同拍授予两笔请求。原有 AXI 计数检查以及逐核、逐事务的 DWord 数据和 ID scoreboard 全部覆盖本次场景。

相同编译选项下，Standalone AXI Dataset 的生产 RTL Point ID 集合保持不变。定向仿真新增命中 `RCP-BRANCH-CC00F36BEA3C38E58623`。隔离分支和翻转结果用于可达性证据。候选门禁继续使用冻结的登记 Raw 测量。
