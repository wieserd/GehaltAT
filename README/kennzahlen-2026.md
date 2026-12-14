← [Zurück zur Übersicht](../README.md)

# Steuer- & Sozialversicherungskennzahlen (Österreich 2026)

Alle gesetzlichen Parameter sind zentral in [tax_year_parameters.py](../gehalt_at/tax_year_parameters.py) (`AUSTRIA_2026`) hinterlegt.

---

## 1. Sozialversicherung (ASVG 2026)

| Kennzahl | Wert 2026 | Hinweis |
|---|---|---|
| **Geringfügigkeitsgrenze** | `551,10 €` / Monat | Bis inkl. `551,10 €` keine Dienstnehmer-SV |
| **Höchstbeitragsgrundlage (laufend, Monat)** | `6.930,00 €` / Monat | Gilt für laufende Bezüge inkl. Sachbezug |
| **Höchstbeitragsgrundlage (laufend, Tag)** | `231,00 €` / Tag | Relevant bei untermonatigem Ein-/Austritt & UEL |
| **Höchstbeitragsgrundlage (Sonderzahlungen)** | `13.860,00 €` / Jahr | Gemeinsames Jahreslimit für 13./14. Gehalt & SZ-UEL |
| **Krankenversicherung (KV)** | `3,87 %` | Laufend & Sonderzahlungen |
| **Pensionsversicherung (PV)** | `10,25 %` | Laufend & Sonderzahlungen |
| **Arbeiterkammerumlage (AK)** | `0,50 %` | Nur laufende Bezüge (entfällt bei SZ) |
| **Wohnbauförderungsbeitrag (WF)** | `0,75 %` (Wien) · `0,50 %` (übrige BL) | Nur laufende Bezüge (entfällt bei SZ) |
| **BVK / Abfertigung Neu (Dienstgeber)** | `1,53 %` | Auf Gesamtbrutto inkl. Sonderzahlungen (ohne HBG) |

### Arbeitslosenversicherung (AV-Staffelung gemäß § 2a AMPFG)

| Monatliche Beitragsgrundlage | Dienstnehmer-Beitragssatz |
|---|---|
| bis `2.225,00 €` | `0,00 %` |
| über `2.225,00 €` bis `2.427,00 €` | `1,00 %` |
| über `2.427,00 €` bis `2.630,00 €` | `2,00 %` |
| über `2.630,00 €` | `2,95 %` |

> **Summe laufende SV-Sätze (volle AV-Stufe):** `18,32 %` in Wien bzw. `18,07 %` in den übrigen Bundesländern; auf Sonderzahlungen einheitlich `17,07 %` österreichweit.

---

## 2. Einkommensteuertarif 2026 (EStG § 33)

| Jährliches steuerpflichtiges Einkommen | Grenzsteuersatz | Abzugsbetrag (Tarifformel) |
|---|---|---|
| `0,00 €` bis `13.539,00 €` | `0 %` | `0,00 €` |
| über `13.539,00 €` bis `21.992,00 €` | `20 %` | `2.707,80 €` |
| über `21.992,00 €` bis `36.458,00 €` | `30 %` | `4.907,00 €` |
| über `36.458,00 €` bis `70.365,00 €` | `40 %` | `8.552,80 €` |
| über `70.365,00 €` bis `104.859,00 €` | `48 %` | `14.182,00 €` |
| über `104.859,00 €` bis `1.000.000,00 €` | `50 %` | `16.279,18 €` |
| über `1.000.000,00 €` | `55 %` | `66.279,18 €` |

---

## 3. Pausch-, Absetz- & Freibeträge 2026

| Kategorie | Kennzahl 2026 |
|---|---|
| **Werbungskostenpauschale** | `132,00 €` / Jahr |
| **Verkehrsabsetzbetrag** | `496,00 €` / Jahr |
| **Pendlereuro** | `6,00 €` / km einfacher Fahrtstrecke / Jahr |
| **Pendlerpauschale (klein)** | `58,00 €` (20–40 km) · `113,00 €` (40–60 km) · `168,00 €` (> 60 km) / Monat |
| **Pendlerpauschale (groß)** | `31,00 €` (2–20 km) · `123,00 €` (20–40 km) · `214,00 €` (40–60 km) · `306,00 €` (> 60 km) / Monat |
| **Familienbonus Plus (< 18 Jahre)** | `2.000,16 €` / Jahr (ganz) bzw. `1.000,08 €` / Jahr (halb) |
| **Familienbonus Plus (≥ 18 Jahre)** | `700,08 €` / Jahr (ganz) bzw. `350,04 €` / Jahr (halb) |
| **AVAB / AEAB** | `612,00 €` (1 Kind) · `828,00 €` (2 Kinder) · `1.101,00 €` (3 Kinder) · `+273,00 €` je weiteres Kind |

---

## 4. Sonderzahlungen (§ 67 EStG) & Zulagen (§ 68 EStG)

| Regelung | Kennzahl 2026 |
|---|---|
| **§ 67 Abs. 1 Freibetrag** | `620,00 €` / Jahr |
| **§ 67 Abs. 1 Freigrenze** | `2.615,00 €` Jahressechstel (darunter `0,00 €` SZ-LSt) |
| **§ 77 Abs. 4 Einschleifregelung** | `30 %` des `2.490,00 €` übersteigenden Betrags (bis Jahressechstel `25.000,00 €`) |
| **§ 67 Abs. 1 & 2 Steuersätze** | `6 %` (bis `25.000 €`) · `27 %` (bis `50.000 €`) · `35,75 %` (bis `83.333 €`) · darüber Tarif |
| **§ 67 Abs. 3–8 EStG** | `6 %` fixer Steuersatz (ohne SV-Abzug im Standardfall) |
| **§ 68 Abs. 1 EStG (SFN / SEG)** | `400,00 €` / Monat steuerfrei |
| **§ 68 Abs. 2 EStG (Überstundenzuschlag 50 %)** | max. `15,0` Std. / `170,00 €` / Monat (Standard-Teiler `167`) |
