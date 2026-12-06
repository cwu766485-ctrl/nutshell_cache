"""Validate maintained Markdown and measure the documentation migration."""
from collections import Counter, defaultdict
import csv
from functools import lru_cache
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import posixpath
import re
import subprocess
import tempfile
from urllib.parse import parse_qs, unquote, urlsplit

BASE = "0fae89a1d7f99d9eeaae5930292281291b023543"
TESTED = "35ab4963eb2e8b7ee5198028f94b2a5c76cc623c"
REMOTE = "https://github.com/cwu766485-ctrl/nutshell_cache.git"
OUTPUT = Path("docs/maintenance")
os.chdir(Path(__file__).resolve().parents[2])

INLINE = re.compile(r"\]\(\s*(?:<([^>]+)>|([^\s)]+))(?:\s+\"[^\"]*\")?\s*\)")
REFERENCE = re.compile(r"(?m)^\s*\[[^\]]+\]:\s*(?:<([^>]+)>|(\S+))")
TITLE = re.compile(r"(?m)^#{1,6}\s+(.+)$")
FENCED = re.compile(r"(?ms)^\s*(?:`{3,}|~{3,})[^\n]*\n.*?^\s*(?:`{3,}|~{3,})\s*$")
SHA = re.compile(r"(?i)\b(?:tested(?:[ _-](?:source|commit|sha|rtl|dv))*|source[ _-](?:sha|commit))(?:[ _-]*(?:sha|commit))*\s*[\" :=]*`?([0-9a-f]{7,40})\b")
ARCHIVE_PREFIXES = ("docs/archive/", "docs/letures/", "docs/releases/", "reports/final/",
                    "reports/full_system/", "reports/closure/", "reports/litmus/",
                    "reports/release_v1.3.2/", "rtl/legacy_l1/")
GENERATED = {
    "docs/coverage_audit_phase1.md": "dv/coverage/coherence_gap_review.py",
    "docs/coherence_coverage_gap_review.md": "dv/coverage/coherence_gap_review.py",
}
FROZEN = {"docs/coverage_v1.3.2.md", "docs/toggle_review_v1.3.2.md", "rtl/README.md"}
BASE_TYPES = {".md", ".pdf", ".txt", ".rst"}
EVIDENCE_TYPES = {".csv", ".json", ".log", ".info", ".dat", ".gz", ".sha256", ".vcd", ".fst", ".rpt"}


def git(*args, **kwargs):
    return subprocess.check_output(["git", *args], **kwargs)


def doc(path):
    return (Path(path).suffix.lower() in BASE_TYPES or Path(path).name in {"LICENSE", "NOTICE", "SHA256SUMS"}
            or Path(path).suffix.lower() in EVIDENCE_TYPES
            and path.startswith(("reports/", "docs/", "benchmarks/results/")))


def historical(path):
    return path.startswith(ARCHIVE_PREFIXES) or path in GENERATED


def active(path, body):
    return (path.endswith(".md") and not historical(path) and path not in FROZEN
            and "兼容入口" not in body.split("\n", 1)[0]
            and not body.startswith(("# Historical DV record", "# Historical benchmark result",
                                     "# Historical L1 MSHR proposal")))


def destinations(markdown):
    for pattern in (INLINE, REFERENCE):
        for match in pattern.finditer(FENCED.sub("", markdown)):
            yield match[1] or match[2]


def resolve(path, destination):
    url = urlsplit(destination)
    target = unquote(url.path)
    if url.scheme or url.netloc or target.startswith("/"):
        return None
    if not target:
        return path, unquote(url.fragment)
    return posixpath.normpath(posixpath.join(posixpath.dirname(path), target)), unquote(url.fragment)


def anchors(body):
    duplicate = Counter()
    result = set(re.findall(r"<a\s+(?:id|name)=['\"]([^'\"]+)", body))
    for title in TITLE.findall(FENCED.sub("", body)):
        slug = re.sub(r"[^\w\- ]", "", title.lower().strip()).replace(" ", "-")
        counter = duplicate[slug]
        result.add(f"{slug}-{counter}" if counter else slug)
        duplicate[slug] += 1
    return result


@lru_cache
def before(path):
    if Path(path).suffix not in {".md", ".txt", ".rst", ".json", ".csv"}:
        return ""
    return git("show", f"{BASE}:{path}").decode(errors="replace")


