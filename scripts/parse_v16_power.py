#!/usr/bin/env python3
"""Parse PrimeTime PX power, hierarchy, and SAIF activity reports into CSV summaries."""

import argparse
import csv
import re
from pathlib import Path

WORKLOADS = [
    "idle",
    "l1_read_hit",
    "l1_write_hit",
    "l1_miss_l2_hit",
    "dram_refill",
    "dirty_writeback",
    "mesi_ping_pong",
    "mixed_random",
]


def to_mw(val_str: str, unit: str) -> float:
    val = float(val_str)
    u = unit.strip().lower()
    if u in ("mw", "milliwatt", "milliwatts"):
        return val
    if u in ("w", "watt", "watts"):
        return val * 1e3
    if u in ("uw", "microwatt", "microwatts"):
        return val * 1e-3
    if u in ("nw", "nanowatt", "nanowatts"):
        return val * 1e-6
    if u in ("pw", "picowatt", "picowatts"):
        return val * 1e-9
    raise ValueError(f"Unknown power unit: {unit}")


def parse_power_rpt(path: Path):
    text = path.read_text(encoding="utf-8", errors="ignore")
    # Match PT PX summary lines:
    # Net Switching Power  =   1.234e-03   (  12.34%)
    # Cell Internal Power  =   4.567e-02   (  45.67%)
    # Cell Leakage Power   =   5.678e-03   (  42.00%)
    # Total Power          =   5.258e-02   ( 100.00%)
    # First detect units in report header
    dyn_unit = "W"
    leak_unit = "W"
    m_du = re.search(r"Dynamic Power Units\s*=\s*\S+\s*\(([^)]+)\)|Dynamic Power Units\s*=\s*1(\w+)", text)
    if m_du:
        dyn_unit = m_du.group(1) or ("1" + m_du.group(2))
    m_lu = re.search(r"Leakage Power Units\s*=\s*\S+\s*\(([^)]+)\)|Leakage Power Units\s*=\s*1(\w+)", text)
    if m_lu:
        leak_unit = m_lu.group(1) or ("1" + m_lu.group(2))

    # Simpler: PT prints "1mW" or "1W" or "1nW"
    m_du2 = re.search(r"Dynamic Power Units\s*=\s*1([munp]?W)", text, re.I)
    if m_du2:
        dyn_unit = m_du2.group(1)
    m_lu2 = re.search(r"Leakage Power Units\s*=\s*1([munp]?W)", text, re.I)
    if m_lu2:
        leak_unit = m_lu2.group(1)

    def grab(label, unit_default):
        m = re.search(rf"{label}\s*=\s*([0-9eE.+\-]+)\s*(?:([munp]?W)\s*)?\(", text)
        if not m:
            m = re.search(rf"{label}\s*=\s*([0-9eE.+\-]+)", text)
            if not m:
                return 0.0
            return to_mw(m.group(1), unit_default)
        u = m.group(2) if m.group(2) else unit_default
        return to_mw(m.group(1), u)

    p_sw = grab(r"Net Switching Power", dyn_unit)
    p_int = grab(r"Cell Internal Power", dyn_unit)
    p_leak = grab(r"Cell Leakage Power", leak_unit)
    p_tot = grab(r"Total Power", dyn_unit)
    if p_tot == 0.0:
        p_tot = p_sw + p_int + p_leak
    return {
        "p_switch_mw": p_sw,
        "p_internal_mw": p_int,
        "p_leakage_mw": p_leak,
        "p_total_mw": p_tot,
    }


