"""Isolated V1.6 coverage evidence and fail-closed release check."""

from __future__ import annotations

import argparse
import csv
import gzip
import io
import json
from collections import Counter, defaultdict
from pathlib import Path

from dv.coverage import coverage_raw_runs as raw
from dv.coverage import rtl_coverage_dataset_manifest as inventory
from dv.coverage import rtl_release_gate as legacy
from dv.coverage.v16_coverage_views import coverage_views

ROOT = inventory.ROOT
OUT = ROOT / "reports/v16_dv"
RUN = OUT / "run"
AXI_TOP = "CoherentCacheAxiSubsystem_tb"
PROFILES = {
    "v16_response_hold": (AXI_TOP, "natural", "pre-store word, source contention, exactly-once retirement, reset, byte address echo and warm latency"),
    "v16_counter_boundary": (AXI_TOP, "whitebox", "CSR readback, real resident-hit increment, no refill"),
    "v16_axi_decerr": (AXI_TOP, "fault", "R/B handshake and drain, fail-stop, CSR and reset recovery"),
    "v16_secondary_grant_fault": (AXI_TOP, "fault", "both cores, real secondary ID, error isolation, CSR and reset recovery"),
    "v16_fault_status": (AXI_TOP, "fault", "exact owner-specific status, fail-stop, CSR and reset recovery"),
    "v16_replacement_fault": (AXI_TOP, "fault", "inconsistent victim metadata, replacement error and recovery"),
    "v16_core1_stale_put": (AXI_TOP, "natural", "race observed, both requests completed, dirty word preserved"),
    "v16_checked_addresses": (AXI_TOP, "natural", "cold-word scoreboard on both cores, eight word indices"),
    "v16_secondary_writeback": (AXI_TOP, "natural", "AW/W/B, line response ID, CPU completions and victim data"),
    **{f"axi_seed_{seed}": (AXI_TOP, "natural", "AXI memory scoreboard and protocol checks")
       for seed in (6699, 24301, 12648430, 195936478, 219540062)},
    "axi_existing_directed": (AXI_TOP, "mixed", "legacy directed scenario-specific scoreboards"),
    "shared_line_engine": ("SharedLineEngine_tb", "mixed", "grant address, payload, backpressure and fault checks"),
}
CAMPAIGNS = (
    "doctor", "coherence_v16_block_audit", "coherence_coverage_audit", "coherence_python_sva",
    "coherence_formal", "coherence_formal_system", "coherence_rtl_fsm_gate",
    "coherence_verify", "coherence_full_system_coverage",
    "coherence_full_system_cross_closure", "coherence_full_system_stress",
    "coherence_full_system_evidence_gate", "coherence_full_system_replay_closure",
    "coherence_hit_under_miss", "coherence_python_litmus",
)
BLOCK_DATASET_IDS = {meta["id"] for meta in inventory.DATASET_META.values()} - {"main_subsystem"}
HISTORICAL_PROFILES = {
    "apb-counter-high": {"v16_counter_boundary"},
    "axi-response-bit0": {"v16_axi_decerr"},
    "write-id-2": {"v16_secondary_writeback"},
    "symmetric-core1": {"v16_secondary_grant_fault", "v16_replacement_fault", "v16_core1_stale_put", "axi_subsystem"},
    "fault-status": {"v16_secondary_grant_fault", "v16_fault_status", "axi_subsystem"},
    "word-address": {"v16_response_hold", "v16_checked_addresses", "main_subsystem"},
    "grant-address-28": {"main_subsystem", "axi_subsystem", "shared_line_engine"},
}
CANDIDATES = {
    "word-address": "Review LSU alignment contract and accepted-request dataflow",
    "grant-address-28": "Implicit SharedLineEngine port tie-off and induction, pending review (reachability.md)",
}


def fingerprint() -> str:
    digest, _ = inventory.source_fingerprint()
    paths = sorted([*(ROOT / "scripts").rglob("*.sh"),
                    *ROOT.glob("benchmarks/*.py"), *ROOT.glob(".github/workflows/*.yml")])
    hashes = files_attestation(paths)
    return inventory.sha256_bytes(json.dumps([digest, hashes], sort_keys=True).encode())


