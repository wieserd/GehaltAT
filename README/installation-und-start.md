← [Zurück zur Übersicht](../README.md)

# Installation & Starten (Windows, macOS & Linux)

GehaltAT 2026 benötigt für **Web-App** und **CLI** ausschließlich **Python 3.11+**. **Swift wird nicht benötigt** – außer wenn Sie auf macOS zusätzlich das optionale native `.app`-Bundle (`GehaltAT.app`) bauen möchten.

---

## Übersicht nach Plattform

| Plattform | Web-App (Browser) | CLI (`gehalt-at`) | Native Desktop-App (`.app`) | Swift nötig? |
|---|---|---|---|---|
| **Windows** | Ja (Edge / Chrome / Firefox) | Ja (PowerShell / CMD) | – (Web-App nutzen) | **Nein** |
| **macOS** | Ja (Safari / Chrome / Firefox) | Ja (Terminal) | Ja (`GehaltAT.app` via WKWebView) | Nur für `.app` |
| **Linux** | Ja (Chrome / Firefox) | Ja (Terminal) | – (Web-App nutzen) | **Nein** |

---

## Start unter Windows (ohne Swift)

### 1. Voraussetzungen
- **Python 3.11 oder neuer** von [python.org/downloads](https://www.python.org/downloads/).
- Bei der Installation unbedingt das Häkchen **„Add python.exe to PATH“** setzen.

### 2. Einmalige Einrichtung (PowerShell oder Eingabeaufforderung)

In den Projektordner wechseln, eine virtuelle Umgebung anlegen und die Pakete installieren (`tzdata` für Zeitzonen wird unter Windows automatisch mitinstalliert):

```powershell
cd Pfad\zu\GehaltAT
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt
```

*(Falls PowerShell das Ausführen von `Activate.ps1` blockiert, entweder `.\.venv\Scripts\activate.bat` in CMD verwenden oder direkt `.\.venv\Scripts\python.exe -m pip install -r requirements.txt` aufrufen.)*

### 3. Web-App starten (Windows)

- **Am einfachsten (per Doppelklick):** Doppelklick auf [`scripts\run_web.bat`](../scripts/run_web.bat). Das Skript erkennt automatisch `.venv` (oder das System-Python), startet den lokalen Server und öffnet `http://127.0.0.1:8765` im Standardbrowser.
- **Oder manuell im Terminal:**
  ```powershell
  python -m gehalt_at.server --host 127.0.0.1 --port 8765 --open
  ```
- Alle Funktionen inklusive **Copy JSON** und **DIN-A4 PDF-Download / Vorschau** funktionieren direkt im Browser (ohne Internetverbindung). Zum Beenden im Terminal-Fenster `Strg+C` drücken.

### 4. CLI unter Windows nutzen

```powershell
# Gehaltszettel für Juni 2026 anzeigen + PDF speichern
python -m gehalt_at --brutto 3500 --bundesland wien --monat 6 --pdf Gehaltszettel_Juni_2026.pdf

# Optional: Nach `pip install -e .` steht auch direkt `gehalt-at` zur Verfügung
gehalt-at --help
```

---

## Start unter macOS

### 1. Voraussetzungen
- **Python 3.11+** (z. B. über Homebrew `brew install python`, Miniconda/Miniforge oder python.org).
- **Optional (nur für `GehaltAT.app`):** Xcode oder Apple Command Line Tools (`xcode-select --install`) mit Swift 6.0+ und macOS 15.0+.

### 2. Einmalige Einrichtung (Terminal)

```bash
cd Pfad/zu/GehaltAT
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
```

### 3. Option A: Web-App im Browser starten (ohne Swift)

```bash
bash scripts/run_web.sh
```

Oder direkt mit beliebigem Port:

```bash
python3 -m gehalt_at.server --host 127.0.0.1 --port 8765 --open
# alternativ über den Moduleinstieg:
python3 -m gehalt_at --serve --host 127.0.0.1 --port 8765 --open
```

### 4. Option B: Native macOS-App (`GehaltAT.app` mit Swift-WKWebView-Wrapper)

Eigenständiges `.app`-Bundle bauen und starten:

```bash
bash scripts/build_app_bundle.sh
open .build/GehaltAT.app
```

Oder direkt ohne separates Bundle aus dem Repository starten:

```bash
swift run --disable-sandbox --build-system native GehaltATApp
```

> **Hinweis bei mehreren Python-Installationen:** Der Wrapper sucht automatisch nach `.venv/bin/python3`, `PATH`, Conda und Homebrew. Falls ein bestimmtes Python verwendet werden soll, übergeben Sie es über `GEHALT_AT_PYTHON`:
> ```bash
> GEHALT_AT_PYTHON=/pfad/zu/python3 open .build/GehaltAT.app
> ```

### 5. Option C: CLI unter macOS nutzen

```bash
python3 -m gehalt_at --brutto 3500 --bundesland wien --monat 6 --pdf ./Gehaltszettel_Juni_2026.pdf
```

*(Alle CLI-Optionen siehe [cli-referenz.md](cli-referenz.md).)*

---

## Start unter Linux (ohne Swift)

```bash
cd Pfad/zu/GehaltAT
python3 -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt

# Web-App im Browser starten:
bash scripts/run_web.sh

# Oder CLI verwenden:
python3 -m gehalt_at --brutto 3500 --bundesland wien --monat 6
```

---

## Tests ausführen

```bash
# macOS / Linux
python3 -m pytest -v

# Windows
python -m pytest -v
```

Die Testsuite unter `tests/` deckt drei Ebenen ab:
- [`tests/test_payroll.py`](../tests/test_payroll.py): Alle Berechnungsregeln 2026 (ASVG, § 33, § 67, § 68, ÜP, All-In, unterjährige Anpassungen, Kündigung, UEL, L16-Abstimmung, Datums- & JSON-Export).
- [`tests/test_api_and_pdf.py`](../tests/test_api_and_pdf.py): FastAPI-Endpunkte (`/api/health`, `/api/defaults`, `/api/calculate`, `/api/export-json/{section}`, `/api/payslip/pdf`) inkl. PDF-Validierung.
- [`tests/test_cli.py`](../tests/test_cli.py): CLI-Flag-Parsing, Fehlerbehandlung, Text-/JSON-Ausgabe und DIN-A4 PDF-Erzeugung.
