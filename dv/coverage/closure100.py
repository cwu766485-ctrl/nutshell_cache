"""Main Top 100% code-coverage closure: every point hit or dispositioned.

Closure definition (agreed for v1.3):

* ``legal``   - hit by a legal Main Top profile (normal traffic, directed legal
                sequences, external reset sweeps).
* ``fault``   - hit only by a Main Top fault-injection profile (malformed
                payload at a child module input port, never Ready/state
                forcing). Reported separately; still counts as closed.
* ``python``  - hit only by the Picker/Toffee ``coherent_python`` dataset,
                matched to the same CoherentCacheSubsystem instance by source
                position and relative hierarchy. Secondary evidence.
* ``waived``  - matched by an entry in ``closure100_waivers.json`` that names
                a formal proof or a structural argument. Reported separately.
* ``OPEN``    - none of the above.

Line, branch, FSM-state and FSM-arc points must have zero OPEN for closure.
Toggle points are closed per signal group (waivers may match a whole signal
by ``signal`` and an optional ``bits`` list).

Usage:
    python3 -m dv.coverage.closure100 --run-dir reports/coherence/r6_final \
        [--python-dat reports/python_code_coverage/coherent_python/merged.dat] \
        [--out-dir reports/coherence/closure100] [--check]
"""

from __future__ import annotations

import argparse
import csv
import json
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

from dv.coverage import coherence_gap_review as audit
from dv.coverage.python_code_coverage import SUBSYSTEM_PREFIXES

ROOT = audit.ROOT
PRODUCT = audit.read_manifest()
KINDS = ("line", "branch", "fsm_state", "fsm_arc", "toggle")
STRICT = ("line", "branch", "fsm_state", "fsm_arc")
WAIVERS = Path(__file__).with_name("closure100_waivers.json")
FAULT_PREFIX = "fault_"
EXCLUDED_PROFILES = {"legal", "fault", "comprehensive"}  # merged outputs


def _strip(value: str, prefixes) -> str:
    for prefix in prefixes:
        value = value.replace(prefix, "")
    return value


def read_points(path: Path, prefixes) -> dict[tuple, dict]:
    """Points keyed independently of the enclosing top, with metadata."""
    points: dict[tuple, dict] = {}
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if not raw.startswith("C ") or "'" not in raw:
            continue
        try:
            fields = dict(c.split("\x02", 1) for c in raw.split("'", 2)[1].split("\x01")
                          if "\x02" in c)
            count = int(raw.rsplit(" ", 1)[1])
        except (IndexError, ValueError):
            continue
        kind = fields.get("t", "")
        source = audit.canonical_path(fields["f"]) if fields.get("f") else ""
        if kind not in KINDS or source not in PRODUCT:
            continue
        o = _strip(fields.get("o", ""), prefixes)
        h = _strip(fields.get("h", ""), prefixes)
        key = (source, kind, fields.get("l", ""), fields.get("n", ""),
               fields.get("S", ""), o, h)
        entry = points.setdefault(key, {"count": 0, "source": source, "kind": kind,
                                        "line": int(fields.get("l") or 0), "outcome": o,
                                        "hier": h, "lines": fields.get("S", "")})
        entry["count"] += count
    return points


def resolve_anchor(item: dict) -> list[int]:
    """Turn an anchor into RTL line numbers so waivers survive line shifts.

    ``anchor`` is a full source line (compared after stripping whitespace)
    that must occur exactly ``expect`` times (default 1); each occurrence
    yields lines ``occurrence + offset`` .. ``+ span - 1``.
    """
    anchor = item["anchor"]
    source = ROOT / item["source"]
    text = source.read_text(encoding="utf-8").splitlines()
    hits = [i + 1 for i, line in enumerate(text) if line.strip() == anchor.strip()]
    expect = item.get("expect", 1)
    if len(hits) != expect:
        raise ValueError(f"waiver {item['id']}: anchor {anchor!r} matched {len(hits)} "
                         f"line(s) in {item['source']}, expected {expect}")
    offset, span = item.get("offset", 0), item.get("span", 1)
    return [h + offset + k for h in hits for k in range(span)]


def load_waivers(path: Path) -> list[dict]:
    if not path.is_file():
        return []
    data = json.loads(path.read_text(encoding="utf-8"))
    for item in data:
        if "anchor" in item:
            if "lines" in item:
                raise ValueError(f"waiver {item['id']}: use either anchor or lines")
            item["lines"] = resolve_anchor(item)
        for field in ("id", "kinds", "source", "disposition", "evidence"):
            if field not in item:
                raise ValueError(f"waiver missing {field}: {item}")
        if item["disposition"] not in ("unreachable_formal", "unreachable_structural",
                                       "toggle_structural"):
            raise ValueError(f"bad disposition in {item['id']}")
    return data


