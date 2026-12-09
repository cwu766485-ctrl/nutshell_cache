# V1.6 翻转覆盖审查

口径沿用 v1.3.2（项目负责人 2026-12-04 批准）：各数据集取合集；每个未命中的翻转点必须归入一个审查过的组。

项目负责人于 2026-12-09 批准：
- v1.3.2 已批准的各组沿用到 V1.6；
- 新增 4 个 IP 顶层端口组：ip-top-tied-constant、ip-top-read-id、ip-top-write-id-3、ip-top-apb-counter-high；
- 分支豁免 bus/axi/LineMemoryAxi4Adapter.sv:368 else 沿用到 V1.6。

逐点清单：[toggle_review_v1.6.csv](toggle_review_v1.6.csv)。由 `python3 scripts/toggle_review.py docs/toggle_review_v1.6.csv` 生成。

| 项目 | 点数 |
| --- | ---: |
| 翻转点总数 | 43808 |
| 已命中 | 41166 |
| 未命中，恒定 | 2600 |
| 未命中，可翻转但未激励 | 42 |

命中 93.97%；除去恒定点后 41166/41208（99.90%）。

### 恒定的点

| 组 | 点数 | 理由 |
| --- | ---: | --- |
| `line-alignment` | 2150 | 64 字节行地址的低 6 位恒为 0。地址的产生处只有 line_align()，以及 L1/L2 victim 的 {tag, set, 6'b0}，其余信号都是它们的拷贝。 |
| `tied-constant` | 177 | RTL 中直接赋常量：AXI 突发属性固定为 8 拍 64 位 INCR，MMIO size 固定 8 字节，store_ready 恒 1，victim 读固定从第 0 拍开始。 |
| `reserved-status` | 4 | 保留位，顶层固定接 0。 |
| `mmio-window` | 10 | MMIO 窗口为 0x3000_0000 到 0x7FFF_FFFF，bit 31 恒为 0。 |
| `controller-txn-id` | 56 | L1 控制器的事务 ID 只用低 2 位，高 2 位由 txn_counter_q 固定写 0；高位编码留给 secondary miss 和替换 Put。 |
| `secondary-txn-id` | 8 | secondary miss 的 ID 固定为 {01, 0, toggle}，只有 bit 0 变化，bit 2 复位后置 1。 |
| `data-grant-txn-id` | 14 | bit 3 为 1 只表示替换 Put，而 Put 的应答不带数据。 |
| `memory-read-id` | 16 | 内存读 ID 是 4 项 refill MSHR 的序号，只用 2 位。 |
| `memory-write-id-3` | 2 | 写回 ID 取引擎当前 refill 事务的 ID；refill 不会由替换 Put（bit 3 为 1）发起。 |
| `opcode-encoding` | 10 | L1 控制器只发 GetS/GetM/Upgrade，也只接收数据 Grant 和 GrantM；bit 2 为 1 的编码只属于替换 Put 及其应答。 |
| `transfer-kind` | 14 | 只定义了 XFER_L2_REFILL=00 和 XFER_PUTM_TO_L2=01。 |
| `snoop-next-state` | 10 | Snoop 之后 L1 只会写成 S(01) 或 I(00)。 |
| `snoop-resume-state` | 5 | 该寄存器只会被赋为 DIR_COMMIT 或 DIR_START_XFER，编码是 0101 和 0001：bit 0 恒为 1，bit 1 和 bit 3 恒为 0。 |
| `victim-target-order` | 4 | L2 逐出先 Snoop Core0，处理完当前目标后剩余集合不可能再含 Core0。 |
| `ip-top-tied-constant` | 108 | IP 顶层 AXI 端口：突发属性固定为 8 拍 64 位 INCR（同 tied-constant），qos/region 在 NutShellCacheIpTop 中直接接 0。 |
| `ip-top-read-id` | 8 | IP 顶层读 ID：4 项 refill MSHR 只用 2 位（同 memory-read-id）；流水读测试已用到全部 4 个 ID。 |
| `ip-top-write-id-3` | 4 | IP 顶层写 ID bit 3：写回不会由替换 Put 发起（同 memory-write-id-3）。 |

### 可翻转但未激励的点

| 组 | 点数 | 理由 |
| --- | ---: | --- |
| `word-address` | 0 | CPU 字地址低 3 位。测试只发 8 字节对齐的地址，字节选择用 wmask；RTL 只使用 [5:3] 选字。 |
| `symmetric-core1` | 0 | Core0 的同一信号已命中。测试只在 Core0 上做了注入和逐出竞争；Core1 是同一 generate 块的另一实例。 |
| `write-id-2` | 0 | 需要 secondary miss 引发脏行写回。适配器的全部 16 个 ID 已由 bus_blocks 随机测试覆盖。 |
| `axi-response-bit0` | 0 | AXI 顶层测试只注入 SLVERR。EXOKAY 和 DECERR 已由 bus_blocks 随机测试覆盖。 |
| `apb-counter-high` | 0 | 顶层仿真的计数值不够大。该信号直接连到 CachePerformanceCsr，其 32 位读数据已在模块级逐位覆盖（计数器为预置值）。 |
| `fault-status` | 0 | 协议错误状态线，合法流量不会置位。错误源已在主子系统的故障注入中命中，AXI 顶层没有重复注入。 |
| `grant-address-28` | 2 | 测试使用的可缓存地址没有让该寄存器的 bit 28 翻转，相邻地址位均已命中。 |
| `ip-top-apb-counter-high` | 40 | IP 顶层 APB 读数据高位：仿真中计数值到不了 4096；CachePerformanceCsr 的 32 位读数据已在模块级逐位覆盖（同 apb-counter-high）。 |
