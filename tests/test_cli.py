"""Tests for the Python CLI (`gehalt_at.cli`)."""

from __future__ import annotations

import json
from pathlib import Path

from gehalt_at.cli import main


def test_cli_help(capsys):
    rc = main(["--help"])
    assert rc == 0
    out = capsys.readouterr().out
    assert "gehalt-at" in out
    assert "--brutto" in out


def test_cli_invalid_flag(capsys):
    rc = main(["--does-not-exist"])
    assert rc == 1
    err = capsys.readouterr().err
    assert "Unbekannter Parameter" in err


def test_cli_modes_and_pdf_and_json(tmp_path: Path, capsys):
    pdf_file = tmp_path / "out" / "zettel.pdf"
    rc = main(
        [
            "--mode",
            "alle",
            "--brutto",
            "3500",
            "--uep",
            "600",
            "--ueberstunden",
            "10",
            "--bundesland",
            "wien",
            "--eintritt",
            "2025-01-01",
            "--austritt",
            "2026-06-30",
            "--erhalten-uz",
            "3500",
            "--urlaub-konsumiert",
            "5",
            "--pdf",
            str(pdf_file),
        ]
    )
    assert rc == 0
    out = capsys.readouterr().out
    assert "GEHALTSZETTEL Jun 2026" in out
    assert "KÜNDIGUNG ZUM STICHTAG" in out
    assert pdf_file.is_file()
    assert pdf_file.read_bytes().startswith(b"%PDF-")

    rc_json = main(["--mode", "brutto-netto", "--brutto", "3500", "--bundesland", "wien", "--json"])
    assert rc_json == 0
    parsed = json.loads(capsys.readouterr().out)
    assert parsed["annualResult"]["monthly"]["sv"]["total"] == 641.20
