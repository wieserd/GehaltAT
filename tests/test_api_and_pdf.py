"""FastAPI endpoint and ReportLab PDF tests."""

from __future__ import annotations

from fastapi.testclient import TestClient

from gehalt_at.server import app

client = TestClient(app)


def test_health_and_defaults():
    r = client.get("/api/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"

    d = client.get("/api/defaults")
    assert d.status_code == 200
    data = d.json()
    assert data["salaryInput"]["grossMonthly"] == 3500.0
    assert data["payslipMonth"] == 6
    assert "options" in data
    assert len(data["options"]["bundeslaender"]) == 9


def test_index_html_served():
    r = client.get("/")
    assert r.status_code == 200
    assert "GehaltAT 2026" in r.text


def test_calculate_and_export_json_sections():
    defaults = client.get("/api/defaults").json()
    payload = {
        "salaryInput": defaults["salaryInput"],
        "terminationInput": defaults["terminationInput"],
        "payslipMonth": 6,
        "payslipConsiderTermination": True,
    }

    calc_resp = client.post("/api/calculate", json=payload)
    assert calc_resp.status_code == 200
    body = calc_resp.json()
    assert body["annualResult"]["monthly"]["sv"]["total"] == 641.20
    assert body["terminationResult"]["isValidDateRange"] is True
    assert body["payslipResult"]["isTerminationMonth"] is True
    assert body["payslipYear"] == 2026

    for sec in ("uebersicht", "sonderzahlungen", "kuendigung", "gehaltszettel", "jahresverlauf"):
        exp = client.post(f"/api/export-json/{sec}", json=payload)
        assert exp.status_code == 200
        assert exp.json()["section"] == sec
        assert '"exportedAt"' in exp.json()["json"]


def test_payslip_pdf_generation():
    defaults = client.get("/api/defaults").json()
    defaults["salaryInput"]["gehaltsmodell"] = "ueberstundenpauschale"
    defaults["salaryInput"]["ueberstundenpauschaleMonat"] = 600.0
    defaults["salaryInput"]["pauschalierteUeberstunden"] = 10.0

    payload = {
        "salaryInput": defaults["salaryInput"],
        "terminationInput": defaults["terminationInput"],
        "payslipMonth": 6,
        "payslipConsiderTermination": True,
    }

    pdf_resp = client.post("/api/payslip/pdf", json=payload)
    assert pdf_resp.status_code == 200
    assert pdf_resp.headers["content-type"] == "application/pdf"
    assert "Gehaltszettel_2026_06.pdf" in pdf_resp.headers["content-disposition"]
    assert pdf_resp.content.startswith(b"%PDF-")
    assert len(pdf_resp.content) > 1500
