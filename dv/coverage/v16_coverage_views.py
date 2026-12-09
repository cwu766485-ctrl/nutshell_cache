"""Diagnostic source unions that leave the per-dataset release gate intact."""

from collections import Counter, defaultdict


def coverage_views(official, profiles, profile_status):
    """Summarize raw source points and checked estimates.

    Line aliases are by source and line. Branch and toggle aliases remove the
    tool's elaboration-specialized page name while retaining the source range,
    column, and condition or signal/edge. FSM extraction stays per dataset.
    """
    def summarize(rows, disposition):
        groups = defaultdict(list)
        for row in rows:
            metric = row["metric"]
            if metric not in {"line", "branch", "toggle"}:
                continue
            identity = row["identity"]
            if metric != "line":
                head, _page, span = identity.rsplit("|", 2)
                identity = (head, span)
            groups[metric, row["source"], identity].append(row)

        stats = defaultdict(Counter)
        for (metric, _, _), points in groups.items():
            stats[metric]["instrumented"] += 1
            mark = disposition(points)
            stats[metric][mark] += 1
        return {
            metric: {key: counts[key] for key in ("instrumented", "hit", "open", "excluded")}
            for metric, counts in sorted(stats.items())
        }

    def raw_status(points):
        return "hit" if any(p["count"] > 0 for p in points) else "open"

    def checked_status(points):
        return "hit" if any(p["status"] == "HIT" for p in points) else "open"

    def adjusted_status(points):
        if all(p["status"] in {"PROVEN_UNREACHABLE", "APPROVED_WAIVER"} for p in points):
            return "excluded"
        return checked_status(points)

    legal = [row for row in profiles if profile_status[row["dataset_id"]]["scope"] == "natural"]
    injection = [row for row in profiles if profile_status[row["dataset_id"]]["scope"] in {"whitebox", "fault"}]
    return {
        "Legal-only checked profiles": summarize(legal, raw_status),
        "White-box / Fault Injection profiles": summarize(injection, raw_status),
        "Source-level Raw Union": summarize(official, raw_status),
        "Checked-profile Merged Union": summarize(official, checked_status),
        "Waiver-adjusted Union": summarize(official, adjusted_status),
    }