def waiver_for(meta: dict, waivers: list[dict]) -> dict | None:
    for item in waivers:
        if meta["kind"] not in item["kinds"] or not meta["source"].endswith(item["source"]):
            continue
        if "lines" in item and meta["line"] not in item["lines"]:
            continue
        if "outcome_regex" in item and not re.search(item["outcome_regex"], meta["outcome"]):
            continue
        if "hier_regex" in item and not re.search(item["hier_regex"], meta["hier"]):
            continue
        return item
    return None


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--run-dir", type=Path, required=True)
    ap.add_argument("--python-dat", type=Path)
    ap.add_argument("--out-dir", type=Path)
    ap.add_argument("--waivers", type=Path, default=WAIVERS)
    ap.add_argument("--check", action="store_true", help="exit 1 on any strict OPEN point")
    args = ap.parse_args()

    sv_prefix = SUBSYSTEM_PREFIXES["sv_main"]
    profiles = sorted(p for p in args.run_dir.glob("*.dat") if p.stem not in EXCLUDED_PROFILES)
    if not profiles:
        print(f"no profiles in {args.run_dir}", file=sys.stderr)
        return 2
    legal: dict[tuple, int] = defaultdict(int)
    fault: dict[tuple, int] = defaultdict(int)
    first_hit: dict[tuple, str] = {}
    universe: dict[tuple, dict] = {}
    for prof in profiles:
        pts = read_points(prof, sv_prefix)
        target = fault if prof.stem.startswith(FAULT_PREFIX) else legal
        for key, meta in pts.items():
            universe.setdefault(key, meta)
            target[key] += meta["count"]
            if meta["count"] and key not in first_hit:
                first_hit[key] = prof.stem
    python: dict[tuple, int] = {}
    if args.python_dat and args.python_dat.is_file():
        python = {k: m["count"] for k, m in
                  read_points(args.python_dat, SUBSYSTEM_PREFIXES["coherent_python"]).items()}
    waivers = load_waivers(args.waivers)
    used = Counter()

    rows = []
    status_counts = {k: Counter() for k in KINDS}
    for key, meta in universe.items():
        if legal.get(key):
            status, evidence = "legal", first_hit.get(key, "")
        elif fault.get(key):
            status, evidence = "fault", first_hit.get(key, "")
        elif python.get(key):
            status, evidence = "python", "coherent_python"
        else:
            w = waiver_for(meta, waivers)
            if w:
                status, evidence = "waived", w["id"]
                used[w["id"]] += 1
            else:
                status, evidence = "OPEN", ""
        status_counts[meta["kind"]][status] += 1
        rows.append({**{k: meta[k] for k in ("kind", "source", "line", "outcome", "hier")},
                     "status": status, "evidence": evidence})

    rows.sort(key=lambda r: (r["status"] != "OPEN", r["kind"], r["source"], r["line"]))
    lines = ["# Main Top code-coverage closure (100% = every point closed)", "",
             f"Profiles: {len(profiles)} ({sum(1 for p in profiles if p.stem.startswith(FAULT_PREFIX))} fault)."
             + (f" Python dataset: `{args.python_dat}`." if python else ""), "",
             "| Kind | Total | legal | fault | python | waived | OPEN | Closed % |",
             "| --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |"]
    strict_open = 0
    for kind in KINDS:
        c = status_counts[kind]
        total = sum(c.values())
        closed = total - c["OPEN"]
        if kind in STRICT:
            strict_open += c["OPEN"]
        pct = f"{100.0 * closed / total:.2f}" if total else "N/A"
        lines.append(f"| {kind} | {total} | {c['legal']} | {c['fault']} | {c['python']} | "
                     f"{c['waived']} | {c['OPEN']} | {pct} |")
    unused = [w["id"] for w in waivers if not used[w["id"]]]
    if unused:
        lines += ["", "Unused waivers (stale; remove or fix): " + ", ".join(unused)]
    report = "\n".join(lines) + "\n"
    print(report)
    if args.out_dir:
        args.out_dir.mkdir(parents=True, exist_ok=True)
        (args.out_dir / "closure100.md").write_text(report, encoding="utf-8")
        with open(args.out_dir / "closure100_points.csv", "w", newline="", encoding="utf-8") as fh:
            writer = csv.DictWriter(fh, fieldnames=list(rows[0].keys()))
            writer.writeheader()
            writer.writerows(rows)
        (args.out_dir / "closure100_summary.json").write_text(json.dumps(
            {k: dict(v) for k, v in status_counts.items()} | {"unused_waivers": unused},
            indent=2) + "\n", encoding="utf-8")
    if args.check and (strict_open or unused):
        print(f"FAIL: {strict_open} strict OPEN point(s), {len(unused)} unused waiver(s)",
              file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