@lru_cache
def after(path):
    if Path(path).suffix not in {".md", ".txt", ".rst", ".json", ".csv"}:
        return ""
    return Path(path).read_text(errors="replace")


def gitfiles():
    with tempfile.TemporaryDirectory() as directory:
        env = {**os.environ, "GIT_INDEX_FILE": str(Path(directory) / "index")}
        git("read-tree", BASE, env=env)
        original = git("ls-files", "-z", env=env).decode().strip("\0").split("\0")
    current = git("ls-files", "-z").decode().strip("\0").split("\0")
    return original, current


def link_audit(files, reader, heads, tags, include_frozen=False, include_entries=False):
    dirs = {str(parent) for name in files for parent in PurePosixPath(name).parents}
    available = set(files) | dirs
    issues = []
    checked = Counter()
    for path in files:
        if not path.endswith(".md"):
            continue
        body = reader(path)
        compatibility = include_entries and (
            "兼容入口" in body.split("\n", 1)[0] or body.startswith(
                ("# Historical DV record", "# Historical benchmark result", "# Historical L1 MSHR proposal"))
        )
        if not active(path, body) and not compatibility and not (include_frozen and
                (path in FROZEN or path.startswith("reports/release_v1.3.2/"))):
            continue
        for destination in destinations(body):
            local = resolve(path, destination)
            if local:
                target, anchor = local
                checked["relative"] += 1
                if target not in available:
                    issues.append({"file": path, "link": destination, "kind": "missing_path"})
                elif anchor and target.endswith(".md") and anchor not in anchors(reader(target)):
                    issues.append({"file": path, "link": destination, "kind": "missing_anchor"})
            else:
                url = urlsplit(destination)
                if url.netloc != "github.com" or not url.path.startswith("/cwu766485-ctrl/nutshell_cache/"):
                    continue
                tail = url.path.removeprefix("/cwu766485-ctrl/nutshell_cache/")
                branch = parse_qs(url.query).get("branch", [])
                branch.extend(q.removeprefix("branch:") for q in parse_qs(url.query).get("query", [])
                              if q.startswith("branch:"))
                if tail.startswith(("tree/", "blob/")):
                    refpath = tail.split("/", 1)[1]
                    ref = next((r for r in sorted(heads | tags, key=len, reverse=True)
                                if refpath == r or refpath.startswith(r + "/")), refpath.split("/", 1)[0])
                    if re.fullmatch(r"[a-f\d]{7,40}", ref):
                        checked["pinned_refs"] += 1
                    else:
                        branch.append(ref)
                for ref in branch:
                    checked["branch_or_tag"] += 1
                    if ref not in heads | tags:
                        issues.append({"file": path, "link": destination, "kind": "missing_branch_or_tag"})
    return {"checked": dict(checked), "issues": issues}


def write_csv(path, fields, rows):
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.writer(handle, lineterminator="\n")
        writer.writerow(fields)
        writer.writerows(rows)


