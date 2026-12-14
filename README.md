# GehaltAT 2026

Österreichischer Gehalts-, Endabrechnungs- & Gehaltszettel-Rechner für das Arbeits-, Sozialversicherungs- und Steuerrecht **2026**.

**Architektur:** Vollständiger **Python-Kern** (Berechnungslogik, FastAPI-Backend, 100 % offlinefähige Web-UI, ReportLab DIN-A4 PDF-Export, JSON-Export & CLI) verpackt in einen schlanken nativen **Swift-WKWebView-Wrapper (`GehaltAT.app`)** für macOS.

---

## Funktionsumfang

### 1. Übersicht (Brutto-Netto 2026)
- **Gehaltsmodelle:**
  - **Grundgehalt** (Standard)
  - **Überstundenpauschale:** Aufteilung in Grundlohn-Anteil (2/3) sowie steuerfreien (§ 68 Abs. 2 EStG 2026: bis zu 15 Std. / max. 170 €/Monat) und steuerpflichtigen Zuschlagsanteil (1/3); wahlweise Einrechnung der ÜP in 13./14. Gehalt
  - **All-In-Vereinbarung:** Ausweisung von Grundgehalt laut Dienstzettel (§ 2g AVRAG) und All-In-Überzahlung bei vollem Sonderzahlungsanspruch
- **Unterjährige Gehaltsanpassungen:**
  - Beliebig viele Änderungen ab einem gewählten Kalendermonat (KV-Erhöhung, Beförderung, Teilzeitwechsel)
  - Wahl zwischen **Fälligkeitsprinzip** (Gehalt im Auszahlungsmonat) und **Mischberechnung** (Jahresdurchschnitt)
  - Automatische Berechnung von **Kontrollsechstel-Überhang (§ 77 Abs. 4a EStG)** und **geschätzter Arbeitnehmerveranlagung (ANV-Steuergutschrift)**
- **Steuerliche & SV-Details:**
  - Zulagen/Zuschläge § 68 EStG, steuerfreie Bezüge § 26 EStG (Diäten, km-Geld, Telearbeit), § 3 & § 124 EStG (optional SV-pflichtig), Sachbezug
  - Pendlerpauschale (klein/groß), Pendlereuro (6 €/km/Jahr), Familienbonus Plus (< 18 / ≥ 18, ganz/halb), AVAB/AEAB
  - Vollständige Aufschlüsselung aller **12 Lohnzettel-Positionen (L16-Schema)** auf Monats- und Jahresbasis

### 2. 13. & 14. Gehalt (§ 67 EStG 2026)
- Urlaubszuschuss & Weihnachtsremuneration inkl. Jahressechstel-Überwachung
- **620 € Freibetrag**, **2.615 € Freigrenze**, **Einschleifregelung** (§ 77 Abs. 4 EStG: 30 % über 2.490 €)
- Simulation zusätzlicher Prämien/Boni (inkl. Sechstelüberhang) sowie sonstiger Bezüge nach **§ 67 Abs. 3–8 EStG**

### 3. Kündigung zum Stichtag / Endabrechnung
- Beendigungsarten: Dienstnehmerkündigung, Dienstgeberkündigung, einvernehmliche Auflösung, begründete Entlassung
- Aliquotes Gehalt im Austrittsmonat (nach Kalendertagen)
- Aliquote Sonderzahlungen nach **Kalendertagen (365/366)** oder **Monatszwölfteln (1/12)**
- Gegenrechnung bereits erhaltener Sonderzahlungen (Nachzahlung `+` bzw. Rückverrechnung `−`) mit separater **SV- und LSt-Aufschlüsselung** sowie **Sonderzahlungs-Differenz-Aufschlüsselung** (inkl. KV/PV/AV und Vormonate)
- **Urlaubsersatzleistung (UEL § 10 UrlG):** 5-Tage-Woche (25 AT, Teiler 22) oder 6-Tage-Woche (30 WT, Teiler 26), Urlaubsjahr ab Eintrittsdatum oder Kalenderjahr, Alturlaub, laufender & SZ-Anteil sowie **SV-Verlängerung in Kalendertagen**

### 4. Monatlicher Gehaltszettel (PDF)
- Abbildung eines realistischen österreichischen Monatsgehaltszettels inkl. `ÜStd.Pauschale Grdl.` / `ÜStd.Pauschale ZS pfl.`, `SV-/LSt-Beitrag SZ Vormonate`, `BV Beitrag` (1,53 %), `Aliquoter Resturlaub` und kumulierter **Jahressummen (L16)**
- Berücksichtigung des Austrittsdatums (inkl. Endabrechnung im Austrittsmonat)
- **DIN-A4 PDF-Export** (ReportLab) direkt aus der App (nativer Speichern-Dialog & macOS Vorschau) sowie headless über das CLI-Tool

