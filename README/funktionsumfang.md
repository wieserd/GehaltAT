← [Zurück zur Übersicht](../README.md)

# Funktionsumfang (Österreich 2026)

GehaltAT 2026 bildet alle fünf Hauptbereiche der österreichischen Lohn- und Gehaltsverrechnung sowohl in der Web-/macOS-App als auch im CLI und als strukturierter JSON-Export ab.

---

## 1. Übersicht (Brutto-Netto 2026)

- **Gehaltsmodelle:**
  - **Grundgehalt** (`normal`): Klassisches Monatsbrutto ohne Überstundenpauschale.
  - **Überstundenpauschale** (`ueberstundenpauschale`): Aufteilung in Grundlohn-Anteil (2/3) sowie steuerfreien (§ 68 Abs. 2 EStG 2026: bis zu 15 Std. / max. `170,00 €` pro Monat) und steuerpflichtigen Zuschlagsanteil (1/3); wahlweise Einrechnung der ÜP in 13. & 14. Gehalt (`uepInSonderzahlungen`).
  - **All-In-Vereinbarung** (`allIn`): Ausweisung von KV-/Grundgehalt laut Dienstzettel (§ 2g AVRAG) und All-In-Überzahlung bei vollem Sonderzahlungsanspruch sowie automatischer § 68 Abs. 2 Herausrechnung.
- **Unterjährige Gehaltsanpassungen:**
  - Beliebig viele Änderungen ab einem gewählten Kalendermonat (2 = Feb bis 12 = Dez), z. B. KV-Erhöhung, Beförderung oder Teilzeitwechsel.
  - Wahl zwischen **Fälligkeitsprinzip** (Gehalt im Auszahlungsmonat) und **Mischberechnung** (Jahresdurchschnitt).
  - Automatische Berechnung von **Kontrollsechstel-Überhang (§ 77 Abs. 4a EStG)** und **geschätzter Arbeitnehmerveranlagung (ANV-Steuergutschrift)** bei schwankenden Monatsbezügen.
- **Steuerliche & SV-Details:**
  - Zulagen/Zuschläge **§ 68 EStG** (manuell SFN/SEG bis `400,00 €/Mo` steuerfrei, SV-pflichtig), steuerfreie Bezüge **§ 26 EStG** (Diäten, km-Geld, Telearbeit – SV- & LSt-frei), **§ 3 & § 124 EStG** (optional SV-pflichtig, z. B. Mitarbeiterprämie 2026) und Sachbezug (z. B. Dienstauto).
  - **Pendlerpauschale** (klein/groß), **Pendlereuro** (`6,00 €/km/Jahr`), **Familienbonus Plus** (< 18 J. / ≥ 18 J., ganz oder halb) sowie **AVAB / AEAB**.
  - Vollständige Aufschlüsselung aller **12 Lohnzettel-Positionen (L16-Schema)** wahlweise auf Monats- oder Jahresbasis (`Gesamtjahr 14×` vs. `Monat laufend`), inkl. SVG-Donut-Chart und SV-Detailaufschlüsselung.

---

## 2. 13. & 14. Gehalt (§ 67 EStG 2026)

- Urlaubszuschuss (13. Gehalt) & Weihnachtsremuneration (14. Gehalt) inklusive **Jahressechstel-Überwachung** und gemeinsamer jährlicher SZ-Höchstbeitragsgrundlage (`13.860,00 €`).
- Automatische Anwendung von:
  - **620,00 € Freibetrag** (§ 67 Abs. 1 EStG)
  - **2.615,00 € Freigrenze** (§ 67 Abs. 1 EStG: 0 € LSt bei Jahressechstel ≤ `2.615,00 €`)
  - **Einschleifregelung** (§ 77 Abs. 4 EStG: Deckelung auf 30 % über `2.490,00 €`)
  - **Staffelsätzen** (`6 %`, `27 %`, `35,75 %`, darüber Tarif)
- Simulation zusätzlicher **Prämien/Boni** (inkl. Prüfung auf Sechstelüberhang) sowie sonstiger Bezüge nach **§ 67 Abs. 3–8 EStG** (Abfertigung, Vergleichssummen, Nachzahlungen).

