← [Zurück zur Übersicht](../README.md)

# CLI-Referenz (`python3 -m gehalt_at` / `gehalt-at`)

Das CLI erlaubt die vollständige Brutto-Netto-, Sonderzahlungs-, Endabrechnungs- und Gehaltszettel-Berechnung inklusive Text-, JSON- und DIN-A4-PDF-Ausgabe direkt im Terminal.

---

## Beispielaufrufe

```bash
# 1. Standard-Gehaltszettel für Juni 2026 (3.500 € Wien)
python3 -m gehalt_at --brutto 3500 --bundesland wien --monat 6

# 2. Endabrechnung mit Überstundenpauschale, Rückverrechnung, UEL & DIN-A4 PDF
python3 -m gehalt_at \
  --brutto 3500 --uep 600 --ueberstunden 10 --bundesland wien \
  --eintritt 2025-01-01 --austritt 2026-06-30 \
  --erhalten-uz 3500 --urlaub-konsumiert 5 \
  --pdf ./Gehaltszettel_Juni_2026.pdf

# 3. Unterjährige Gehaltsanpassung (ab Mai) inkl. Jahresübersicht als JSON
python3 -m gehalt_at \
  --mode brutto-netto --brutto 3500 --bundesland wien \
  --anpassung 5:4500::Befoerderung --sz-modus faelligkeit --json

# 4. Teilzeitwechsel (ab Juli) mit Mischberechnung
python3 -m gehalt_at \
  --mode alle --brutto 4000 --bundesland stmk \
  --anpassung 7:2000::Teilzeit --sz-modus misch --monat 12
```

*(Wenn das Paket via `pip install -e .` installiert wurde, steht statt `python3 -m gehalt_at` auch direkt das Kommando `gehalt-at` zur Verfügung.)*

---

## Alle Parameter im Überblick

### Ausgabe & Modus

| Parameter | Beschreibung | Standard |
|---|---|---|
| `--mode <Modus>` | `gehaltszettel`, `brutto-netto`, `kuendigung` oder `alle` | `gehaltszettel` (bzw. `alle` bei `--austritt`) |
| `--monat <1..12>` | Abrechnungsmonat | `6` (bzw. Austrittsmonat) |
| `--jahr <JJJJ>` | Abrechnungsjahr | `2026` (bzw. Austrittsjahr) |
| `--pdf <Pfad.pdf>` | Gehaltszettel zusätzlich als DIN-A4 PDF speichern | – |
| `--json` | Ergebnisse strukturiert als JSON auf `stdout` ausgeben | aus |
| `--help`, `-h` | Hilfe anzeigen | – |

### Gehalt, Modell & Bundesland

| Parameter | Beschreibung | Standard |
|---|---|---|
| `--brutto <Betrag>` | Grundgehalt bzw. All-In Gesamtbrutto (€/Monat) | `3500` |
| `--modell <Modell>` | `normal`, `uep` oder `allin` | `normal` |
| `--uep <Betrag>` | Überstundenpauschale €/Monat (aktiviert `uep`) | `0` |
| `--allin-grundgehalt <Betrag>` | KV-Grundgehalt laut Dienstzettel bei All-In (aktiviert `allin`) | `3000` |
| `--ueberstunden <Std>` | Pauschalierte/geleistete Überstunden/Mo für § 68 Abs. 2 | `0` |
| `--teiler <Zahl>` | Überstundenteiler | `167` |
| `--no-auto-68` | Automatische § 68 Abs. 2 Herausrechnung deaktivieren | aktiv |
| `--uep-in-sz` | Überstundenpauschale auch in 13./14. Gehalt einrechnen | aus |
| `--bundesland <BL>` | `wien`, `noe`, `ooe`, `stmk`, `tirol`, `ktn`, `sbg`, `vbg`, `bgld` | `wien` |

### Unterjährige Anpassungen & Sonderzahlungen