def write_json(path: Path, value: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    pending = path.with_suffix(".tmp")
    pending.write_text(json.dumps(value, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    pending.replace(path)


def read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8")) if path.is_file() else {}


def files_attestation(paths) -> dict[str, str]:
    return {path.relative_to(ROOT).as_posix(): inventory.file_sha256(path) for path in paths}


def verified_file(name: str, digest: str) -> bool:
    path = (ROOT / name).resolve()
    return path.is_relative_to(ROOT) and path.is_file() and inventory.file_sha256(path) == digest


def attest_targeted(before: str) -> None:
    if before != fingerprint():
        raise ValueError("Verification inputs changed during the targeted runs")
    runs = {}
    for line in (RUN / "targeted-run.tsv").read_text().splitlines():
        name, top, rc = line.split("\t")
        if name in runs or PROFILES[name][0] != top:
            raise ValueError(f"Unexpected targeted run {name} / {top}")
        suffixes = (".log", ".dat", ".info") if int(rc) == 0 else (".log",)
        runs[name] = {"returncode": int(rc), "files": files_attestation(RUN / (name + suffix) for suffix in suffixes)}
    write_json(RUN / "targeted.json", {
        "source_fingerprint": before,
        "verilator": inventory._tool_version("verilator", ["--version"]),
        "runs": runs,
        "candidate_proof": files_attestation([RUN / "engine-grant-disabled.log"]),
    })


def valid_result(record: dict, before: str, paths: set[str]) -> bool:
    hashes = record.get("files", {})
    return (record.get("returncode") == 0 and record.get("source_fingerprint", before) == before
            and paths <= hashes.keys()
            and all(verified_file(name, digest) for name, digest in hashes.items()))


def targeted_inventory(before: str, source_hashes: dict) -> tuple[dict, list[dict]]:
    report = read_json(RUN / "targeted.json")
    scopes = {}
    datasets = {}
    for name, (top, scope, checker) in PROFILES.items():
        record = report.get("runs", {}).get(name, {})
        log, dat, info = (f"reports/v16_dv/run/{name}.{ext}" for ext in ("log", "dat", "info"))
        if report.get("source_fingerprint") != before or not valid_result(record, before, {log, dat, info}):
            scopes[name] = {"status": "FAIL" if record.get("returncode") not in (None, 0) else "OPEN",
                            "scope": scope, "checker": checker}
            continue
        hashes = record["files"]
        fingerprint_input = json.dumps([before, report["verilator"], name, top, hashes[dat], hashes[info]])
        datasets[name] = {
            "top": top, "scope": scope, "raw_file": dat, "line_info_file": info,
            "raw_sha256": hashes[dat], "line_info_sha256": hashes[info],
            "dataset_fingerprint": inventory.sha256_bytes(fingerprint_input.encode()),
            "verification_contract_sha256": before,
        }
        scopes[name] = {"status": "PASS", "scope": scope, "checker": checker, "files": hashes,
                        "raw_metrics": raw.metric_counts(raw.read_line_info(ROOT / info),
                                                        raw.read_points(ROOT / dat))[0]}
    # Keep per-run raw metrics; only inspect exact per-profile points for
    # historical obligations. Legacy release datasets are evaluated separately.
    rows = legacy.current_point_inventory({"datasets": datasets, "rtl_manifest": {
        "sources": sorted(raw.PRODUCT), "source_sha256": source_hashes,
    }})
    return scopes, rows


def approved_status(point: dict, decision: dict | None, before: str) -> str:
    if point["count"] > 0:
        return "HIT"
    if decision is None:
        return "OPEN"
    status = decision.get("status")
    if status not in {"APPROVED_WAIVER", "PROVEN_UNREACHABLE"}:
        return "OPEN"
    if status == "PROVEN_UNREACHABLE" and decision.get("proof_method") not in {
        "structural", "induction", "pdr", "exhaustive_state_space",
    }:
        return "OPEN"
    normalized = {**decision, "status": "REVIEWED_WAIVER" if status == "APPROVED_WAIVER" else status}
    return "OPEN" if legacy.validate_point_decision(point, normalized, ROOT, before) else status


def historical_obligations() -> list[dict]:
    with (ROOT / "docs/toggle_review_v1.3.2.csv").open(newline="") as stream:
        return [row for row in csv.DictReader(stream) if row["class"] == "open"]


def historical_rows(targeted: list[dict], release: list[dict], before: str, decisions: dict) -> list[dict]:
    matches = defaultdict(list)
    for point in [*targeted, *release]:
        if point["metric"] == "toggle":
            observation = point["identity"].split("|")[2]
            matches[(point["source"], observation)].append(point)
    rows = []
    for row in historical_obligations():
        group = row["group"]
        candidates = [
            point for point in matches["rtl/" + row["file"], f"{row['signal']}:{row['edge']}"]
            if point["dataset_id"] in HISTORICAL_PROFILES[group]
        ]
        if group == "grant-address-28" and row["file"].startswith("top/"):
            candidates += [
                point for point in matches["rtl/" + row["file"], f"{row['signal']}:{row['edge']}"]
                if point["dataset_id"] == "v16_checked_addresses"
            ]
        states = [(p, approved_status(p, decisions.get(p["point_id"]), before)) for p in candidates]
        hits = [(p, status) for p, status in states if status == "HIT"]
        # Grant address is a different reachability obligation under standalone
        # and integrated elaborations. An engine hit cannot close an AXI row.
        if group == "grant-address-28":
            row_scopes = {"shared_line_engine"} if row["file"].endswith("SharedLineEngine.sv") else {
                "main_subsystem", "axi_subsystem",
            }
            relevant = [(p, status) for p, status in states if p["dataset_id"] in row_scopes]
        else:
            relevant = states
        is_integrated_grant = group == "grant-address-28" and row["file"].startswith("top/")
        expected_scopes_present = not is_integrated_grant or {
            p["dataset_id"] for p, _ in relevant
        } == {"main_subsystem", "axi_subsystem"}
        if not expected_scopes_present:
            outcome = "OPEN"
        elif any(status == "HIT" for _, status in relevant):
            outcome = "HIT"
        elif relevant and all(status in {"PROVEN_UNREACHABLE", "APPROVED_WAIVER"} for _, status in relevant):
            outcome = "APPROVED_WAIVER" if any(status == "APPROVED_WAIVER" for _, status in relevant) else "PROVEN_UNREACHABLE"
        else:
            outcome = "OPEN"
        rows.append({**row, "status": outcome,
                     "point_ids": ";".join(p["point_id"] for p, _ in relevant),
                     "observed_point_ids": ";".join(p["point_id"] for p, _ in states),
                     "hit_evidence": ";".join(f"{p['dataset_id']}/{p['point_id']}" for p, _ in hits),
                     "candidate": CANDIDATES.get(group, "") if outcome == "OPEN" else ""})
    return rows


def write_csv(path: Path, rows: list[dict], fields: list[str]) -> None:
    def emit(stream: io.TextIOBase) -> None:
        writer = csv.DictWriter(stream, fieldnames=fields, extrasaction="ignore")
        writer.writeheader()
        writer.writerows(rows)

    if path.suffix == ".gz":
        with path.open("wb") as binary, gzip.GzipFile(fileobj=binary, filename="", mode="wb", mtime=0) as zipper:
            with io.TextIOWrapper(zipper, encoding="utf-8", newline="") as stream:
                emit(stream)
    else:
        with path.open("w", encoding="utf-8", newline="") as stream:
            emit(stream)


def generate(out: Path = OUT) -> dict:
    before = fingerprint()
    _, source_hashes = inventory.source_fingerprint()
    targeted, targeted_rows = targeted_inventory(before, source_hashes)
    campaign_records = read_json(RUN / "campaigns.json")
    campaign_status = {}
    for name in CAMPAIGNS:
        record = campaign_records.get(name, {})
        log = f"reports/v16_dv/run/campaigns/{name}.log"
        current = record.get("source_fingerprint") == before
        if current and valid_result(record, before, {log}):
            campaign_status[name] = "PASS"
        elif current and record.get("returncode") not in (None, 0):
            campaign_status[name] = "FAIL"
        else:
            campaign_status[name] = "OPEN"

    release_manifest = {}
    release_rows = []
    for campaign, ids in (("coherence_coverage_audit", None), ("coherence_v16_block_audit", BLOCK_DATASET_IDS)):
        if campaign_status[campaign] != "PASS":
            continue
        required = {p.relative_to(ROOT).as_posix()
                    for label, (dat, info, _) in raw.DATASETS.items()
                    if ids is None or inventory.DATASET_META[label]["id"] in ids for p in (dat, info)}
        if valid_result(campaign_records[campaign], before, required):
            release_manifest = inventory.build_manifest(ids)
            release_rows = legacy.current_point_inventory(release_manifest)
            break
        campaign_status[campaign] = "OPEN"

    decisions = read_json(OUT / "review_decisions.json").get("decisions", {})
    # Only explicitly mapped targeted toggle obligations can close a zero in
    # the same elaboration. Preserve both the official raw count and the
    # checked profile ID. Arbitrary incidental faults confer no credit.
    allowed = {("rtl/" + row["file"], f"{row['signal']}:{row['edge']}"): HISTORICAL_PROFILES[row["group"]]
               for row in historical_obligations()}
    scoped_hits = defaultdict(list)
    for point in targeted_rows:
        if point["metric"] != "toggle" or not point["count"]:
            continue
        key = (point["source"], point["identity"].split("|")[2])
        if point["dataset_id"] in allowed.get(key, set()):
            scoped_hits[point["elaborated_top"], point["source"], point["identity"]].append(point["point_id"])
    metrics = defaultdict(Counter)
    reviewed = []
    for point in release_rows:
        state = approved_status(point, decisions.get(point["point_id"]), before)
        counts = metrics[(point["dataset_id"], point["metric"])]
        if point["count"]:
            counts["raw_hit"] += 1
        elif point["metric"] == "toggle":
            witnesses = scoped_hits.get((point["elaborated_top"], point["source"], point["identity"]), [])
            if witnesses:
                state = "HIT"
                point["checked_profile_points"] = ";".join(witnesses)
        point["status"] = state
        counts[state] += 1
        if state in {"APPROVED_WAIVER", "PROVEN_UNREACHABLE"}:
            reviewed.append({**point, **decisions[point["point_id"]], "status": state})
    historical = historical_rows(targeted_rows, release_rows, before, decisions)
    historical_counts = Counter(row["status"] for row in historical)
    metric_rows = []
    for (dataset, metric), counts in sorted(metrics.items()):
        adjusted_denominator = counts["HIT"] + counts["OPEN"]
        metric_rows.append({
            "dataset": dataset, "metric": metric, "raw_hit": counts["raw_hit"], "raw_total": sum(counts[state] for state in ("HIT", "OPEN", "APPROVED_WAIVER", "PROVEN_UNREACHABLE")),
            "adjusted_hit": counts["HIT"], "adjusted_total": adjusted_denominator, "open": counts["OPEN"],
            "approved_waiver": counts["APPROVED_WAIVER"], "proven_unreachable": counts["PROVEN_UNREACHABLE"],
        })
    passed = (len(release_manifest.get("datasets", {})) == len(raw.DATASETS)
              and bool(release_rows) and not any(row["open"] for row in metric_rows)
              and len(historical) == 126 and not historical_counts["OPEN"]
              and all(row["status"] == "PASS" for row in targeted.values())
              and all(status == "PASS" for status in campaign_status.values()))
    out.mkdir(parents=True, exist_ok=True)
    fields = ["dataset_id", "metric", "point_id", "source", "source_line", "identity", "count", "status",
              "elaborated_top", "source_sha256", "dataset_fingerprint", "raw_coverage_sha256", "line_info_sha256",
              "checked_profile_points"]
    target_inventory = [{**p, "status": "HIT" if p["count"] else "OPEN"} for p in targeted_rows]
    write_csv(out / "coverage_gap_matrix.csv.gz", [*release_rows, *target_inventory], fields)
    write_csv(out / "historical_126.csv", historical, list(historical[0]))
    write_csv(out / "waiver_list.csv", reviewed, fields + [
        "rationale", "risk", "evidence_path", "evidence_sha256", "proof_method", "proof_ref",
        "approval_ref", "reviewed_by", "approved_by",
    ])
    write_csv(out / "testpoint_to_checker.csv", [
        {"testpoint": name, **entry} for name, entry in targeted.items()
    ], ["testpoint", "scope", "status", "checker"])
    functional = {}
    if campaign_status["coherence_full_system_evidence_gate"] == "PASS":
        closure_file = "reports/full_system/full_system_coverage_closure.json"
        if valid_result(campaign_records["coherence_full_system_evidence_gate"], before, {closure_file}):
            closure = read_json(ROOT / closure_file)
            functional = {name: closure[name] for name in (
                "required_bins_passed", "required_bins_total", "required_cross_bins_passed", "required_cross_bins_total",
            )}
    functional_closed = (bool(functional)
                         and functional["required_bins_passed"] == functional["required_bins_total"] > 0
                         and functional["required_cross_bins_passed"] == functional["required_cross_bins_total"] > 0)
    targeted_record = read_json(RUN / "targeted.json")
    candidate_proof = targeted_record.get("candidate_proof", {})
    if targeted_record.get("source_fingerprint") != before or not all(
        verified_file(path, digest) for path, digest in candidate_proof.items()
    ):
        candidate_proof = {}
    views = coverage_views(release_rows, targeted_rows, targeted)
    manifest = {
        "diagnostic_coverage_views": views,
        "status": "PASS" if passed and functional_closed else "OPEN", "source_fingerprint": before,
        "targeted": targeted, "campaigns": campaign_status, "campaign_evidence": campaign_records,
        "official_datasets": release_manifest, "metrics": metric_rows,
        "historical": dict(historical_counts), "functional": functional, "candidate_proof": candidate_proof,
    }
    write_json(out / "release_manifest.json", manifest)
    lines = ["# V1.6 DV Coverage Closure", "", f"Release gate **{manifest['status']}**. Source fingerprint `{before}`.",
             "", "## Historical 126 toggle points", "", "| Group | Hit | Proven | Waived | Open |",
             "| --- | ---: | ---: | ---: | ---: |"]
    for group in HISTORICAL_PROFILES:
        counts = Counter(row["status"] for row in historical if row["group"] == group)
        lines.append(f"| {group} | {counts['HIT']} | {counts['PROVEN_UNREACHABLE']} | {counts['APPROVED_WAIVER']} | {counts['OPEN']} |")
    lines += ["", "## Official code coverage", "",
              "| Dataset | Metric | Raw | Adjusted | Open |",
              "| --- | --- | ---: | ---: | ---: |"]
    for row in metric_rows:
        lines.append(f"| {row['dataset']} | {row['metric']} | {row['raw_hit']}/{row['raw_total']} | "
                     f"{row['adjusted_hit']}/{row['adjusted_total']} | {row['open']} |")
    if len(release_manifest.get("datasets", {})) != len(raw.DATASETS):
        lines += ["", "The current fingerprint has no complete, attested eight-dataset audit."]
    lines += ["", "## Diagnostic source coverage views", "",
              "| Scope | Metric | Hits | Instrumented | Excluded |",
              "| --- | --- | ---: | ---: | ---: |"]
    for scope, metrics in views.items():
        for metric, counts in metrics.items():
            lines.append(f"| {scope} | {metric} | {counts['hit']} | {counts['instrumented']} | {counts['excluded']} |")
    lines += ["", "The legal-only and injection rows describe the separately attested targeted profiles. "
              "The official point matrix retains the dataset-specific obligations. Native FSM points stay in the official table. "
              "RTL-derived critical instances are reported by the separate FSM campaign."]
    lines += ["", "Per-profile raw counts and checksums are in the release manifest. A profile's zero counts are "
              "diagnostic; required release point decisions apply to the official datasets and historical obligations.",
              "The independent RTL-derived FSM campaign is reported in the regression summary.",
              "", "[Point matrix](coverage_gap_matrix.csv.gz) · [Historical mapping](historical_126.csv) · "
              "[Waiver list](waiver_list.csv) · [Release manifest](release_manifest.json)"]
    (out / "coverage_report.md").write_text("\n".join(lines) + "\n", encoding="utf-8")
    regression = ["# V1.6 DV Regression Summary", "", "| Target | Result |", "| --- | --- |",
                  *(f"| `{name}` | {state} |" for name, state in campaign_status.items()),
                  "", "| Targeted profile | Stimulus | Result |", "| --- | --- | --- |",
                  *(f"| `{name}` | {row['scope']} | {row['status']} |" for name, row in targeted.items())]
    if functional:
        regression += ["", f"Required functional {functional['required_bins_passed']}/{functional['required_bins_total']}. "
                        f"Required cross {functional['required_cross_bins_passed']}/{functional['required_cross_bins_total']}."]
    (out / "regression_summary.md").write_text("\n".join(regression) + "\n", encoding="utf-8")
    return manifest


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_mutually_exclusive_group()
    modes.add_argument("--fingerprint", action="store_true")
    modes.add_argument("--attest-targeted", metavar="START_FINGERPRINT")
    modes.add_argument("--check", action="store_true")
    parser.add_argument("--output", type=Path, default=OUT, help="Directory for generated reports")
    args = parser.parse_args()
    if args.fingerprint:
        print(fingerprint())
        return 0
    if args.attest_targeted:
        attest_targeted(args.attest_targeted)
        return 0
    result = generate(args.output)
    print(f"V1.6 release gate {result['status']}. Historical points {result['historical']}")
    return int(args.check and result["status"] != "PASS")


if __name__ == "__main__":
    raise SystemExit(main())
