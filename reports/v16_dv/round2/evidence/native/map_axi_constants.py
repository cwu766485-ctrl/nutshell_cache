"""Bind structurally constant AXI leaf bits to the current native point inventory."""
import argparse
import csv
import gzip
import hashlib
import io
import json
import re
from pathlib import Path


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("netlist", type=Path)
    args = parser.parse_args()
    evidence = Path(__file__).resolve().parent
    rtl = Path("rtl/bus/axi/LineMemoryAxi4Adapter.sv")
    module = json.loads(args.netlist.read_text())["modules"]["LineMemoryAxi4Adapter"]
    attributes = {"len": (8, 7), "size": (3, 3), "burst": (2, 1), "lock": (1, 0),
                  "cache": (4, 3), "prot": (3, 0)}
    constants = {}
    for channel in ("aw", "ar"):
        address = f"axi_{channel}addr"
        assert module["ports"][address]["bits"][:6] == ["0"] * 6
        constants.update({f"{address}[{bit}]": "0" for bit in range(6)})
        for field, (width, value) in attributes.items():
            port = f"axi_{channel}{field}"
            bits = [str((value >> bit) & 1) for bit in range(width)]
            assert module["ports"][port]["bits"] == bits, port
            constants.update({(port if width == 1 else f"{port}[{bit}]"): value
                              for bit, value in enumerate(bits)})
    assert len(constants) == 54
    source_hash = hashlib.sha256(rtl.read_bytes()).hexdigest()
    fields = ["dataset_id", "point_id", "identity", "source_sha256", "dataset_fingerprint",
              "constant_bit", "constant_value", "proof_group", "approval_status"]
    output = io.StringIO(newline="")
    writer = csv.DictWriter(output, fields, extrasaction="ignore", lineterminator="\n")
    writer.writeheader()
    counts = {}
    with gzip.open(evidence / "native-gap-matrix.csv.gz", "rt", newline="") as matrix:
        for row in csv.DictReader(matrix):
            if row["source"] != str(rtl) or row["metric"] != "toggle" or row["status"] != "OPEN":
                continue
            signal, _ = row["identity"].split("|")[2].rsplit(":", 1)
            if signal not in constants:
                continue
            assert row["source_sha256"] == source_hash
            assert re.fullmatch(r"RCP-TOGGLE-[A-F0-9]+", row["point_id"])
            writer.writerow({**row, "constant_bit": signal, "constant_value": constants[signal],
                             "proof_group": "AXI_LINE_ATTRIBUTES", "approval_status": "PENDING"})
            counts[row["dataset_id"]] = counts.get(row["dataset_id"], 0) + 1
    (evidence / "axi-line-constant-review.csv").write_text(output.getvalue())
    (evidence / "axi-line-constant-netlist-audit.json").write_text(json.dumps({
        "constants": constants,
        "dataset_mapped_points": counts,
        "netlist_sha256": hashlib.sha256(args.netlist.read_bytes()).hexdigest(),
        "rtl_sha256": source_hash,
    }, sort_keys=True, indent=2) + "\n")
    print(counts)


if __name__ == "__main__":
    main()
