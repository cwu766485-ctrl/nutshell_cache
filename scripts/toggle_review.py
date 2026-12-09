#!/usr/bin/env python3
"""Group every unhit toggle point of V1.6 under a reviewed reason.

Run after `make coherence_coverage_audit`. Fails if a point matches no rule,
so a new gap cannot be absorbed silently.
"""
import csv
import re
import sys

import coverage_union as cov

TIED = (r"axi_a[rw](len|size|burst|lock|cache|prot)|axi_wstrb|mmio_req_size|"
        r"(array|cpu)_store_ready|l2_line_rd_start_beat")
CTRL_TXN = (r"txn_counter_q|cpu_txn_q|cpu_resp_txn_id|dir_req_txn_id|refill_txn_id|"
            r"grant_commit_txn_id|ctrl_resp_txn_id|ctrl_grant_commit_txn_id|"
            r"controller_req_txn_id|early_resp_txn_id_q")
READ_ID = r"mem_rd_req_txn_id|line_rd_req_id|line_rd_data_id|axi_arid|axi_rid"
WORD_ADDR = r"hit_resp_addr_q|sec_addr_q|early_resp_addr_q"

# (group, class, module, signal, bit test, reason). First match wins.
# "constant": the bit cannot change in this design.
# "open": the bit can change, and no test has made it do so.
RULES = [
    ("word-address", "open", "", WORD_ADDR, lambda b: b < 3,
     "CPU 字地址低 3 位。测试只发 8 字节对齐的地址，字节选择用 wmask；RTL 只使用 [5:3] 选字。"),
    ("line-alignment", "constant", "", r".*addr.*|owner_stream_line_q", lambda b: b % 32 < 6,
     "64 字节行地址的低 6 位恒为 0。地址的产生处只有 line_align()，以及 L1/L2 victim 的 {tag, set, 6'b0}，其余信号都是它们的拷贝。"),
    ("tied-constant", "constant", "", TIED, lambda b: True,
     "RTL 中直接赋常量：AXI 突发属性固定为 8 拍 64 位 INCR，MMIO size 固定 8 字节，store_ready 恒 1，victim 读固定从第 0 拍开始。"),
    ("reserved-status", "constant", "", r"(perf_)?error_status", lambda b: b == 4,
     "保留位，顶层固定接 0。"),
    ("mmio-window", "constant", "", r"mmio_req_addr|mmio_addr_q", lambda b: b == 31,
     "MMIO 窗口为 0x3000_0000 到 0x7FFF_FFFF，bit 31 恒为 0。"),
    ("controller-txn-id", "constant", "", CTRL_TXN, lambda b: b in (2, 3),
     "L1 控制器的事务 ID 只用低 2 位，高 2 位由 txn_counter_q 固定写 0；高位编码留给 secondary miss 和替换 Put。"),
    ("secondary-txn-id", "constant", "DualL1MesiCluster", r"sec_txn_q", lambda b: b in (1, 3),
     "secondary miss 的 ID 固定为 {01, 0, toggle}，只有 bit 0 变化，bit 2 复位后置 1。"),
    ("data-grant-txn-id", "constant", "", r"grant_data_txn_id(_core)?|gnt_txn_q", lambda b: b == 3,
     "bit 3 为 1 只表示替换 Put，而 Put 的应答不带数据。"),
    ("memory-read-id", "constant", "", READ_ID, lambda b: b in (2, 3),
     "内存读 ID 是 4 项 refill MSHR 的序号，只用 2 位。"),
    ("memory-write-id-3", "constant", "CoherentCacheAxiSubsystem", r"axi_awid", lambda b: b == 3,
     "写回 ID 取引擎当前 refill 事务的 ID；refill 不会由替换 Put（bit 3 为 1）发起。"),
    ("opcode-encoding", "constant", "", r"req_opcode_q|dir_req_opcode|controller_req_opcode|grant_opcode_q",
     lambda b: b == 2, "L1 控制器只发 GetS/GetM/Upgrade，也只接收数据 Grant 和 GrantM；bit 2 为 1 的编码只属于替换 Put 及其应答。"),
    ("transfer-kind", "constant", "", r"line_xfer_kind(_q)?|xfer_kind_ctx", lambda b: b == 1,
     "只定义了 XFER_L2_REFILL=00 和 XFER_PUTM_TO_L2=01。"),
    ("snoop-next-state", "constant", "", r"snoop_meta_(write_)?state(_q)?", lambda b: b == 1,
     "Snoop 之后 L1 只会写成 S(01) 或 I(00)。"),
    ("snoop-resume-state", "constant", "DirectoryController", r"snoop_resume_q", lambda b: True,
     "该寄存器只会被赋为 DIR_COMMIT 或 DIR_START_XFER，编码是 0101 和 0001：bit 0 恒为 1，bit 1 和 bit 3 恒为 0。"),
    ("victim-target-order", "constant", "", r"victim_targets_after_current", lambda b: b == 0,
     "L2 逐出先 Snoop Core0，处理完当前目标后剩余集合不可能再含 Core0。"),
    ("symmetric-core1", "open", "DualL1MesiCluster",
     r"sec_grant_opcode_q|sec_protocol_error_q|replace_protocol_error_q|put_stale_q", lambda b: True,
     "Core0 的同一信号已命中。测试只在 Core0 上做了注入和逐出竞争；Core1 是同一 generate 块的另一实例。"),
    ("write-id-2", "open", "CoherentCacheAxiSubsystem", r"axi_awid|axi_bid|line_wr_rsp_id", lambda b: b == 2,
     "需要 secondary miss 引发脏行写回。适配器的全部 16 个 ID 已由 bus_blocks 随机测试覆盖。"),
    ("axi-response-bit0", "open", "CoherentCacheAxiSubsystem", r"axi_[rb]resp", lambda b: b == 0,
     "AXI 顶层测试只注入 SLVERR。EXOKAY 和 DECERR 已由 bus_blocks 随机测试覆盖。"),
    ("apb-counter-high", "open", "CoherentCacheAxiSubsystem", r"apb_prdata", lambda b: b >= 6,
     "顶层仿真的计数值不够大。该信号直接连到 CachePerformanceCsr，其 32 位读数据已在模块级逐位覆盖（计数器为预置值）。"),
    ("fault-status", "open", "CoherentCacheAxiSubsystem", r"\w*protocol_error", lambda b: True,
     "协议错误状态线，合法流量不会置位。错误源已在主子系统的故障注入中命中，AXI 顶层没有重复注入。"),
    ("grant-address-28", "open", "", r"grant_addr_q", lambda b: b == 28,
     "测试使用的可缓存地址没有让该寄存器的 bit 28 翻转，相邻地址位均已命中。"),
    # V1.6 Soft IP top: port aliases of the groups above.
    ("ip-top-tied-constant", "constant", "NutShellCacheIpTop",
     r"m_axi_a[rw](len|size|burst|lock|cache|prot|qos|region)|m_axi_wstrb", lambda b: True,
     "IP 顶层 AXI 端口：突发属性固定为 8 拍 64 位 INCR（同 tied-constant），qos/region 在 NutShellCacheIpTop 中直接接 0。"),
    ("ip-top-read-id", "constant", "NutShellCacheIpTop", r"m_axi_arid|m_axi_rid", lambda b: b in (2, 3),
     "IP 顶层读 ID：4 项 refill MSHR 只用 2 位（同 memory-read-id）；流水读测试已用到全部 4 个 ID。"),
    ("ip-top-write-id-3", "constant", "NutShellCacheIpTop", r"m_axi_awid|m_axi_bid", lambda b: b == 3,
     "IP 顶层写 ID bit 3：写回不会由替换 Put 发起（同 memory-write-id-3）。"),
    ("ip-top-apb-counter-high", "open", "NutShellCacheIpTop", r"s_apb_prdata", lambda b: b >= 12,
     "IP 顶层 APB 读数据高位：仿真中计数值到不了 4096；CachePerformanceCsr 的 32 位读数据已在模块级逐位覆盖（同 apb-counter-high）。"),
]