| Parameter | Beschreibung | Standard |
|---|---|---|
| `--anpassung <M:B[:Ü[:Name]]>` | Gehaltsanpassung ab Monat `M` auf Brutto `B` (mehrfach möglich) | – |
| `--sz-modus <Modus>` | `faelligkeit` oder `misch` für 13./14. bei Anpassung | `faelligkeit` |
| `--uz-monat <1..12>` | Auszahlungsmonat 13. Gehalt (Urlaubszuschuss) | `6` |
| `--wr-monat <1..12>` | Auszahlungsmonat 14. Gehalt (Weihnachtsremuneration) | `11` |
| `--uz-brutto <Betrag>` | Abweichendes 13. Gehalt brutto | automatisch |
| `--wr-brutto <Betrag>` | Abweichendes 14. Gehalt brutto | automatisch |
| `--bonus <Betrag>` | Zusätzliche Prämie / Bonus brutto (prüft Sechstelüberhang) | `0` |

### Zulagen, Sachbezug & Absetzbeträge

| Parameter | Beschreibung | Standard |
|---|---|---|
| `--zulagen68 <Betrag>` | Manuelle § 68 Zulagen €/Monat (SFN/SEG) | `0` |
| `--steuerfrei26 <Betrag>` | Steuerfrei § 26 EStG €/Monat (Diäten, km-Geld, Telearbeit) | `0` |
| `--steuerfrei3 <Betrag>` | Steuerfrei § 3 / § 124 EStG €/Monat | `0` |
| `--steuerfrei3-sv` | § 3 / § 124 Bezug ist SV-pflichtig (z. B. Mitarbeiterprämie) | aus |
| `--bezuege67-38 <Betrag>` | Bezüge nach § 67 Abs. 3–8 EStG €/Jahr | `0` |
| `--sachbezug <Betrag>` | Sachbezug €/Monat (z. B. Dienstauto) | `0` |
| `--pendler <Typ>` | `keine`, `klein20`, `klein40`, `klein60`, `gross2`, `gross20`, `gross40`, `gross60` | `keine` |
| `--pendler-km <km>` | Einfache Fahrtstrecke für Pendlereuro (`6 €/km/Jahr`) | `0` |
| `--kinder-u18 <Anzahl>` | Anzahl Kinder unter 18 für Familienbonus Plus | `0` |
| `--kinder-ab18 <Anzahl>` | Anzahl Kinder ab 18 für Familienbonus Plus | `0` |
| `--fb-halb` | Halber Familienbonus Plus (50 %) | aus |
| `--avab` | Alleinverdiener- / Alleinerzieherabsetzbetrag (AVAB/AEAB) | aus |

### Austritt, Endabrechnung & Urlaubsersatzleistung

| Parameter | Beschreibung | Standard |
|---|---|---|
| `--eintritt <Datum>` | Eintrittsdatum (`YYYY-MM-DD` oder `DD.MM.YYYY`) | `2025-01-01` |
| `--austritt <Datum>` | Austrittsdatum (`YYYY-MM-DD` oder `DD.MM.YYYY`, aktiviert Endabrechnung) | `2026-06-30` |
| `--kuendigungsart <Art>` | `dn`, `dg`, `einvernehmlich` oder `entlassung` | `dn` |
| `--aliquot <Basis>` | `kalendertage` (365/366) oder `zwoelftel` (1/12) | `kalendertage` |
| `--erhalten-uz <Betrag>` | Bereits im Austrittsjahr erhaltenes 13. Gehalt brutto | `0` |
| `--erhalten-wr <Betrag>` | Bereits im Austrittsjahr erhaltenes 14. Gehalt brutto | `0` |
| `--no-uel` | Keine Urlaubsersatzleistung berechnen | UEL aktiv |
| `--urlaubsmodell <Mod>` | `at25` (25 AT, Teiler 22) oder `wt30` (30 WT, Teiler 26) | `at25` |
| `--urlaubsjahr <Modus>` | `eintritt` (ab Eintrittsdatum) oder `kalenderjahr` | `eintritt` |
| `--urlaub-konsumiert <T>` | Verbrauchte Urlaubstage im laufenden Urlaubsjahr | `0` |
| `--alturlaub <Tage>` | Offener Resturlaub aus Vorjahren | `0` |
