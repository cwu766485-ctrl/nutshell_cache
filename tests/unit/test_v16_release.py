from dv.coverage import v16_release as release


def test_zero_count_requires_independently_reviewed_unbounded_evidence(tmp_path, monkeypatch):
    monkeypatch.setattr(release, "ROOT", tmp_path)
    log = tmp_path / "proof.log"
    log.write_text("Induction: success\n")
    point = {
        "count": 0, "point_id": "RCP-TOGGLE-TEST", "source_sha256": "rtl",
        "dataset_fingerprint": "dataset",
    }
    decision = {
        "status": "PROVEN_UNREACHABLE", "proof_method": "induction",
        "proof_ref": "property", "evidence_kind": "formal", "evidence_path": "proof.log",
        "evidence_sha256": release.inventory.file_sha256(log),
        "source_fingerprint": "verification", "source_sha256": "rtl",
        "dataset_fingerprint": "dataset", "rationale": "constant", "risk": "scope-bound",
        "reviewed_by": "reviewer", "approved_by": "approver",
    }
    assert release.approved_status(point, None, "verification") == "OPEN"
    assert release.approved_status(point, {**decision, "proof_method": "bmc"}, "verification") == "OPEN"
    assert release.approved_status(point, {**decision, "approved_by": "reviewer"}, "verification") == "OPEN"
    assert release.approved_status(point, decision, "changed") == "OPEN"
    assert release.approved_status(point, decision, "verification") == "PROVEN_UNREACHABLE"
    log.write_text("changed\n")
    assert release.approved_status(point, decision, "verification") == "OPEN"
    assert release.approved_status({**point, "count": 1}, None, "verification") == "HIT"


def test_source_union_cannot_waive_an_open_alias_or_credit_a_raw_hit():
    from dv.coverage.v16_coverage_views import coverage_views

    point = {"metric": "toggle", "source": "rtl/l1/Array.sv", "count": 0}
    standalone = {**point, "identity": "2|3|word[0]:0->1|v_toggle/Array|",
                  "status": "APPROVED_WAIVER"}
    integrated = {**point, "identity": "2|3|word[0]:0->1|v_toggle/Array__S2|",
                  "status": "OPEN"}
    views = coverage_views([standalone, integrated], [], {})
    assert views["Waiver-adjusted Union"]["toggle"] == {
        "instrumented": 1, "hit": 0, "open": 1, "excluded": 0,
    }

    integrated["status"] = "HIT"
    views = coverage_views([standalone, integrated], [], {})
    assert views["Source-level Raw Union"]["toggle"]["hit"] == 0
    assert views["Checked-profile Merged Union"]["toggle"]["hit"] == 1