def main():
    total = {}
    for path in cov.ALL:
        for key, count in cov.points(path, "v_toggle").items():
            total[key] = total.get(key, 0) + count
    groups = {rule[0]: [] for rule in RULES}
    unmatched, rows = [], []
    for (path, line, _, name), count in sorted(total.items(), key=lambda x: (x[0][0], x[0][1], x[0][3])):
        if count:
            continue
        full, _, edge = name.partition(":")
        base = re.sub(r"(\[\d+\])+$", "", full)
        indices = re.findall(r"\[(\d+)\]", full[len(base):])
        signal = base.split(".")[-1]
        bit = int(indices[-1]) if indices else 0
        module = path.split("/")[-1][:-3]
        for group, kind, where, pattern, test, _ in RULES:
            if (not where or where == module) and re.fullmatch(pattern, signal) and test(bit):
                groups[group].append(f"{module}.{signal}")
                rows.append((group, kind, path, line, full, edge))
                break
        else:
            unmatched.append((path, line, name))
    hit = sum(count > 0 for count in total.values())
    constant = sum(row[1] == "constant" for row in rows)
    print(f"| 项目 | 点数 |\n| --- | ---: |\n| 翻转点总数 | {len(total)} |\n| 已命中 | {hit} |")
    print(f"| 未命中，恒定 | {constant} |\n| 未命中，可翻转但未激励 | {len(rows) - constant} |")
    print(f"\n命中 {100 * hit / len(total):.2f}%；除去恒定点后 "
          f"{hit}/{len(total) - constant}（{100 * hit / (len(total) - constant):.2f}%）。")
    for kind, title in (("constant", "恒定的点"), ("open", "可翻转但未激励的点")):
        print(f"\n### {title}\n\n| 组 | 点数 | 理由 |\n| --- | ---: | --- |")
        for group, rule_kind, *_, reason in RULES:
            if rule_kind == kind:
                print(f"| `{group}` | {len(groups[group])} | {reason} |")
    if len(sys.argv) > 1:
        with open(sys.argv[1], "w", newline="") as stream:
            writer = csv.writer(stream, lineterminator="\n")
            writer.writerow(("group", "class", "file", "line", "signal", "edge"))
            writer.writerows(rows)
    if unmatched:
        sys.exit(f"{len(unmatched)} unhit toggle points match no rule: {unmatched[:10]}")


if __name__ == "__main__":
    main()
