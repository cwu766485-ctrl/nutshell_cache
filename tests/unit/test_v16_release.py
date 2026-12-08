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
