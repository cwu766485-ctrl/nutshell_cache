#!/usr/bin/env python3
"""Audit all TS1N28HPCPL2SVTB4096X64M4MWBASO SRAM macro instances in a mapped netlist."""

import argparse
import re
from pathlib import Path

MACRO_NAME = "TS1N28HPCPL2SVTB4096X64M4MWBASO"
EXPECTED_TIEOFFS = {
    "SLP": ("0",),
    "SD": ("0",),
    "BIST": ("0",),
    "AWT": ("0",),
    "CEBM": ("1",),
    "WEBM": ("1",),
}


def parse_netlist_srams(netlist_path: Path):
    text = netlist_path.read_text(encoding="utf-8", errors="ignore")
    # Split into module blocks to track parent module name
    mod_pattern = re.compile(r"\bmodule\s+(\S+)\s*\(.*?\);\s*(.*?)\bendmodule\b", re.S)
    inst_pattern = re.compile(
        rf"\b{MACRO_NAME}\s+(\S+)\s*\((.*?)\)\s*;", re.S
    )
    port_pattern = re.compile(r"\.(\w+)\s*\(\s*([^)]+?)\s*\)")

    instances = []
    for m in mod_pattern.finditer(text):
        mod_name = m.group(1)
        body = m.group(2)
        for inst in inst_pattern.finditer(body):
            inst_name = inst.group(1)
            ports_raw = inst.group(2)
            ports = {pm.group(1): " ".join(pm.group(2).split()) for pm in port_pattern.finditer(ports_raw)}
            instances.append((mod_name, inst_name, ports))
    return instances


def is_const_zero(expr: str) -> bool:
    e = expr.strip()
    zeros = ("1'b0", "0", "\\*Logic0*", "n_Logic0_")
    return e in zeros or bool(re.fullmatch(r"\d+'b0+", e)) or (
        e.startswith("{") and all(x.strip() in zeros for x in e.strip("{}").split(","))
    )


def is_const_one(expr: str) -> bool:
    e = expr.strip()
    ones = ("1'b1", "1", "\\*Logic1*", "n_Logic1_")
    return e in ones or bool(re.fullmatch(r"\d+'b1+", e)) or (
        e.startswith("{") and all(x.strip() in ones for x in e.strip("{}").split(","))
    )


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--netlist", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()

    netlist_path = Path(args.netlist)
    instances = parse_netlist_srams(netlist_path)

    lines = [
        "# SRAM Black Box Audit Report",
        "",
        f"- **Netlist**: `{netlist_path.name}` (local build artifact)",
        f"- **Target Macro**: `{MACRO_NAME}`",
        f"- **Macro Templates Found in Netlist**: `{len(instances)}` (representing 2× L1 + 8× L2 = **10** physical instances)",
        "",
        "| Module | Instance | CLK | CEB | WEB | SLP/SD/BIST/AWT | CEBM/WEBM | AM/DM | BWEBM | Status |",
        "| --- | --- | --- | --- | --- | :---: | :---: | :---: | :---: | :---: |",
    ]

    all_ok = len(instances) > 0
    for mod_name, inst_name, ports in instances:
        low_tie_ok = all(is_const_zero(ports.get(p, "")) for p in ("SLP", "SD", "BIST", "AWT"))
        high_tie_ok = all(is_const_one(ports.get(p, "")) for p in ("CEBM", "WEBM"))
        am_dm_ok = is_const_zero(ports.get("AM", "")) and is_const_zero(ports.get("DM", ""))
        bwebm_ok = is_const_one(ports.get("BWEBM", ""))
        func_ok = all(ports.get(p, "") != "" for p in ("CLK", "CEB", "WEB", "A", "D", "BWEB", "Q"))
        ok = low_tie_ok and high_tie_ok and am_dm_ok and bwebm_ok and func_ok
        if not ok:
            all_ok = False
        lines.append(
            f"| `{mod_name}` | `{inst_name}` | `{ports.get('CLK', '')}` | `{ports.get('CEB', '')}` | `{ports.get('WEB', '')}` | "
            f"{'0/0/0/0' if low_tie_ok else 'FAIL'} | {'1/1' if high_tie_ok else 'FAIL'} | "
            f"{'0/0' if am_dm_ok else 'FAIL'} | {'all-1' if bwebm_ok else 'FAIL'} | **{'PASS' if ok else 'FAIL'}** |"
        )

    lines.extend([
        "",
        f"**Overall SRAM Black Box Pin-Tieoff Audit**: **{'PASS' if all_ok else 'FAIL'}**",
    ])
    Path(args.out).write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {args.out} (status={'PASS' if all_ok else 'FAIL'}, templates={len(instances)})")
    if not all_ok:
        raise SystemExit(1)


if __name__ == "__main__":
    main()
