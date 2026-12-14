← [Zurück zur Übersicht](../README.md)

# Architektur & Projektstruktur

GehaltAT 2026 trennt die komplette österreichische Berechnungs-, PDF-, CLI- und Web-Logik sauber in ein eigenständiges **Python-Paket (`gehalt_at`)** und nutzt für macOS einen minimalen nativen **Swift-WKWebView-Wrapper (`GehaltATApp`)**.

```mermaid
flowchart LR
    Wrapper["Swift WKWebView Wrapper\n(GehaltATApp.swift)"] -- "Startet Python-Subprozess\n& wartet auf GEHALT_AT_READY" --> Server["FastAPI + Uvicorn\n(127.0.0.1:0)"]
    Browser["Standard-Browser\n(scripts/run_web.sh)"] --> Server
    WebUI["Offline Web UI\n(HTML / CSS / JS + SVG)"] <--> Server
    Wrapper <-- "WKScriptMessageHandler\n(copyText, savePDF, previewPDF)" --> WebUI
    Server --> Core["AustrianPayrollCalculator\n& Pydantic-Modelle"]
    Server --> PDF["ReportLab PDF Exporter\n(DIN A4)"]
    Server --> JSON["Section JSON Exporter\n(ISO-8601)"]
    CLI["CLI (gehalt-at /\npython3 -m gehalt_at)"] --> Core
    CLI --> PDF
```

---

## Projektstruktur

```text
GehaltAT/
├── pyproject.toml                   # Python-Paketkonfiguration & Console-Script `gehalt-at`
├── requirements.txt                 # Laufzeit- & Test-Abhängigkeiten
├── Package.swift                    # Minimaler Swift-6-Wrapper (macOS 15+, keine externen Deps)
├── LICENSE                          # GPL-3.0
├── README.md                        # Einstiegsseite mit Links in README/
├── README/                          # Ausgelagerte Detaildokumentation
│   ├── funktionsumfang.md
│   ├── kennzahlen-2026.md
│   ├── architektur.md
│   ├── installation-und-start.md
│   └── cli-referenz.md
├── gehalt_at/
│   ├── __init__.py
│   ├── __main__.py                  # Dispatches CLI (`python3 -m gehalt_at`) & `--serve`
│   ├── tax_year_parameters.py       # Gesetzliche Kennzahlen 2026 (`AUSTRIA_2026`)
│   ├── models.py                    # Enums & Pydantic-v2-Modelle (camelCase JSON-Aliases)
│   ├── calculator.py                # Vollständige Berechnungslogik 2026 (cent-genaue Rundung)
│   ├── formatting.py                # `de_AT` Währungs-, Prozent- & Datumsformatierung
│   ├── json_exporter.py             # Sektions-JSON-Export (ISO-8601)
│   ├── pdf_exporter.py              # ReportLab DIN-A4 Gehaltszettel-PDF
│   ├── cli.py                       # Headless CLI inkl. `--pdf` & `--json`
│   ├── server.py                    # FastAPI-Backend & Uvicorn-Runner (`GEHALT_AT_READY`)
│   └── web/                         # 100 % offlinefähige Web-UI (ohne externe CDNs)
│       ├── index.html
│       ├── styles.css               # macOS Light-/Dark-Mode & Tabular-Nums-Typografie
│       └── app.js                   # Reaktive Views, SVG-Charts & Native Bridge
├── Sources/
│   └── GehaltATApp/
│       └── GehaltATApp.swift        # Nativer macOS WKWebView-Wrapper (~370 Zeilen Swift)
├── scripts/
│   ├── build_app_bundle.sh          # Baut `.build/GehaltAT.app` inkl. `gehalt_at/`-Bundle
│   ├── run_web.bat                  # Startet lokale Web-App unter Windows (Doppelklick/CMD)
│   └── run_web.sh                   # Startet lokale Web-App unter macOS/Linux (Port 8765)
└── tests/
    ├── test_payroll.py              # Berechnungs-, Sonderzahlungs-, Kündigungs- & L16-Tests
    ├── test_api_and_pdf.py          # FastAPI-Endpunkt- & ReportLab-PDF-Tests
    └── test_cli.py                  # CLI-Argument-, Output-, JSON- & PDF-Tests
```

---

## FastAPI-Endpunkte (`gehalt_at/server.py`)

| Methode & Pfad | Beschreibung |
|---|---|
| `GET /` | Liefert `gehalt_at/web/index.html` (statische Assets unter `/static/*`) |
| `GET /api/health` | Healthcheck (`{"status": "ok", "version": "2.0.0"}`) |
| `GET /api/defaults` | Standardwerte (`salaryInput`, `terminationInput`, `payslipMonth`) und Enum-Optionen |
| `POST /api/calculate` | Berechnet `annualResult`, `terminationResult`, `payslipYear` und `payslipResult` |
| `POST /api/export-json/{section}` | Erzeugt den formatierten ISO-8601-JSON-Export für eine der 5 Sektionen |
| `POST /api/payslip/pdf` | Generiert den DIN-A4 Gehaltszettel als `application/pdf` |

---

## Funktionsweise des Swift-Wrappers (`GehaltATApp.swift`)

1. **Paket- & Python-Erkennung:**
   - Sucht zuerst in `Bundle.main.resourceURL/gehalt_at` (`.app`-Bundle), danach im aktuellen Arbeitsverzeichnis bzw. übergeordneten Verzeichnissen (`swift run`).
   - Prüft in folgender Reihenfolge auf einen Python-3-Interpreter mit installierten Paketen (`fastapi`, `uvicorn`, `pydantic`, `reportlab`): `GEHALT_AT_PYTHON` → `.venv/bin/python3` → `PATH` → `~/miniconda3`, `~/miniforge3`, `~/anaconda3`, `/opt/homebrew`, `/usr/local`, `/usr/bin`.
2. **Server-Lifecycle:**
   - Startet `python3 -u -m gehalt_at.server --host 127.0.0.1 --port 0` auf einem freien lokalen Port, wartet auf die Zeile `GEHALT_AT_READY http://127.0.0.1:<port>` und lädt die URL in `WKWebView`.
   - Beendet den Python-Subprozess sauber beim Schließen der App (`applicationWillTerminate`).
3. **Native macOS-Bridge (`window.webkit.messageHandlers.gehaltAT`):**
   - `copyText`: Schreibt Text direkt in `NSPasteboard.general`.
   - `savePDF`: Lädt das PDF über `/api/payslip/pdf` und öffnet den nativen `NSSavePanel`-Dialog.
   - `previewPDF`: Speichert das PDF temporär und öffnet es direkt in der macOS **Vorschau**-App.
   - Im normalen Browser erkennt `app.js` automatisch das Fehlen von `webkit.messageHandlers` und nutzt stattdessen `navigator.clipboard` sowie Browser-Download / neues Tab.