---

## 3. Kündigung zum Stichtag / Endabrechnung

- **Beendigungsarten:** Dienstnehmerkündigung, Dienstgeberkündigung, einvernehmliche Auflösung, begründete Entlassung / unberechtigter Austritt (inkl. Option für KV-Sonderzahlungsverlust).
- **Aliquotierung:**
  - Laufendes Gehalt im Austrittsmonat nach Kalendertagen (inkl. täglicher HBG-Deckelung `231,00 €/Tag`).
  - Aliquote Sonderzahlungen nach **Kalendertagen (365/366)** oder **Monatszwölfteln (1/12)**.
- **Sonderzahlungs-Gegenrechnung:**
  - Vergleich zwischen bis zum Stichtag zustehendem Anspruch (Soll) und bereits erhaltenen Sonderzahlungen (Ist) → Nachzahlung (`+`) oder Rückverrechnung (`−`).
  - Separate **SV-Differenz** (KV, PV, AV – ohne AK/WF) und **LSt-Differenz** (begünstigt § 67 Abs. 1 vs. Kontrollsechstel-Überhang § 67 Abs. 2) sowie L16-Endabrechnung.
- **Urlaubsersatzleistung (UEL § 10 UrlG / § 67 Abs. 8 lit. d EStG):**
  - 5-Tage-Woche (`25 AT`, Teiler `22`) oder 6-Tage-Woche (`30 WT`, Teiler `26`).
  - Urlaubsjahr ab **Eintrittsdatum** oder **Kalenderjahr**, Berücksichtigung von verbrauchtem Urlaub und Alturlaub.
  - Getrennte Berechnung von laufendem Anteil, SZ-Anteil und **SV-Verlängerung in Kalendertagen** inkl. SV-Enddatum.

---

## 4. Monatlicher Gehaltszettel & DIN-A4 PDF-Export

- Realistische Monatsabrechnung für jeden beliebigen Monat (`1..12`), wahlweise mit oder ohne Berücksichtigung des Austrittsdatums:
  - Ausweis von `Gehalt (brutto)`, `ÜStd.Pauschale Grdl.`, `ÜStd.Pauschale ZS pfl.`, `ÜStd.Pauschale ZS frei (§ 68 Abs. 2)`, `All-In Überzahlung`, § 68 / § 26 / § 3 & § 124 Bezügen, SZ-Nachzahlungen/Rückverrechnungen und UEL.
  - Abzüge inkl. `SV Beitrag SZ Vormonate` und `LSt Beitrag SZ Vormonate`.
  - Arbeitgeberbeitrag zur Betrieblichen Vorsorge (`BV Beitrag` & `BV Beitrag Vormonate`, `1,53 %`), `Aliquoter Resturlaub` in Tagen sowie kumulierte **Jahressummen (L16)**.
- **DIN-A4 PDF-Export (ReportLab):** Direkt aus der Web-/macOS-App (nativer Speichern-Dialog bzw. Öffnen in der Vorschau-App) sowie headless über `--pdf` im CLI.

---

## 5. Jahresverlauf & Tarif 2026

- Konfigurierbare Auszahlungsmonate für 13. & 14. Gehalt (`uzPayoutMonth` / `wrPayoutMonth`).
- Interaktives **12-Monate-Balkendiagramm** (Inline-SVG) mit Hover-Tooltip für Monatsbrutto, laufendes Netto, 13./14. Gehalt und unterjährige Anpassungen.
- Vollständige Übersicht der **7 Einkommensteuer-Tarifstufen 2026 (EStG § 33)** mit Hervorhebung der aktuellen persönlichen Grenzstufe sowie ASVG-Grenzwerten und jährlichem BVK-Dienstgeberbeitrag.

---

## 6. JSON-Export in jeder Sektion

- Über den fixierten **„Copy JSON“**-Button in der Topbar der App (oder `--json` im CLI) lassen sich alle Eingaben und berechneten Ergebnisse der aktiven Sektion (`uebersicht`, `sonderzahlungen`, `kuendigung`, `gehaltszettel`, `jahresverlauf`) als formatiertes **ISO-8601-JSON** in die Zwischenablage kopieren.
