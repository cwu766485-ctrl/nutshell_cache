# v1.4 ASIC 综合与 STA

开发分支为 [nutshell_v1.4_asic_syn_sta](https://github.com/cwu766485-ctrl/nutshell_cache/tree/nutshell_v1.4_asic_syn_sta)，基线为 v1.3.2。以下记录计划与进入测量阶段的条件。

| 工作项 | 状态 | 需要的证据 |
| --- | --- | --- |
| SRAM 映射 | PLANNED | L1/L2 data、tag、状态与目录阵列的读写端口、字节写掩码、同步读延迟、同址读写语义、复位策略 |
| Banking 与 grant ports | PLANNED | 两个 grant 读流、共享 fill/Snoop/writeback 的冲突矩阵，功能与周期变化在独立回归中检查 |
| 综合准备 | PLANNED | RTL filelist、工具版本、库与宏视图、可重复脚本、black box 和 warning 清单 |
| SDC / STA | PLANNED | 时钟、IO delay、uncertainty、角点、例外依据、时序覆盖与未约束路径审计 |
| PPA 评估 | PLANNED | 配置、PVT、面积、功耗活动来源、Fmax 判定和可复现报告 |
| ASIC 证据发布 | BLOCKED | 需要完成上述流程并由可公开证据支撑 |

PLANNED 表示待执行，IN_PROGRESS 表示已启动且有运行记录，MEASURED 表示有工具实际产物，PASS 表示满足写明的验收条件，BLOCKED 表示缺少可核实前提。老规划中的工艺假设与估算按历史读取。当前 v1.3.2 指标来自仿真。 [阵列与接口](../design/RTL_ARCHITECTURE.md) · [Benchmark 计量](../performance/BENCHMARK.md)
