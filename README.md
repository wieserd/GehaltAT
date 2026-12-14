# GehaltAT 2026

![Rechtsstand Österreich 2026](https://img.shields.io/badge/Rechtsstand-%C3%96sterreich%202026-c8102e?style=flat)
![Plattformen Windows macOS Linux](https://img.shields.io/badge/Plattformen-Windows%20%7C%20macOS%20%7C%20Linux-2ea44f?style=flat)
![100% Offline](https://img.shields.io/badge/Betrieb-100%25%20Offline-0a84ff?style=flat)
[![Lizenz GPL-3.0](https://img.shields.io/badge/Lizenz-GPL--3.0-blue?style=flat)](LICENSE)
<br>
![Python 3.11+](https://img.shields.io/badge/Python-3.11%2B-3776ab?style=flat&logo=python&logoColor=white)
![FastAPI](https://img.shields.io/badge/FastAPI-0.115%2B-009688?style=flat&logo=fastapi&logoColor=white)
![Pydantic v2](https://img.shields.io/badge/Pydantic-v2-e92063?style=flat&logo=pydantic&logoColor=white)
![ReportLab](https://img.shields.io/badge/PDF-ReportLab-444444?style=flat)
![Web UI](https://img.shields.io/badge/Web%20UI-HTML%20%2F%20CSS%20%2F%20JS%20%2B%20SVG-f7df1e?style=flat)
![Swift 6 macOS Wrapper](https://img.shields.io/badge/Swift%206-macOS%20Wrapper%20(optional)-f05138?style=flat&logo=swift&logoColor=white)

Österreichischer Gehalts-, Endabrechnungs- & Gehaltszettel-Rechner für das Arbeits-, Sozialversicherungs- und Steuerrecht **2026**.

GehaltAT basiert vollständig auf **Python** (Berechnungskern, FastAPI-Backend, 100 % offlinefähige Web-UI, ReportLab DIN-A4 PDF-Export, JSON-Export & CLI) und läuft dadurch **unter Windows, macOS und Linux** – ganz ohne Swift. Für macOS gibt es zusätzlich einen schlanken nativen **Swift-WKWebView-Wrapper (`GehaltAT.app`)**.

---

## Tech Stack

| Schicht | Technologie | Zweck |
|---|---|---|
| **Berechnungskern & Modelle** | Python 3.11+, Pydantic v2 (`decimal.ROUND_HALF_UP`) | ASVG, EStG (§ 33, § 67, § 68, § 26, § 3/124), Kündigung & UEL |
| **Backend & API** | FastAPI, Uvicorn | Lokale REST-API (`/api/calculate`, `/api/export-json`, `/api/payslip/pdf`) |
| **Web-UI (100 % Offline)** | Vanilla HTML / CSS / JS + Inline-SVG | Reaktive Oberfläche (Light/Dark Mode, Donut- & Jahreschart, keine CDNs) |
| **PDF & CLI** | ReportLab, `gehalt_at.cli` | DIN-A4 Gehaltszettel-PDF & Headless-Terminalausgabe (Text / JSON / PDF) |
| **macOS Desktop-Wrapper** | Swift 6 (`AppKit` + `WebKit` / `WKWebView`, optional) | Eigenständiges `.app`-Bundle mit nativem Speichern-Dialog, Vorschau & Clipboard |
| **Tests** | Pytest, FastAPI `TestClient` (`httpx`) | Berechnungs-, Paritäts-, API-, PDF- & CLI-Tests (`27` Tests) |

---

## Highlights

- **Plattformunabhängige Web-App & CLI:** Läuft unter **Windows, macOS & Linux** direkt im Browser oder Terminal – ohne Swift.
- **Brutto-Netto 2026:** Grundgehalt, Überstundenpauschale (inkl. automatischer § 68 Abs. 2 Herausrechnung), All-In-Vereinbarung, unterjährige Gehaltsanpassungen (Fälligkeitsprinzip vs. Mischberechnung), ANV-Steuergutschrift, vollständiges L16-Schema.
- **13. & 14. Gehalt (§ 67 EStG):** Jahressechstel-Überwachung, `620 €` Freibetrag, `2.615 €` Freigrenze, Einschleifregelung, Bonus- & § 67 (3–8) Simulation.
- **Kündigung & Endabrechnung:** Aliquote Bezüge & Sonderzahlungen, Rückverrechnung bereits bezogener Sonderzahlungen, Urlaubsersatzleistung (§ 10 UrlG) inkl. SV-Verlängerung.
- **Gehaltszettel & DIN-A4 PDF:** Realistische Monatsabrechnung inkl. Vormonate-Aufrollung, BVK (`1,53 %`), Resturlaub und PDF-Export (Browser-Download, macOS-Vorschau, Speichern-Dialog & CLI).
- **Interaktiver Jahresverlauf & JSON-Export:** 12-Monate-Balkendiagramm (Inline-SVG), EStG-§-33-Tarifstufen und ISO-8601-JSON-Export in jeder Sektion.

---

## Quick Start

### Windows (ohne Swift)
```powershell
pip install -r requirements.txt

# Web-UI im Browser starten (oder per Doppelklick auf scripts\run_web.bat)
python -m gehalt_at.server --host 127.0.0.1 --port 8765 --open

# Headless CLI inkl. DIN-A4 PDF-Export
python -m gehalt_at --brutto 3500 --bundesland wien --monat 6 --pdf Gehaltszettel_Juni_2026.pdf
```

### macOS & Linux
```bash
pip install -r requirements.txt

# Web-UI im Browser starten (ohne Swift)
bash scripts/run_web.sh

# Optional auf macOS: Eigenständige Desktop-App (.build/GehaltAT.app) bauen & öffnen
bash scripts/build_app_bundle.sh
open .build/GehaltAT.app

# Headless CLI inkl. DIN-A4 PDF-Export
python3 -m gehalt_at --brutto 3500 --uep 600 --ueberstunden 10 --bundesland wien \
  --eintritt 2025-01-01 --austritt 2026-06-30 --erhalten-uz 3500 --urlaub-konsumiert 5 \
  --pdf ./Gehaltszettel_Juni_2026.pdf

# Testsuite ausführen
python3 -m pytest -v
```

> Ausführliche Schritt-für-Schritt-Anleitungen (inkl. `.venv`, PowerShell-Hinweisen und `GEHALT_AT_PYTHON`) finden Sie unter [README/installation-und-start.md](README/installation-und-start.md).

---

## Dokumentation

| Thema | Beschreibung | Datei |
|---|---|---|
| **Installation & Starten (Windows & macOS)** | Schritt-für-Schritt-Setup, Browser-Web-App, `run_web.bat`, `.app`-Bundle & Tests | [README/installation-und-start.md](README/installation-und-start.md) |
| **Funktionsumfang** | Alle 6 Bereiche im Detail (Brutto-Netto, 13./14., Kündigung/UEL, Gehaltszettel, Jahresverlauf, JSON) | [README/funktionsumfang.md](README/funktionsumfang.md) |
| **Steuer- & SV-Kennzahlen 2026** | ASVG-Sätze, HBG, AV-Staffel, EStG-§-33-Tarifstufen, Absetzbeträge, § 67 & § 68 Limits | [README/kennzahlen-2026.md](README/kennzahlen-2026.md) |
| **Architektur & Projektstruktur** | Python-Kern, FastAPI-Endpunkte, Offline-Web-UI & Swift-WKWebView-Bridge | [README/architektur.md](README/architektur.md) |
| **CLI-Referenz** | Beispielaufrufe und vollständige Optionstabelle für `python3 -m gehalt_at` / `gehalt-at` | [README/cli-referenz.md](README/cli-referenz.md) |

---

## Haftungsausschluss & Lizenz

- **Hinweis:** Alle Berechnungen sind unverbindliche Richtwerte auf Basis der österreichischen Gesetzgebung 2026. Maßgeblich für den Einzelfall sind der jeweilige Arbeitsvertrag sowie der anzuwendende Kollektivvertrag. Dieses Tool ersetzt keine Steuer- oder Rechtsberatung.
- **Lizenz:** Copyright (C) 2026 Daniel Wieser — veröffentlicht unter der [GNU General Public License v3.0 (GPL-3.0)](LICENSE).
