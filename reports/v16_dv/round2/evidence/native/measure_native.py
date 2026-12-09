"""Measure current independent native coverage without writing the strict gate ledger."""
import argparse
from collections import Counter, defaultdict
from pathlib import Path

from dv.coverage import coverage_raw_runs as raw
from dv.coverage import rtl_coverage_dataset_manifest as inventory
from dv.coverage import rtl_release_gate as legacy
from dv.coverage import v16_release as release
from dv.coverage.v16_coverage_views import coverage_views


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--main", type=Path, help="Directory with checked, merged coverage.dat and coverage.info")
    args = parser.parse_args()
    output = Path(__file__).resolve().parent
    source = release.fingerprint()
    if args.main is None:
        dataset_ids = release.BLOCK_DATASET_IDS
    else:
        dataset_ids = None
        label = "Full coherent subsystem regression"
        _, _, scope = raw.DATASETS[label]
        raw.DATASETS[label] = args.main.resolve() / "coverage.dat", args.main.resolve() / "coverage.info", scope
    manifest = inventory.build_manifest(dataset_ids)
    rows = legacy.current_point_inventory(manifest)
    profile_status, profiles = release.targeted_inventory(source, manifest["source_file_sha256"])

    allowed = defaultdict(set)
    for obligation in release.historical_obligations():
        key = "rtl/" + obligation["file"], f"{obligation['signal']}:{obligation['edge']}"
        allowed[key].update(release.HISTORICAL_PROFILES[obligation["group"]])
    witnesses = defaultdict(list)
    for point in profiles:
        if point["metric"] != "toggle" or not point["count"]:
            continue
        key = point["source"], point["identity"].split("|")[2]
        if point["dataset_id"] in allowed.get(key, ()):
            witnesses[point["elaborated_top"], point["source"], point["identity"]].append(point["point_id"])

    ledger = release.read_json(release.OUT / "review_decisions.json").get("decisions", {})
    counts = defaultdict(Counter)
    open_by_source = Counter()
    for point in rows:
        metric = point["metric"]
        key = point["elaborated_top"], point["source"], point["identity"]
        status = release.approved_status(point, ledger.get(point["point_id"]), source)
        if not point["count"] and metric == "toggle" and key in witnesses:
            status = "HIT"
            point["checked_profile_points"] = ";".join(witnesses[key])
        point["status"] = status
        counts[point["dataset_id"], metric][status] += 1
        counts[point["dataset_id"], metric]["raw_hit"] += bool(point["count"])
        if status == "OPEN":
            open_by_source[point["dataset_id"], metric, point["source"]] += 1
    historical = release.historical_rows(profiles, rows, source, ledger)
    views = coverage_views(rows, profiles, profile_status)
    by_metric = []
    for (dataset, metric), row in sorted(counts.items()):
        by_metric.append({"dataset": dataset, "metric": metric, **dict(row)})
    fields = ["dataset_id", "metric", "point_id", "source", "source_line", "identity", "count", "status",
              "elaborated_top", "source_sha256", "dataset_fingerprint", "raw_coverage_sha256",
              "line_info_sha256", "checked_profile_points"]
    release.write_csv(output / "native-gap-matrix.csv.gz", rows, fields)
    release.write_csv(output / "historical-mapping.csv", historical, list(historical[0]))
    release.write_csv(output / "open-by-source.csv",
                      [{"dataset": ds, "metric": metric, "source": rtl, "open": count}
                       for (ds, metric, rtl), count in sorted(open_by_source.items())],
                      ["dataset", "metric", "source", "open"])
    release.write_json(output / "native-measurement.json", {
        "verification_fingerprint": source,
        "strict_release_status": "OPEN",
        "inventory": manifest,
        "per_dataset": by_metric,
        "diagnostic_coverage_views": views,
        "historical": dict(Counter(row["status"] for row in historical)),
    })
    print(f"Measured {len(rows)} points across {len(manifest['datasets'])} independent native datasets")


if __name__ == "__main__":
    main()