def index(original, current, actions):
    old_documents = [path for path in original if doc(path)]
    inbound = defaultdict(set)
    outgoing = defaultdict(set)
    for path in old_documents:
        for dest in destinations(before(path)):
            local = resolve(path, dest)
            outgoing[path].add(dest)
            if local:
                inbound[local[0]].add(path)
    history = {}
    date = ""
    for line in git("-c", "core.quotePath=false", "log", BASE, "--format=@@%as", "--name-only", "--no-renames", text=True).splitlines():
        if line.startswith("@@"):
            date = line[2:]
        elif line:
            history.setdefault(line, date)
    frozen = set()
    for manifest in ("reports/release_v1.3.2/SHA256SUMS", "reports/final/SHA256SUMS"):
        frozen |= {line.split(maxsplit=1)[1] for line in Path(manifest).read_text().splitlines()}
    frozen |= FROZEN
    identical = defaultdict(list)
    for path in old_documents:
        body = before(path).strip()
        if body:
            identical[hashlib.sha256(body.encode()).hexdigest()].append(path)
    dependency_sources = {
        path: Path(path).read_text(errors="replace")
        for path in current if path in ("Makefile", "reports/final/build_report_pdf.py")
        or path.startswith(("scripts/", ".github/", "dv/coverage/")) and Path(path).suffix in {".py", ".sh", ".yml"}
    }
    known_deps = {"docs/cache.md": "dv/coverage/rtl_coverage_dataset_manifest.py"}
    rows = []
    move = []
    for path in old_documents:
        content = before(path)
        header = TITLE.search(content)
        purpose = header[1] if header else Path(path).name
        historical_path = (historical(path) or path.startswith("benchmarks/results/")
                           or actions.get(path, [""])[0] == "ARCHIVE")
        authority = ("release evidence" if path.startswith("reports/release_v1.3.2/") or path in FROZEN or path == "docs/toggle_review_v1.3.2.csv"
                     else "historical evidence" if historical_path else "maintained entry")
        digest = SHA.search(content[:16000])
        source = digest[1] if digest else TESTED if authority == "release evidence" else ""
        version = ("v1.3.2" if authority == "release evidence"
                   else ("historical / source-specific" if historical_path else "v1.3.2 maintained scope"))
        dependencies = sorted(p for p, source_text in dependency_sources.items() if path in source_text)
        if path.startswith("dv/blocks/") and Path(path).name in ("README.md", "testplan.md"):
            dependencies.append("dv/coverage/rtl_coverage_dataset_manifest.py")
        if path in known_deps:
            dependencies.append(known_deps[path])
        if path in GENERATED:
            recommendation = ["GENERATED", path, "high · script output path preserved"]
        elif path in frozen or path.endswith("SHA256SUMS"):
            recommendation = ["KEEP", path, "high · frozen checksum or release source"]
        elif path in actions:
            recommendation = actions[path]
        elif historical_path:
            recommendation = ["ARCHIVE", path, "retained and indexed in place"]
        elif path in current and after(path) != content and Path(path).suffix in {".md", ".txt", ".rst", ".json", ".csv"}:
            recommendation = ["UPDATE", path, "low · path retained"]
        else:
            recommendation = ["KEEP", path, "reviewed in place"]
        action, target, risk = recommendation
        stale = ("replaced by maintained entry" if action in {"REWRITE","MERGE"} else
                 "historical context only" if action == "ARCHIVE" else "")
        fingerprint = hashlib.sha256(content.strip().encode()).hexdigest()
        duplicate = "|".join(sorted({candidate for candidate in identical[fingerprint] if candidate != path}
                                    | ({target} if action == "MERGE" else set())))
        rows.append([path, Path(path).suffix.lstrip(".") or "manifest", purpose, version, source,
                     history.get(path, ""), authority, duplicate, stale, "|".join(sorted(inbound[path])),
                     "|".join(sorted(outgoing[path])), "|".join(sorted(set(dependencies))), action, target, risk, "baseline"])
        if action != "KEEP" or path != target:
            move.append([path, action, target, risk])
    current_inbound = defaultdict(set)
    for path in current:
        if path.endswith(".md"):
            for dest in destinations(after(path)):
                local = resolve(path, dest)
                if local:
                    current_inbound[local[0]].add(path)
    for path in sorted(set(current) - set(original)):
        if not doc(path):
            continue
        history_only = historical(path)
        action = "ARCHIVE" if history_only else "UPDATE"
        output_file = path in {"docs/maintenance/document_inventory.csv",
                               "docs/maintenance/document_migration_map.csv",
                               "docs/maintenance/documentation_link_check.json"}
        body = "" if output_file else after(path)
        title = TITLE.search(body)
        rows.append([path, Path(path).suffix.lstrip("."), title[1] if title else Path(path).name,
                     "historical / source-specific" if history_only else "v1.3.2 maintained scope",
                     "", "2026-12-06", "historical evidence" if history_only else "maintained entry",
                     "", "", "|".join(sorted(current_inbound[path])),
                     "|".join(sorted(set(destinations(body)))), "", action, path,
                     "new documentation path", "added"])
        if not path.startswith("docs/maintenance/"):
            move.append(["", action, path, "new documentation path"])
    write_csv(OUTPUT/"document_inventory.csv", ["file_path","document_type","purpose","applicable_version",
              "applicable_source_sha","last_updated","authority_level","duplicate_content","outdated_claims",
              "incoming_references","outgoing_references","script_dependencies","recommended_action","target_path",
              "migration_risk","inventory_phase"], rows)
    write_csv(OUTPUT/"document_migration_map.csv", ["source","action","target","risk"], move)
    return len(old_documents), dict(Counter(row[12] for row in rows if row[-1] == "baseline"))