### 5. Jahresverlauf & Tarif 2026
- Interaktives Balkendiagramm aller 12 Monate (laufendes Netto + 13. + 14. Gehalt) mit Hover-Detailanzeige
- Übersicht der Einkommensteuer-Tarifstufen 2026 (EStG § 33) mit aktiver Markierung der persönlichen Grenzstufe sowie ASVG- & Dienstgeberkennzahlen (inkl. Abfertigung Neu / MVK)

### 6. JSON-Export in jeder Sektion
- Fixierter **„Copy JSON“**-Button in jeder Sektion zum Kopieren aller aktuellen Eingaben und berechneten Ergebnisse (ISO-8601-formatiert) in die Zwischenablage

---

## Hinterlegte Kennzahlen (Österreich 2026)

| Bereich | Kennzahl 2026 |
|---|---|
| **SV Geringfügigkeit** | `551,10 €` / Monat |
| **SV Höchstbeitragsgrundlage** | `6.930,00 €` / Monat (`231,00 €` / Tag) · Sonderzahlungen `13.860,00 €` / Jahr |
| **SV Dienstnehmer-Sätze** | KV `3,87 %` · PV `10,25 %` · AK `0,50 %` · WF `0,75 %` (Wien) bzw. `0,50 %` (übrige BL) |
| **Arbeitslosenversicherung (§ 2a AMPFG)** | `0 %` bis `2.225 €` · `1 %` bis `2.427 €` · `2 %` bis `2.630 €` · `2,95 %` darüber |
| **BVK / Abfertigung Neu (DG)** | `1,53 %` auf Gesamtbrutto inkl. Sonderzahlungen (ohne HBG) |
| **EStG § 33 Tarifstufen** | `0 %` (≤ `13.539 €`) · `20 %` (`21.992 €`) · `30 %` (`36.458 €`) · `40 %` (`70.365 €`) · `48 %` (`104.859 €`) · `50 %` (`1.000.000 €`) · `55 %` (> `1.000.000 €`) |
| **Absetz- & Pauschbeträge** | Werbungskosten `132 €/Jahr` · Verkehrsabsetzbetrag `496 €/Jahr` · Pendlereuro `6 €/km/Jahr` |
| **Familienbonus Plus / AVAB** | `2.000,16 €` (< 18 J.) / `700,08 €` (≥ 18 J.) · AVAB `612 €` / `828 €` / `1.101 €` (`+273 €` je weiteres Kind) |
| **§ 67 EStG (Sonderzahlungen)** | Freibetrag `620 €` · Freigrenze `2.615 €` · Einschleifregelung `30 %` über `2.490 €` · `6 %` / `27 %` / `35,75 %` |
| **§ 68 EStG (Zulagen/ÜStd.)** | § 68 Abs. 1: `400 €/Mo` · § 68 Abs. 2 (2026): max. `15 Std.` / `170 €/Mo` (Teiler `167`) |

---

## Projektstruktur

```text
GehaltAT/
├── pyproject.toml
├── requirements.txt
├── Package.swift                    # Minimaler Swift-WKWebView-Wrapper (macOS 15+)
├── LICENSE
├── README.md
├── gehalt_at/
│   ├── __init__.py
│   ├── __main__.py
│   ├── tax_year_parameters.py       # Gesetzliche Kennzahlen 2026
│   ├── models.py                    # Pydantic v2 Modelle & Enums (camelCase JSON)
│   ├── calculator.py                # Vollständige Berechnungslogik 2026
│   ├── formatting.py                # de_AT Währungs-, Prozent- & Datumsformatierung
│   ├── json_exporter.py             # Sektions-JSON-Export
│   ├── pdf_exporter.py              # ReportLab DIN-A4 Gehaltszettel-PDF
│   ├── cli.py                       # CLI-Tool (gehalt-at / python3 -m gehalt_at)
│   ├── server.py                    # FastAPI-Backend & Server-Runner
│   └── web/                         # 100 % offlinefähige Web-UI
│       ├── index.html
│       ├── styles.css
│       └── app.js
├── Sources/
│   └── GehaltATApp/
│       └── GehaltATApp.swift        # Nativer macOS WKWebView-Wrapper + PDF/Clipboard-Bridge
├── scripts/
│   ├── build_app_bundle.sh          # Baut .build/GehaltAT.app inkl. Python-Paket
│   └── run_web.sh                   # Startet lokale Web-App im Browser
└── tests/
    ├── test_payroll.py              # Berechnungs- & Paritätstests
    ├── test_api_and_pdf.py          # FastAPI & PDF-Tests
    └── test_cli.py                  # CLI-Tests
```

