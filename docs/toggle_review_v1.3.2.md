# v1.3.2 翻转覆盖审查

状态：**项目所有者于 2026-12-04 批准**。按组审查，不追求原始 100%。逐点清单见 [toggle_review_v1.3.2.csv](toggle_review_v1.3.2.csv)。

本页由 `python3 scripts/toggle_review.py docs/toggle_review_v1.3.2.csv` 的输出生成，数据范围是全部数据集的合集。脚本对每个未命中点匹配一条规则，有任何一点不匹配就报错退出。“恒定”的理由来自对 RTL 的人工阅读，没有逐点做形式证明。

| 项目 | 点数 |
| --- | ---: |
| 翻转点总数 | 35328 |
| 已命中 | 32806 |
| 未命中，恒定 | 2396 |
| 未命中，可翻转但未激励 | 126 |

命中 92.86%；除去恒定点后 32806/32932（99.62%）。

### 恒定的点

| 组 | 点数 | 理由 |
| --- | ---: | --- |
| `line-alignment` | 2072 | 64 字节行地址的低 6 位恒为 0。地址的产生处只有 line_align()，以及 L1/L2 victim 的 {tag, set, 6'b0}，其余信号都是它们的拷贝。 |
| `tied-constant` | 173 | RTL 中直接赋常量：AXI 突发属性固定为 8 拍 64 位 INCR，MMIO size 固定 8 字节，store_ready 恒 1，victim 读固定从第 0 拍开始。 |
| `reserved-status` | 4 | 保留位，顶层固定接 0。 |
| `mmio-window` | 8 | MMIO 窗口为 0x3000_0000 到 0x7FFF_FFFF，bit 31 恒为 0。 |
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

### 可翻转但未激励的点

| 组 | 点数 | 理由 |
| --- | ---: | --- |
| `word-address` | 36 | CPU 字地址低 3 位。测试只发 8 字节对齐的地址，字节选择用 wmask；RTL 只使用 [5:3] 选字。 |
| `symmetric-core1` | 10 | Core0 的同一信号已命中。测试只在 Core0 上做了注入和逐出竞争；Core1 是同一 generate 块的另一实例。 |
| `write-id-2` | 6 | 需要 secondary miss 引发脏行写回。适配器的全部 16 个 ID 已由 bus_blocks 随机测试覆盖。 |
| `axi-response-bit0` | 4 | AXI 顶层测试只注入 SLVERR。EXOKAY 和 DECERR 已由 bus_blocks 随机测试覆盖。 |
| `apb-counter-high` | 52 | 顶层仿真的计数值不够大。该信号直接连到 CachePerformanceCsr，其 32 位读数据已在模块级逐位覆盖（计数器为预置值）。 |
| `fault-status` | 14 | 协议错误状态线，合法流量不会置位。错误源已在主子系统的故障注入中命中，AXI 顶层没有重复注入。 |
| `grant-address-28` | 4 | 测试使用的可缓存地址没有让该寄存器的 bit 28 翻转，相邻地址位均已命中。 |
