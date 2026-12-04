#!/usr/bin/env python3
"""Union line/branch/toggle coverage over RTL source points.

Datasets elaborate different tops, so percentages cannot be added. This keys
every point by RTL file, line, column and outcome and asks whether any dataset
in the group hit it. Instances of one module share a point.
Run after `make coherence_coverage_audit`.
"""
import os
import subprocess
import tempfile

ROOT = "reports/coherence/"
WHITEBOX = ROOT + "datasets/whitebox_fi/whitebox_fi.dat"
NATURAL = ROOT + "datasets/natural/natural.dat"
FSM = ROOT + "datasets/fsm/fsm_clean.dat"
BLOCK = ROOT + "block_coverage/%s.dat"
AXI = BLOCK % "coherent_cache_axi_subsystem"
BLOCKS = [BLOCK % name for name in (
    "bus_blocks", "directory_controller", "directory_mshr_bank",
    "mesi_l1_controller", "shared_l2_directory_array", "shared_line_engine")]
GROUPS = (
    ("legal stimulus only (natural + AXI top)", [NATURAL, AXI]),
    ("subsystem white-box/fault + AXI top", [WHITEBOX, AXI]),
    ("all datasets", [WHITEBOX, NATURAL, FSM, AXI] + BLOCKS),
)


def is_rtl(path):
    return "/tb/" not in path and "/dv/" not in path


def short(path):
    return path.split("rtl/")[-1].lstrip("./")


def points(path, kind):
    result = {}
    with open(path, errors="replace") as stream:
        for line in stream:
            if not line.startswith("C '"):
                continue
            body, count = line[3:].rsplit("' ", 1)
            item = dict(f.split("\x02", 1) for f in body.split("\x01") if "\x02" in f)
            if item.get("page", "").split("/")[0] != kind or not is_rtl(item["f"]):
                continue
            key = (short(item["f"]), int(item["l"]), item.get("n"), item.get("o"))
            result[key] = result.get(key, 0) + int(count)
    return result


def lines(path):
    result, current = {}, ""
    with tempfile.TemporaryDirectory() as folder:
        info = os.path.join(folder, "line.info")
        subprocess.run(["verilator_coverage", "--write-info", info, "--filter-type",
                        "line", path], check=True, capture_output=True)
        with open(info) as stream:
            for line in stream:
                if line.startswith("SF:"):
                    current = line[3:].strip()
                elif line.startswith("DA:") and is_rtl(current):
                    number, count = line[3:].split(",")[:2]
                    result[(short(current), int(number))] = int(count)
    return result


def main():
    for title, paths in GROUPS:
        print(title)
        for kind, load in (("line", lines),
                           ("branch", lambda p: points(p, "v_branch")),
                           ("toggle", lambda p: points(p, "v_toggle"))):
            total = {}
            for path in paths:
                for key, count in load(path).items():
                    total[key] = total.get(key, 0) + count
            hit = sum(count > 0 for count in total.values())
            print(f"  {kind:6} {hit}/{len(total)} ({100 * hit / len(total):.2f}%)")
            if kind != "toggle" and len(total) - hit <= 10:
                for key, count in sorted(total.items()):
                    if count == 0:
                        print("    open:", *key)


if __name__ == "__main__":
    main()