def main():
    import argparse
    parser = argparse.ArgumentParser()
    parser.add_argument("--inventory-actions", type=Path)
    parser.add_argument("--refresh-inventory", action="store_true")
    parser.add_argument("--online", action="store_true")
    args = parser.parse_args()
    original, current = gitfiles()
    heads = {"main", "nutshell_v1.4_soft_ip_preparation", "nutshell_v1.5_asic_syn_sta", "nutshell_v1.4_asic_syn_sta", "docs/final-consolidation"}
    tags = {"v1.0_mesi_baseline", "v1.1_integration", "v1.2_performance", "v1.3_performance",
            "v1.3.2", "v1.3.2_dv_release"}
    if args.online:
        refs = dict(tuple(line.split()[::-1]) for line in git("ls-remote", "--heads", "--tags", REMOTE, text=True).splitlines())
        heads = {p.removeprefix("refs/heads/") for p in refs if p.startswith("refs/heads/")}
        tags = {p.removeprefix("refs/tags/") for p in refs if p.startswith("refs/tags/")}
        assert {"main", "nutshell_v1.4_asic_syn_sta"} <= heads
        published_tags = {
            "v1.0_mesi_baseline": "c47c08fcd9ba9a276d6c2a96e6b11e6c14965802",
            "v1.1_integration": "9ff6c66cdbb83d1dd1c9e905d8b18436d19de18f",
            "v1.2_performance": "06008c83680c19b46139908f7138eb75ed804129",
            "v1.3_performance": "3932487065141b0e8356b5d007d3e63027bbc629",
            "v1.3.2^{}": BASE,
            "v1.3.2_dv_release": BASE,
        }
        assert all(refs["refs/tags/" + tag] == sha for tag, sha in published_tags.items())
    pristine = link_audit(original, before, heads, tags, include_frozen=True)
    maintained = link_audit(current, after, heads, tags, include_entries=True)
    frozen = link_audit(current, after, heads, tags, include_frozen=True, include_entries=True)
    frozen_issues = [issue for issue in frozen["issues"] if issue not in maintained["issues"]]
    make_targets = set(re.findall(r"(?m)^([a-z][a-z_0-9]+):", Path("Makefile").read_text()))
    requested = set()
    for path in current:
        body = after(path) if path.endswith(".md") else ""
        if body and active(path, body):
            requested.update(re.findall(r"\bmake(?:\s+\w+=\S+)*\s+((?:coherence_\w+)|doctor|gen_dut|test_slow|mega_random|benchmark|formal|test)\b", body))
    missing_targets = sorted(requested - make_targets)
    fsm_alias = {"file": "reports/release_v1.3.2/fsm_summary.md", "link": "transition_matrix.csv", "kind": "missing_path"}
    assert all(issue == fsm_alias for issue in frozen_issues), frozen_issues
    manifest = json.loads(Path("reports/release_v1.3.2/manifest.json").read_text())
    assert manifest["tested_commit"] == TESTED and manifest["status"] == "PASS"
    git("cat-file", "-e", f"{TESTED}^{{commit}}")
    git("merge-base", "--is-ancestor", TESTED, BASE)
    assert git("diff", "--quiet", TESTED, BASE, "--", "rtl/") == b""

    expected = {"line": (1157,1157), "branch": (709,710), "toggle": (32806,35328)}
    for key,(hit,total) in expected.items():
        assert manifest["coverage"][key] == {"hit":hit,"total":total}
    assert manifest["coverage"]["fsm_native"] == {"fsm_state":[14,14], "fsm_arc":[12,12]}
    assert manifest["coverage"]["fsm_rtl_derived"] == "CLOSED"
    assert manifest["coverage"]["toggle"]["total"] - manifest["approvals"]["toggle_points"]["constant"] == 32932
    report = Path("docs/verification/VERIFICATION_REPORT.md").read_text()
    assert all(f"{hit}/{total}" in report for hit,total in expected.values()) and "32806/32932" in report
    for line in Path("reports/release_v1.3.2/SHA256SUMS").read_text().splitlines():
        digest, path = line.split(maxsplit=1)
        if not path.startswith("rtl/") or path == "rtl/README.md":
            assert hashlib.sha256(Path(path).read_bytes()).hexdigest() == digest, path
    geometry = {
        "rtl/top/CoherentCacheSubsystem.sv": [r"NUM_MSHRS\s*=\s*4", r"L1_SETS\s*=\s*128",
                                              r"L2_SETS\s*=\s*512", r"\.WAYS\(8\)"],
        "rtl/top/CoherentCacheAxiSubsystem.sv": [r"AXI_MAX_OUTSTANDING\s*=\s*4"],
        "rtl/cluster/DualL1MesiCluster.sv": [r"\.WAYS\(4\)"],
        "rtl/common/CoherenceProtocol.sv": [r"ADDR_WIDTH\s*=\s*32", r"WORD_BYTES\s*=\s*8",
                                            r"LINE_BEATS\s*=\s*8", r"TXN_ID_WIDTH\s*=\s*4"],
        "rtl/interconnect/CpuMmioRouter.sv": [r"3000_0000", r"8000_0000"],
        "rtl/bus/axi/LineMemoryAxi4Adapter.sv": [r"axi_arlen\s*=\s*8'd7", r"axi_awlen\s*=\s*8'd7"],
    }
    for path, terms in geometry.items():
        source = Path(path).read_text()
        assert all(re.search(term, source) for term in terms), path
    spec = Path("docs/design/SPECIFICATION.md").read_text()
    assert "| 128 | 4 | 32 KiB |" in spec and "| 512 | 8 | 256 KiB |" in spec
    assert "0x3000_0000" in spec and "0x7fff_ffff" in spec
    assert manifest["source_fingerprint"] in report
    for fl in ("rtl/Coherence.files.f", "rtl/NutShellCacheIp.files.f"):
        for f in Path(fl).read_text().splitlines():
            f = f.strip()
            if f and not f.startswith("#"):
                assert Path("rtl", f).is_file(), f
    assert Path("rtl/top/NutShellCacheIpTop.sv").is_file()
    assert Path("rtl/sram/SramSpWrapper.sv").is_file()
    frozen_prefixes = ("tests/", ".github/", "reports/release_v1.3.2/", "Makefile", "requirements-dv.txt")

    changes = git("diff", "--name-only", BASE, "--", *frozen_prefixes, text=True).splitlines()
    assert not changes, changes
    for path in original:
        if path.startswith("dv/blocks/") and path.endswith("/testplan.md"):
            assert before(path).split("\n", 1)[1] in after(path), path
    obligations = Path("docs/verification/VERIFICATION_PLAN.md").read_text()
    for path in ("docs/testplan_to_coverage_matrix.md", "docs/dv/full_system_scenario_testplan.md",
                 "docs/dv/full_system_interface_transaction_matrix.md", "docs/dv/verification_traceability_matrix.md"):
        tokens = set(re.findall(r"\b(?:[A-Z]+-)?(?:CR|SC|FS-D|D)\d{2}\b|\bFS\.[A-Z_]+(?:\.[A-Z_]+)+", before(path)))
        assert all(token in obligations for token in tokens), path
    counts = {"baseline_documents": sum(doc(path) for path in original),
              "active_markdown": sum(active(path, after(path)) for path in current if path.endswith(".md"))}
    if args.inventory_actions:
        decisions = json.loads(args.inventory_actions.read_text())
        _, counts["inventory_actions"] = index(original, current, decisions)
    elif args.refresh_inventory:
        with (OUTPUT/"document_migration_map.csv").open(encoding="utf-8") as handle:
            decisions = {row["source"]: [row["action"], row["target"], row["risk"]]
                         for row in csv.DictReader(handle) if row["source"]}
        _, counts["inventory_actions"] = index(original, current, decisions)
    else:
        with (OUTPUT/"document_inventory.csv").open(encoding="utf-8") as handle:
            counts["inventory_actions"] = dict(Counter(row["recommended_action"]
                for row in csv.DictReader(handle) if row["inventory_phase"] == "baseline"))
    output = {"baseline": BASE, "tested_commit": TESTED, "counts": counts,
              "active_markdown": maintained, "baseline_issues": pristine["issues"],
              "preserved_frozen_link_issues": frozen_issues, "missing_make_targets": missing_targets,
              "validated_make_targets": sorted(requested), "release_sha256": "PASS",
              "source_sha_metrics_architecture_and_testplans": "PASS",
              "checked_remote_refs": args.online}
    (OUTPUT/"documentation_link_check.json").write_text(json.dumps(output, indent=2, ensure_ascii=False)+"\n")
    print(json.dumps(output, ensure_ascii=False))
    return bool(maintained["issues"] or missing_targets)


if __name__ == "__main__":
    raise SystemExit(main())