def parse_saif_audit_rpt(path: Path):
    text = path.read_text(encoding="utf-8", errors="ignore")
    res = {
        "total_nets": "",
        "annotated_nets": "",
        "annotated_pct": "",
        "seq_annotated_pct": "",
        "comb_annotated_pct": "",
        "mem_annotated_pct": "",
        "pi_annotated_pct": "",
    }
    in_toggle_section = True
    for line in text.splitlines():
        if "Static Probability Overview" in line:
            in_toggle_section = False
        if not in_toggle_section:
            continue
        m_net = re.match(r"^\s*Nets\s+([0-9]+)\(([0-9.]+%)\).*?([0-9]+)\s*$", line)
        if m_net:
            res["annotated_nets"] = m_net.group(1)
            res["annotated_pct"] = m_net.group(2)
            res["total_nets"] = m_net.group(3)
        m_pi = re.match(r"^\s*Primary Input\s+[0-9]+\(([0-9.]+%)\)", line)
        if m_pi:
            res["pi_annotated_pct"] = m_pi.group(1)
        m_seq = re.match(r"^\s*Sequential\s+[0-9]+\(([0-9.]+%)\)", line)
        if m_seq:
            res["seq_annotated_pct"] = m_seq.group(1)
        m_comb = re.match(r"^\s*Combinational\s+[0-9]+\(([0-9.]+%)\)", line)
        if m_comb:
            res["comb_annotated_pct"] = m_comb.group(1)
        m_mem = re.match(r"^\s*Memory\s+[0-9]+\(([0-9.]+%)\)", line)
        if m_mem:
            res["mem_annotated_pct"] = m_mem.group(1)
    return res


def parse_hier_rpt(path: Path):
    """Parse PT PX report_power -hierarchy table into {full_inst_path: total_mw}."""
    text = path.read_text(encoding="utf-8", errors="ignore")
    dyn_unit = "W"
    m_du2 = re.search(r"Dynamic Power Units\s*=\s*1([munp]?W)", text, re.I)
    if m_du2:
        dyn_unit = m_du2.group(1)

    rows = []
    in_table = False
    stack = []
    for line in text.splitlines():
        if re.match(r"\s*Hierarchy\s+Power\s+Power\s+Power\s+Power\s+%", line):
            in_table = True
            continue
        if not in_table:
            continue
        if line.strip().startswith("---"):
            continue
        if not line.strip() or line.strip() == "1":
            continue
        # Match: <indent><inst_name> [(module)]  int  sw  leak  tot  pct
        m = re.match(
            r"^(\s*)(\S+)(?:\s+\([^)]*\))?\s+([0-9eE.+\-]+)\s+([0-9eE.+\-]+)\s+([0-9eE.+\-]+)\s+([0-9eE.+\-]+)\s+([0-9.]+)\s*$",
            line,
        )
        if not m:
            continue
        indent = len(m.group(1))
        name = m.group(2)
        tot_mw = to_mw(m.group(6), dyn_unit)
        while stack and stack[-1][0] >= indent:
            stack.pop()
        stack.append((indent, name))
        full_path = "/".join(x[1] for x in stack)
        rows.append((full_path, tot_mw))
    return dict(rows)