---

## Installation, Starten & Testen

### Voraussetzungen
- Python 3.11+ (`fastapi`, `uvicorn`, `pydantic`, `reportlab`)
- Optional für den macOS App-Wrapper: macOS 15.0+ & Swift 6.0+ (Xcode oder Apple Command Line Tools)

### Abhängigkeiten installieren & Tests ausführen
```bash
pip install -r requirements.txt
# Optional als editierbares Paket für das `gehalt-at` Kommando:
pip install -e ".[dev]"

# Alle Tests ausführen
python3 -m pytest -v
```

### Web-UI direkt im Browser starten (plattformunabhängig)
```bash
bash scripts/run_web.sh
# oder direkt:
python3 -m gehalt_at.server --host 127.0.0.1 --port 8765 --open
```

### Nativen macOS Swift-WKWebView-Wrapper bauen & starten
```bash
# Direkt ausführen
swift run --disable-sandbox --build-system native GehaltATApp

# Eigenständiges macOS .app-Bundle bauen (.build/GehaltAT.app)
bash scripts/build_app_bundle.sh
open .build/GehaltAT.app
```
*(Falls mehrere Python-Umgebungen installiert sind, kann bei Bedarf `GEHALT_AT_PYTHON=/pfad/zu/python3` gesetzt werden.)*

---

## CLI-Nutzung (`python3 -m gehalt_at` bzw. `gehalt-at`)

```bash
python3 -m gehalt_at \
  --brutto 3500 --uep 600 --ueberstunden 10 --bundesland wien \
  --eintritt 2025-01-01 --austritt 2026-06-30 \
  --erhalten-uz 3500 --urlaub-konsumiert 5 \
  --pdf ./Gehaltszettel_Juni_2026.pdf
```

Alle verfügbaren Optionen zeigt `python3 -m gehalt_at --help`:

| Gruppe | Wichtige Parameter |
|---|---|
| **Ausgabe** | `--mode <gehaltszettel\|brutto-netto\|kuendigung\|alle>`, `--monat <1..12>`, `--jahr <JJJJ>`, `--pdf <Pfad.pdf>`, `--json` |
| **Gehalt & Modell** | `--brutto`, `--modell <normal\|uep\|allin>`, `--uep`, `--allin-grundgehalt`, `--ueberstunden`, `--teiler`, `--no-auto-68`, `--uep-in-sz`, `--bundesland` |
| **Anpassungen** | `--anpassung <Monat:Brutto[:UEP[:Name]]>`, `--sz-modus <faelligkeit\|misch>`, `--uz-monat`, `--wr-monat`, `--uz-brutto`, `--wr-brutto`, `--bonus` |
| **Steuer & Abzüge** | `--zulagen68`, `--steuerfrei26`, `--steuerfrei3`, `--steuerfrei3-sv`, `--bezuege67-38`, `--sachbezug`, `--pendler`, `--pendler-km`, `--kinder-u18`, `--kinder-ab18`, `--fb-halb`, `--avab` |
| **Austritt & Urlaub** | `--eintritt`, `--austritt`, `--kuendigungsart <dn\|dg\|einvernehmlich\|entlassung>`, `--aliquot <kalendertage\|zwoelftel>`, `--erhalten-uz`, `--erhalten-wr`, `--no-uel`, `--urlaubsmodell <at25\|wt30>`, `--urlaubsjahr <eintritt\|kalenderjahr>`, `--urlaub-konsumiert`, `--alturlaub` |

---

## Haftungsausschluss & Lizenz

- **Hinweis:** Alle Berechnungen sind unverbindliche Richtwerte auf Basis der österreichischen Gesetzgebung 2026. Maßgeblich für den Einzelfall sind der jeweilige Arbeitsvertrag sowie der anzuwendende Kollektivvertrag. Dieses Tool ersetzt keine Steuer- oder Rechtsberatung.
- **Lizenz:** Copyright (C) 2026 Daniel Wieser — veröffentlicht unter der [GNU General Public License v3.0 (GPL-3.0)](LICENSE).
