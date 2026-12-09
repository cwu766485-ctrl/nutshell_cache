import csv
import subprocess
import sys
import tempfile
from pathlib import Path


def sample(path, core, address):
    scopes = []
    identifiers = {}
    values = {}
    ports = ("valid", "ready", "addr", "write", "txn_id", "rdata")
    sources = ("hit_resp_valid_q", "early_resp_valid_q", "sec_resp_valid_q", "ctrl_resp_visible")
    properties = {"clock", "reset", *sources, "sram_rdata", "cpu_rd_hold_valid_q",
                  "array_cpu_data_valid", "response_owner", "response_owner_q"}
    prefix = f"cores[{core}]"
    selected = {}
    results = []
    t = 0

    def accept():
        get = lambda name: values.get(selected.get(name))
        if get("clock") != 0 or get("valid") != 1 or get("addr") != address:
            return
        mask = get("response_owner")
        if mask is None:
            mask = sum((get(name) or 0) << (3 - i) for i, name in enumerate(sources))
            mask = 1 << (mask.bit_length() - 1) if mask else 0
        owner = {8: "HUM", 4: "Early", 2: "Secondary", 1: "Controller"}.get(mask, "-")
        info = (core, t, *(get(p) if p not in {"addr", "rdata"} else f"{get(p):x}" for p in ports),
                owner, f"{get('sram_rdata'):016x}", get("array_cpu_data_valid"),
                get("cpu_rd_hold_valid_q"), get("response_owner_q"))
        results.append(info)

    in_header = True
    with path.open() as stream:
        for line in stream:
            if in_header:
                words = line.split()
                if line.startswith("$scope"):
                    scopes.append(words[2])
                elif line.startswith("$upscope"):
                    scopes.pop()
                elif line.startswith("$var") and "l1_cluster" in scopes:
                    _, _, _, code, name, *_ = words
                    for port in ports:
                        if name == f"cpu_resp_{port}[{core}]":
                            selected[port] = code
                    if name in properties and (prefix in scopes or name in {"clock", "reset"}):
                        selected[name] = code
                elif line.startswith("$enddefinitions"):
                    in_header = False
                    identifiers = set(selected.values())
                continue
            if line.startswith("#"):
                accept()
                t = int(line[1:])
            elif line.startswith("b"):
                bits, code = line[1:].split()
                if code in identifiers and set(bits) <= {"0", "1"}:
                    values[code] = int(bits, 2)
            elif line[0] in "01":
                code = line[1:].strip()
                if code in identifiers:
                    values[code] = int(line[0])
    accept()
    return results


def main():
    evidence = Path(__file__).resolve().parent
    writer = csv.writer(sys.stdout, lineterminator="\n")
    writer.writerow(("build", "seed", "core", "time", "valid", "ready", "address_hex", "write", "txn_id",
                     "response_hex", "source", "sram_rdata_hex", "array_word_valid", "array_hold_valid", "source_lock"))
    with tempfile.TemporaryDirectory() as directory:
        vcd = Path(directory) / "response.vcd"
        for build in ("baseline", "fixed"):
            for seed, core, addr in ((2655095687, 1, 0x00C70138), (15927274532, 0, 0x00640178)):
                source = evidence / f"{build}-{seed}.fst"
                subprocess.run(["fst2vcd", "-o", str(vcd), str(source)], check=True)
                samples = sample(vcd, core, addr)
                if not samples:
                    raise ValueError(f"No response samples for {source.name}")
                writer.writerows((build, seed, *row) for row in samples)


if __name__ == "__main__":
    main()