def compute_3x3_breakdown(hier: dict):
    def get(suffix):
        for k, v in hier.items():
            if k == suffix or k.endswith("/" + suffix):
                return v
        return 0.0

    def sum_matching(substr):
        return sum(v for k, v in hier.items() if substr in k and k.endswith("u_data_sram"))

    top_tot = hier.get("NutShellCacheIpTop", 0.0)
    sub_tot = get("u_subsystem")
    core_tot = get("u_subsystem/cache_core")
    l1_cluster = get("u_subsystem/cache_core/l1_cluster")
    l2_array = get("u_subsystem/cache_core/l2_array")
    dir_ctrl = get("u_subsystem/cache_core/directory_controller")
    refill_mshr = get("u_subsystem/cache_core/memory_refill_mshr_bank")
    shared_le = get("u_subsystem/cache_core/shared_line_engine")
    l2_wr_arb = get("u_subsystem/cache_core/l2_line_write_arbiter")
    mem_adap = get("u_subsystem/memory_adapter")
    perf_csr = get("u_subsystem/performance_csr")
    mmio_rtr = get("u_subsystem/cache_core/mmio_router")
    req_arb = get("u_subsystem/cache_core/l1_cluster/request_arbiter")

    l1_ctrl_0 = get("cores_0__l1_controller")
    l1_ctrl_1 = get("cores_1__l1_controller")
    snoop_arb_0 = get("cores_0__l1_controller/req_snoop_arbiter")
    snoop_arb_1 = get("cores_1__l1_controller/req_snoop_arbiter")
    l1_arr_0 = get("cores_0__l1_array")
    l1_arr_1 = get("cores_1__l1_array")
    l1_sram_0 = get("cores_0__l1_array/u_data_sram")
    l1_sram_1 = get("cores_1__l1_array/u_data_sram")

    l2_sram_sum = sum(
        v for k, v in hier.items()
        if "/l2_array/g_data_bank_" in k and k.endswith("__u_data_sram")
    )

    l1_data_sram = l1_sram_0 + l1_sram_1
    l1_tag_meta = (l1_arr_0 - l1_sram_0) + (l1_arr_1 - l1_sram_1)
    l1_ctrl = (l1_ctrl_0 - snoop_arb_0) + (l1_ctrl_1 - snoop_arb_1)

    l2_data_sram = l2_sram_sum
    l2_dir_array = l2_array - l2_sram_sum
    l2_ctrl = shared_le + l2_wr_arb + mem_adap + perf_csr

    coh_mshr = dir_ctrl + refill_mshr
    coh_snoop_arb = snoop_arb_0 + snoop_arb_1 + req_arb
    l1_glue = l1_cluster - (l1_arr_0 + l1_arr_1 + l1_ctrl_0 + l1_ctrl_1 + req_arb)
    core_glue = core_tot - (l1_cluster + l2_array + dir_ctrl + refill_mshr + shared_le + l2_wr_arb + mmio_rtr)
    sub_glue = sub_tot - (core_tot + mem_adap + perf_csr)
    top_glue = top_tot - sub_tot
    coh_interconnect = mmio_rtr + l1_glue + core_glue + sub_glue + top_glue

    return {
        "total_mw": top_tot,
        "l1_data_sram_mw": l1_data_sram,
        "l1_tag_meta_mw": l1_tag_meta,
        "l1_controller_mw": l1_ctrl,
        "l2_data_sram_mw": l2_data_sram,
        "l2_directory_array_mw": l2_dir_array,
        "l2_controller_mw": l2_ctrl,
        "coh_mshr_bank_mw": coh_mshr,
        "coh_snoop_arbiter_mw": coh_snoop_arb,
        "coh_interconnect_mw": coh_interconnect,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--rpt-dir", required=True)
    parser.add_argument("--prefix", required=True)
    parser.add_argument("--corners", default="tt0p9v25c,ffg0p99v125c")
    args = parser.parse_args()

    rpt_dir = Path(args.rpt_dir)
    corners = [c.strip() for c in args.corners.split(",") if c.strip()]

    # 1. Power summary CSV
    summary_rows = []
    audit_rows = []
    hier_rows = []
    for c in corners:
        for wl in WORKLOADS:
            pwr_f = rpt_dir / f"{c}_{wl}_power.rpt"
            if not pwr_f.exists():
                continue
            p = parse_power_rpt(pwr_f)
            summary_rows.append({"corner": c, "workload": wl, **{k: f"{v:.4f}" for k, v in p.items()}})

            aud_f = rpt_dir / f"{c}_{wl}_saif_audit.rpt"
            if aud_f.exists():
                a = parse_saif_audit_rpt(aud_f)
                audit_rows.append({"corner": c, "workload": wl, **a})

            hier_f = rpt_dir / f"{c}_{wl}_power_hier.rpt"
            if hier_f.exists():
                h = parse_hier_rpt(hier_f)
                bk = compute_3x3_breakdown(h)
                hier_rows.append({"corner": c, "workload": wl, **{k: f"{v:.4f}" for k, v in bk.items()}})

    if summary_rows:
        out_p = rpt_dir / f"{args.prefix}_power_summary.csv"
        with out_p.open("w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(summary_rows[0].keys()))
            w.writeheader()
            w.writerows(summary_rows)
        print(f"Wrote {out_p}")

    if audit_rows:
        out_a = rpt_dir / f"{args.prefix}_annotation_audit.csv"
        with out_a.open("w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(audit_rows[0].keys()))
            w.writeheader()
            w.writerows(audit_rows)
        print(f"Wrote {out_a}")

    if hier_rows:
        out_h = rpt_dir / f"{args.prefix}_hier_breakdown.csv"
        with out_h.open("w", newline="") as f:
            w = csv.DictWriter(f, fieldnames=list(hier_rows[0].keys()))
            w.writeheader()
            w.writerows(hier_rows)
        print(f"Wrote {out_h}")


if __name__ == "__main__":
    main()
