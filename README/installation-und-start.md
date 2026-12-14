← [Zurück zur Übersicht](../README.md)

# Installation, Starten & Bauen

## Voraussetzungen

- **Python 3.11+** mit folgenden Paketen: `fastapi`, `uvicorn`, `pydantic`, `reportlab` (für Tests zusätzlich `pytest` und `httpx`)
- **Optional für das macOS `.app`-Bundle:** macOS 15.0+ und Swift 6.0+ (Xcode oder Apple Command Line Tools)

---

## 1. Python-Abhängigkeiten installieren

```bash
# Laufzeit- und Test-Abhängigkeiten installieren
pip install -r requirements.txt

# Optional: Paket im Editable-Modus installieren (stellt das globale Kommando `gehalt-at` bereit)
pip install -e ".[dev]"
```

---

## 2. Anwendung starten

### Variante A: Web-UI im Browser (plattformunabhängig)

```bash
bash scripts/run_web.sh
```

Alternativ direkt über Python (Port frei wählbar):

```bash
python3 -m gehalt_at.server --host 127.0.0.1 --port 8765 --open
# oder über den Moduleinstieg:
python3 -m gehalt_at --serve --host 127.0.0.1 --port 8765 --open
```

### Variante B: Nativer macOS Swift-WKWebView-Wrapper

Direkter Start aus dem Repository:

```bash
swift run --disable-sandbox --build-system native GehaltATApp
```

Eigenständiges macOS `.app`-Bundle bauen (`.build/GehaltAT.app`) und starten:

```bash
bash scripts/build_app_bundle.sh
open .build/GehaltAT.app
```

> **Hinweis zu mehreren Python-Installationen:** Falls der Wrapper nicht das gewünschte Python findet, kann der gewünschte Interpreter explizit über die Umgebungsvariable `GEHALT_AT_PYTHON` übergeben werden:
> ```bash
> GEHALT_AT_PYTHON=/pfad/zu/python3 open .build/GehaltAT.app
> ```

---

## 3. Tests ausführen

```bash
python3 -m pytest -v
```

Die Testsuite unter `tests/` deckt drei Ebenen ab:
- [`tests/test_payroll.py`](../tests/test_payroll.py): Alle Berechnungsregeln 2026 (ASVG, § 33, § 67, § 68, ÜP, All-In, unterjährige Anpassungen, Kündigung, UEL, L16-Abstimmung, JSON-Export).
- [`tests/test_api_and_pdf.py`](../tests/test_api_and_pdf.py): FastAPI-Endpunkte (`/api/health`, `/api/defaults`, `/api/calculate`, `/api/export-json/{section}`, `/api/payslip/pdf`) inkl. PDF-Validierung.
- [`tests/test_cli.py`](../tests/test_cli.py): CLI-Flag-Parsing, Fehlerbehandlung, Text-/JSON-Ausgabe und DIN-A4 PDF-Erzeugung.
