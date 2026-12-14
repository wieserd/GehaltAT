# GehaltAT 2026

Österreichischer Gehalts-, Endabrechnungs- & Gehaltszettel-Rechner für das Arbeits-, Sozialversicherungs- und Steuerrecht **2026**.

GehaltAT basiert vollständig auf **Python** (Berechnungskern, FastAPI-Backend, 100 % offlinefähige Web-UI, ReportLab DIN-A4 PDF-Export, JSON-Export & CLI) und läuft dadurch **unter Windows, macOS und Linux** – ganz ohne Swift. Für macOS gibt es zusätzlich einen schlanken nativen **Swift-WKWebView-Wrapper (`GehaltAT.app`)**.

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
