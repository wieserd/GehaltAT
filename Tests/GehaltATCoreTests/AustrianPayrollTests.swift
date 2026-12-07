import Foundation
import Testing
@testable import GehaltATCore

@Suite("Austrian Payroll 2026 Tests")
struct AustrianPayrollTests {
    let calc = AustrianPayrollCalculator()

    private func makeDate(year: Int, month: Int, day: Int) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna")!
        return cal.date(from: DateComponents(year: year, month: month, day: day))!
    }

    @Test("Geringfügigkeitsgrenze 2026 (551,10 €)")
    func testGeringfuegigkeit2026() {
        let atLimit = calc.calculateMonthlyPayroll(input: SalaryInput(grossMonthly: 551.10, bundesland: .wien))
        #expect(atLimit.sv.isGeringfuegig == true)
        #expect(atLimit.sv.total == 0.0)
        #expect(atLimit.lohnsteuer == 0.0)
        #expect(atLimit.netto == 551.10)

        let aboveLimit = calc.calculateMonthlyPayroll(input: SalaryInput(grossMonthly: 551.11, bundesland: .wien))
        #expect(aboveLimit.sv.isGeringfuegig == false)
        #expect(aboveLimit.sv.total > 0.0)
    }

    @Test("Arbeitslosenversicherung Staffelung 2026 (§ 2a AMPFG)")
    func testAVTiering2026() {
        #expect(calc.avRate(forContributionBase: 2_000.0) == 0.00)
        #expect(calc.avRate(forContributionBase: 2_225.0) == 0.00)
        #expect(calc.avRate(forContributionBase: 2_300.0) == 0.01)
        #expect(calc.avRate(forContributionBase: 2_500.0) == 0.02)
        #expect(calc.avRate(forContributionBase: 3_000.0) == 0.0295)
    }

    @Test("Wien vs. übrige Bundesländer 2026 (WF 0,75 % vs 0,50 %)")
    func testWienVsRestAustria2026() {
        let rest = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 3_500.0, bundesland: .niederoesterreich))
        let wien = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 3_500.0, bundesland: .wien))

        #expect(rest.monthly.sv.total == 632.45)
        #expect(wien.monthly.sv.total == 641.20)
        #expect(AustrianPayrollCalculator.roundCents(wien.monthly.sv.total - rest.monthly.sv.total) == 8.75)

        // Sonderzahlungen are exempt from WF & AK -> identical 17.07 % SV nationwide
        #expect(rest.sonderzahlungen.urlaubszuschuss.sv.total == 597.45)
        #expect(wien.sonderzahlungen.urlaubszuschuss.sv.total == 597.45)
    }

    @Test("Höchstbeitragsgrundlage 2026 (6.930 € laufend / 13.860 € SZ)")
    func testHBG2026() {
        let high = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 8_000.0, bundesland: .oberoesterreich))
        #expect(high.monthly.sv.isCappedAtHBG == true)
        #expect(high.monthly.sv.beitragsgrundlage == 6_930.0)
        #expect(high.monthly.sv.total == 1_252.26)

        // 13th uses 8.000 €, 14th uses remaining 5.860 € of 13.860 € annual SZ HBG
        #expect(high.sonderzahlungen.urlaubszuschuss.sv.beitragsgrundlage == 8_000.0)
        #expect(high.sonderzahlungen.weihnachtsremuneration.sv.beitragsgrundlage == 5_860.0)
        #expect(high.sonderzahlungen.szHBGUsed == 13_860.0)
    }

    @Test("Einkommensteuertarif 2026 (EStG § 33) Stetigkeit & exakte Grenzen")
    func testTaxTariffContinuity2026() {
        let boundaries: [(Double, Double)] = [
            (13_539.0, 0.0),
            (21_992.0, 1_690.60),
            (36_458.0, 6_030.40),
            (70_365.0, 19_593.20),
            (104_859.0, 36_150.32),
            (1_000_000.0, 483_720.82),
            (1_100_000.0, 538_720.82)
        ]
        for (income, expected) in boundaries {
            let (tax, _) = calc.calculateAnnualTariffTax(taxableIncome: income)
            #expect(tax == expected)

            // Continuity check +/- 0.01 around bracket boundary
            let (below, _) = calc.calculateAnnualTariffTax(taxableIncome: income - 0.01)
            let (above, _) = calc.calculateAnnualTariffTax(taxableIncome: income + 0.01)
            #expect(abs(above - below) < 0.02)
        }
    }

    @Test("13. & 14. Gehalt § 67 EStG 2026: Freibetrag, Freigrenze, Einschleifregelung & Überhang")
    func testSonderzahlungen2026() {
        // Standard 3.500 € Rest AT
        let std = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 3_500.0, bundesland: .steiermark))
        #expect(std.sonderzahlungen.urlaubszuschuss.netto == 2_765.60)
        #expect(std.sonderzahlungen.weihnachtsremuneration.netto == 2_728.40)
        #expect(AustrianPayrollCalculator.roundCents(std.sonderzahlungen.urlaubszuschuss.netto - std.sonderzahlungen.weihnachtsremuneration.netto) == 37.20)

        // Freigrenze: J6 <= 2.615 € -> 0 € LSt
        let low = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 1_200.0, bundesland: .tirol))
        #expect(low.sonderzahlungen.jahressechstel == 2_400.0)
        #expect(low.sonderzahlungen.freigrenzeApplied == true)
        #expect(low.sonderzahlungen.totalLohnsteuer == 0.0)

        // Einschleifregelung: J6 = 3.100 € (> 2.615 €), taxable SZ = 2.662,28 € -> capped at 30 % * (2662,28 - 2490) = 51,68 €
        let einschleif = calc.calculateAnnualPayroll(input: SalaryInput(grossMonthly: 1_550.0, bundesland: .salzburg))
        #expect(einschleif.sonderzahlungen.einschleifregelungApplied == true)
        #expect(einschleif.sonderzahlungen.totalLohnsteuer == 51.68)

        // Sechstelüberhang with extra bonus
        let bonus = calc.calculateAnnualPayroll(
            input: SalaryInput(grossMonthly: 3_500.0, bundesland: .wien, extraBonusBrutto: 2_000.0)
        )
        #expect(bonus.sonderzahlungen.totalSechstelueberhang == 2_000.0)
        #expect(bonus.sonderzahlungen.extraBonus?.lohnsteuerUeberhang ?? 0.0 > 0.0)
    }

    @Test("Absetzbeträge 2026 (Pendlereuro 6 €/km, Familienbonus Plus) & Sachbezug")
    func testCreditsAndSachbezug2026() {
        let base = calc.calculateMonthlyPayroll(input: SalaryInput(grossMonthly: 3_500.0, bundesland: .wien))
        let withPendler = calc.calculateMonthlyPayroll(
            input: SalaryInput(
                grossMonthly: 3_500.0,
                bundesland: .wien,
                pendlerpauschale: .klein20bis40,
                pendlerKm: 30
            )
        )
        #expect(withPendler.annualCreditsTotal == 496.0 + 30.0 * 6.0)
        #expect(withPendler.lohnsteuer < base.lohnsteuer)

        let withKids = calc.calculateMonthlyPayroll(
            input: SalaryInput(grossMonthly: 2_000.0, bundesland: .wien, kinderUnter18: 3)
        )
        #expect(withKids.lohnsteuer == 0.0)

        let withSachbezug = calc.calculateMonthlyPayroll(
            input: SalaryInput(grossMonthly: 3_500.0, bundesland: .wien, sachbezugMonthly: 500.0)
        )
        #expect(withSachbezug.sv.total > base.sv.total)
        #expect(withSachbezug.lohnsteuer > base.lohnsteuer)
        #expect(withSachbezug.netto < base.netto)
    }

    @Test("Kündigung zum Stichtag: 30.06.2026, untermonatig, Rückverrechnung, Schaltjahr & UEL")
    func testTerminationAndUEL() {
        let salary = SalaryInput(grossMonthly: 3_500.0, bundesland: .wien)

        // 1. Standard 01.01.2026 - 30.06.2026 (181 / 365 days)
        let juneExit = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
                stichtag: makeDate(year: 2026, month: 6, day: 30),
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(juneExit.isValidDateRange == true)
        #expect(juneExit.daysInYear == 365)
        #expect(juneExit.daysEmployedInYear == 181)
        #expect(juneExit.exitMonthWorkedDays == 30)
        #expect(juneExit.exitMonthGross == 3_500.0)
        let expectedAliquot = AustrianPayrollCalculator.roundCents(3_500.0 * 181.0 / 365.0)
        #expect(juneExit.uzAnspruchBrutto == expectedAliquot)
        #expect(juneExit.wrAnspruchBrutto == expectedAliquot)

        // 2. Mid-month 15.05.2026 (15 / 31 days in May)
        let midMay = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2024, month: 1, day: 1),
                stichtag: makeDate(year: 2026, month: 5, day: 15),
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(midMay.exitMonthWorkedDays == 15)
        #expect(midMay.exitMonthTotalDays == 31)
        #expect(midMay.exitMonthGross == AustrianPayrollCalculator.roundCents(3_500.0 * 15.0 / 31.0))

        // 3. Rückverrechnung when full UZ (3.500 €) already paid before 30.06.2026
        let clawback = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
                stichtag: makeDate(year: 2026, month: 6, day: 30),
                alreadyPaidUZBrutto: 3_500.0,
                alreadyPaidWRBrutto: 0.0,
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(clawback.uzDifferenzBrutto < 0.0)
        #expect(clawback.wrDifferenzBrutto > 0.0)
        #expect(clawback.szDifferenzGesamtBrutto == AustrianPayrollCalculator.roundCents(2.0 * expectedAliquot - 3_500.0))
        #expect(AustrianPayrollCalculator.roundCents(clawback.uzAnspruchNetto + clawback.wrAnspruchNetto) == clawback.szClaimNettoTotal)
        #expect(AustrianPayrollCalculator.roundCents(clawback.uzPaidNetto + clawback.wrPaidNetto) == clawback.szPaidNettoTotal)
        #expect(AustrianPayrollCalculator.roundCents(clawback.szClaimNettoTotal - clawback.szPaidNettoTotal) == clawback.szDifferenzNetto)

        // 4. Mid-year entry 01.03.2026 - 30.06.2026 = 122 / 365 days
        let midEntry = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2026, month: 3, day: 1),
                stichtag: makeDate(year: 2026, month: 6, day: 30),
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(midEntry.daysEmployedInYear == 122)

        // 5. Leap year 2028: 01.01.2028 - 30.06.2028 = 182 / 366 days
        let leap = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
                stichtag: makeDate(year: 2028, month: 6, day: 30),
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(leap.daysInYear == 366)
        #expect(leap.daysEmployedInYear == 182)

        // 6. Urlaubsersatzleistung (25 AT / Teiler 22 + Alturlaub)
        let uelCase = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
                stichtag: makeDate(year: 2026, month: 6, day: 30),
                includeUrlaubsersatzleistung: true,
                urlaubsmodell: .arbeitstage25,
                urlaubsjahrModus: .eintrittsdatum,
                konsumierteUrlaubstage: 5.0,
                alturlaubTage: 3.0
            )
        )
        let uel = uelCase.uel!
        #expect(uel.aliquoteTageLaufendesJahr == AustrianPayrollCalculator.roundCents(25.0 * 181.0 / 365.0))
        #expect(uel.alturlaubTage == 3.0)
        #expect(uel.gesamtOffeneTage == AustrianPayrollCalculator.roundCents(uel.offeneTageLaufendesJahr + 3.0))
        #expect(uel.totalBrutto > 0.0)
        #expect(uel.svVerlaengerungKalendertage > 0)

        // 7. Begründete Entlassung with SZ-Verlust
        let entlassung = calc.calculateTermination(
            salaryInput: salary,
            terminationInput: TerminationInput(
                eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
                stichtag: makeDate(year: 2026, month: 6, day: 30),
                kuendigungsart: .begruendeteEntlassung,
                szVerlustBeiEntlassung: true,
                includeUrlaubsersatzleistung: false
            )
        )
        #expect(entlassung.uzAnspruchBrutto == 0.0)
        #expect(entlassung.wrAnspruchBrutto == 0.0)
    }

    @Test("Überstundenpauschale & automatische § 68 Abs. 2 Herausrechnung 2026")
    func testUeberstundenpauschale2026() {
        let withAuto68 = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            gehaltsmodell: .ueberstundenpauschale,
            ueberstundenpauschaleMonat: 600.0,
            pauschalierteUeberstunden: 10.0,
            ueberstundenTeiler: 167.0,
            autoExtractParagraph68Abs2: true,
            uepInSonderzahlungen: false
        )
        let withoutAuto68 = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            gehaltsmodell: .ueberstundenpauschale,
            ueberstundenpauschaleMonat: 600.0,
            pauschalierteUeberstunden: 10.0,
            ueberstundenTeiler: 167.0,
            autoExtractParagraph68Abs2: false,
            uepInSonderzahlungen: false
        )

        let resAuto = calc.calculateAnnualPayroll(input: withAuto68)
        let resNoAuto = calc.calculateAnnualPayroll(input: withoutAuto68)

        #expect(resAuto.monthly.grundgehaltBrutto == 3_500.0)
        #expect(resAuto.monthly.uepOderAllInAnteil == 600.0)
        #expect(resAuto.monthly.resultierenderEndbetragBrutto == 4_100.0)
        #expect(resAuto.monthly.zulagen68AutoAusUEP == 104.79)
        #expect(resAuto.monthly.sv.total == resNoAuto.monthly.sv.total)
        #expect(resAuto.monthly.lohnsteuer < resNoAuto.monthly.lohnsteuer)
        #expect(resAuto.sonderzahlungen.urlaubszuschuss.gross == 3_500.0)

        var withUEPInSZ = withAuto68
        withUEPInSZ.uepInSonderzahlungen = true
        let resSZ = calc.calculateAnnualPayroll(input: withUEPInSZ)
        #expect(resSZ.sonderzahlungen.urlaubszuschuss.gross == 4_100.0)

        // Cap at 15 hours / 170 € in 2026
        let cappedInput = SalaryInput(
            grossMonthly: 5_000.0,
            bundesland: .wien,
            gehaltsmodell: .ueberstundenpauschale,
            ueberstundenpauschaleMonat: 2_000.0,
            pauschalierteUeberstunden: 20.0,
            ueberstundenTeiler: 167.0,
            autoExtractParagraph68Abs2: true
        )
        let cappedRes = calc.calculateMonthlyPayroll(input: cappedInput)
        #expect(cappedRes.zulagen68AutoAusUEP == 170.0)
    }

    @Test("All-In-Vereinbarung: Überzahlung & 13./14. Gehalt")
    func testAllInVereinbarung() {
        let allInInput = SalaryInput(
            grossMonthly: 4_800.0,
            bundesland: .niederoesterreich,
            gehaltsmodell: .allIn,
            allInGrundgehaltMonat: 3_600.0,
            pauschalierteUeberstunden: 12.0,
            ueberstundenTeiler: 167.0,
            autoExtractParagraph68Abs2: true
        )
        let res = calc.calculateAnnualPayroll(input: allInInput)
        #expect(res.monthly.grundgehaltBrutto == 3_600.0)
        #expect(res.monthly.uepOderAllInAnteil == 1_200.0)
        #expect(res.monthly.resultierenderEndbetragBrutto == 4_800.0)
        #expect(res.monthly.zulagen68AutoAusUEP > 0.0)
        #expect(res.sonderzahlungen.urlaubszuschuss.gross == 4_800.0)
        #expect(res.sonderzahlungen.weihnachtsremuneration.gross == 4_800.0)
    }

    @Test("Alle 12 Lohnzettel-Positionen & exakte Netto-Abstimmung")
    func testLohnzettelAll12FieldsAndReconciliation() {
        let input = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            zulagenZuschlaege68ManuellMonat: 100.0,
            steuerfrei26Monat: 80.0,
            steuerfrei3Und124Monat: 50.0,
            steuerfrei3Und124SVPflichtig: false,
            bezuege67Abs3Bis8Jahr: 2_000.0,
            extraBonusBrutto: 1_000.0
        )
        let res = calc.calculateAnnualPayroll(input: input)
        let m = res.monthly
        let lz = res.lohnzettelJahr

        // § 26 is excluded from Bezüge ohne § 26, SV-free and LSt-free
        #expect(m.bezuegeOhne26Entgelt == 3_650.0)
        #expect(m.sv.beitragsgrundlage == 3_600.0)
        #expect(lz.bezuegeOhne26Entgelt == 43_800.0)
        #expect(lz.zulagenZuschlaege68 == 1_200.0)
        #expect(lz.steuerfrei26 == 960.0)
        #expect(lz.steuerfrei3Und124 == 600.0)
        #expect(lz.jahressechstel == 7_200.0)
        #expect(lz.bezuege67Abs1Und2 == 7_200.0)
        #expect(lz.ueberhang67Abs1Und2 == 800.0)
        #expect(lz.bezuege67Abs3Bis8 == 2_000.0)
        #expect(lz.svBeitragLaufend == AustrianPayrollCalculator.roundCents(m.sv.total * 12.0))
        #expect(lz.lstBeitragLaufend == AustrianPayrollCalculator.roundCents(m.lohnsteuer * 12.0))
        #expect(lz.svBeitragSZ == res.sonderzahlungen.totalSV)
        #expect(lz.lstBeitragSZ == res.sonderzahlungen.totalLohnsteuer)
        #expect(lz.endbetragNetto == res.annualNetto)

        // With SV-pflichtig § 3 / § 124 (e.g. Mitarbeiterprämie 2026)
        var svPflichtigInput = input
        svPflichtigInput.steuerfrei3Und124SVPflichtig = true
        let resSV = calc.calculateMonthlyPayroll(input: svPflichtigInput)
        #expect(resSV.sv.beitragsgrundlage == 3_650.0)
    }

    @Test("Kündigung Endabrechnung: 13./14. Brutto & Netto und Lohnzettel-Abstimmung")
    func testTerminationLohnzettelAndSZBruttoNetto() {
        let salary = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            gehaltsmodell: .ueberstundenpauschale,
            ueberstundenpauschaleMonat: 400.0,
            uepInSonderzahlungen: false,
            steuerfrei26Monat: 50.0
        )
        let termInput = TerminationInput(
            eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
            stichtag: makeDate(year: 2026, month: 6, day: 30),
            includeUrlaubsersatzleistung: true,
            konsumierteUrlaubstage: 5.0
        )
        let term = calc.calculateTermination(salaryInput: salary, terminationInput: termInput)

        #expect(term.uzAnspruchBrutto > 0.0)
        #expect(term.uzAnspruchNetto > 0.0)
        #expect(term.uzAnspruchNetto < term.uzAnspruchBrutto)
        #expect(term.wrAnspruchBrutto > 0.0)
        #expect(term.wrAnspruchNetto > 0.0)
        #expect(term.wrAnspruchNetto < term.wrAnspruchBrutto)
        #expect(term.lohnzettelEndabrechnung.steuerfrei26 == 50.0)
        #expect(term.lohnzettelEndabrechnung.bezuege67Abs3Bis8 == (term.uel?.totalBrutto ?? 0.0))
        #expect(term.lohnzettelEndabrechnung.endbetragNetto == term.endabrechnungNetto)

        // Detailed SV & LSt breakdown reconciliation
        #expect(term.exitMonthSVBreakdown.total == term.exitMonthSV)
        #expect(AustrianPayrollCalculator.roundCents(term.szDiffKV + term.szDiffPV + term.szDiffAV) == term.szDifferenzSV)
        #expect(AustrianPayrollCalculator.roundCents(term.szDiffLStBeguenstigt + term.szDiffLStUeberhang) == term.szDifferenzLSt)

        let uel = term.uel!
        #expect(AustrianPayrollCalculator.roundCents(uel.svLaufend + uel.svSZ) == uel.svTotal)
        #expect(AustrianPayrollCalculator.roundCents(uel.lstLaufend + uel.lstSZBeguenstigt + uel.lstSZUeberhang) == uel.lohnsteuerTotal)
        #expect(AustrianPayrollCalculator.roundCents(term.exitMonthSV + term.szDifferenzSV + uel.svTotal) == term.endabrechnungSV)
        #expect(AustrianPayrollCalculator.roundCents(term.exitMonthLSt + term.szDifferenzLSt + uel.lohnsteuerTotal) == term.endabrechnungLSt)
        #expect(AustrianPayrollCalculator.roundCents(term.uzAnspruchNetto + term.wrAnspruchNetto) == term.szClaimNettoTotal)
        #expect(AustrianPayrollCalculator.roundCents(term.uzPaidNetto + term.wrPaidNetto) == term.szPaidNettoTotal)
        #expect(AustrianPayrollCalculator.roundCents(term.szClaimNettoTotal - term.szPaidNettoTotal) == term.szDifferenzNetto)
    }

    @Test("Unterjährige Gehaltserhöhung: Fälligkeitsprinzip & Kontrollsechstel-Überhang")
    func testMidYearRaiseFaelligkeitsprinzipAndKontrollsechstel() {
        let input = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            uzPayoutMonth: 6,
            wrPayoutMonth: 11,
            gehaltsanpassungen: [
                SalaryAdjustment(effectiveMonth: 5, newGrossMonthly: 4_500.0, bezeichnung: "Beförderung")
            ],
            szBemessungsModus: .faelligkeitsprinzip
        )
        let res = calc.calculateAnnualPayroll(input: input)

        #expect(res.hasMidYearAdjustments == true)
        #expect(res.monthlyBreakdown.count == 12)
        for m in 0..<4 {
            #expect(res.monthlyBreakdown[m].grossCash == 3_500.0)
        }
        for m in 4..<12 {
            #expect(res.monthlyBreakdown[m].grossCash == 4_500.0)
        }
        #expect(res.sonderzahlungen.jahressechstel == 8_333.33)
        #expect(res.sonderzahlungen.urlaubszuschuss.gross == 4_500.0)
        #expect(res.sonderzahlungen.weihnachtsremuneration.gross == 4_500.0)
        #expect(res.sonderzahlungen.totalSechstelueberhang == 666.67)
        #expect(res.lohnzettelJahr.endbetragNetto == res.annualNetto)
    }

    @Test("Unterjähriger Teilzeitwechsel: Mischberechnung & ANV-Steuergutschrift")
    func testMidYearPartTimeMischberechnung() {
        let input = SalaryInput(
            grossMonthly: 4_000.0,
            bundesland: .wien,
            gehaltsanpassungen: [
                SalaryAdjustment(effectiveMonth: 7, newGrossMonthly: 2_000.0, bezeichnung: "Teilzeit 50 %")
            ],
            szBemessungsModus: .mischberechnung
        )
        let res = calc.calculateAnnualPayroll(input: input)

        #expect(res.sonderzahlungen.urlaubszuschuss.gross == 3_000.0)
        #expect(res.sonderzahlungen.weihnachtsremuneration.gross == 3_000.0)
        #expect(res.sonderzahlungen.jahressechstel == 6_000.0)
        #expect(res.sonderzahlungen.totalSechstelueberhang == 0.0)
        #expect(res.estimatedANVRefund > 0.0)
        #expect(res.lohnzettelJahr.endbetragNetto == res.annualNetto)
    }

    @Test("Kündigung mit unterjähriger Gehaltsanpassung (YTD-Kontrollsechstel & Austrittsmonat)")
    func testTerminationWithMidYearAdjustment() {
        let salary = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            gehaltsanpassungen: [
                SalaryAdjustment(effectiveMonth: 4, newGrossMonthly: 4_200.0, bezeichnung: "Gehaltserhöhung")
            ],
            szBemessungsModus: .faelligkeitsprinzip
        )
        let termInput = TerminationInput(
            eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
            stichtag: makeDate(year: 2026, month: 6, day: 30),
            includeUrlaubsersatzleistung: false
        )
        let term = calc.calculateTermination(salaryInput: salary, terminationInput: termInput)

        #expect(term.exitMonthGross == 4_200.0)
        #expect(term.ytdLaufendBrutto == 23_100.0)
        #expect(term.kontrollsechstel == 3_850.0)
        #expect(term.lohnzettelEndabrechnung.endbetragNetto == term.endabrechnungNetto)
    }

    @Test("Monats-Gehaltszettel regulär (Juni mit ÜStd.Pauschale Grdl./ZS & Urlaubszuschuss)")
    func testMonthlyPayslipRegularWithUEPAndUZ() {
        let salary = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien,
            gehaltsmodell: .ueberstundenpauschale,
            ueberstundenpauschaleMonat: 600.0,
            pauschalierteUeberstunden: 10.0,
            ueberstundenTeiler: 167.0,
            autoExtractParagraph68Abs2: true,
            uepInSonderzahlungen: false,
            uzPayoutMonth: 6,
            wrPayoutMonth: 11
        )
        let termInput = TerminationInput(
            eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
            stichtag: makeDate(year: 2026, month: 6, day: 30)
        )
        let payslip = calc.calculateMonthlyPayslip(
            salaryInput: salary,
            terminationInput: termInput,
            year: 2026,
            month: 6,
            considerTermination: false
        )

        #expect(payslip.isAfterTermination == false)
        #expect(payslip.isTerminationMonth == false)
        #expect(payslip.gehaltBrutto == 3_500.0)
        #expect(payslip.uestPauschaleGrundlohn == 400.0)
        #expect(payslip.uestPauschaleZuschlagFrei == 104.79)
        #expect(payslip.uestPauschaleZuschlagPflichtig == 95.21)
        #expect(AustrianPayrollCalculator.roundCents(payslip.uestPauschaleGrundlohn + payslip.uestPauschaleZuschlagFrei + payslip.uestPauschaleZuschlagPflichtig) == 600.0)
        #expect(payslip.urlaubszuschuss == 3_500.0)
        #expect(payslip.summeBrutto == 7_600.0)
        #expect(payslip.summeNetto == AustrianPayrollCalculator.roundCents(payslip.summeBrutto - payslip.summeGesetzlicheAbzuege))
        #expect(payslip.bvBeitragMonat > 0.0)
        #expect(payslip.bvBeitragVormonate > 0.0)
        #expect(payslip.aliquoterResturlaubTage > 0.0)
        #expect(payslip.jahressummen.bezuegeOhne26Entgelt == 24_600.0)
    }

    @Test("Monats-Gehaltszettel Austrittsmonat & Folgemonat (Endabrechnung, Vormonate & Abstimmung)")
    func testMonthlyPayslipTerminationMonthReconciliation() {
        let salary = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien
        )
        let termInput = TerminationInput(
            eintrittsdatum: makeDate(year: 2025, month: 1, day: 1),
            stichtag: makeDate(year: 2026, month: 6, day: 30),
            alreadyPaidUZBrutto: 3_500.0,
            alreadyPaidWRBrutto: 0.0,
            includeUrlaubsersatzleistung: true,
            konsumierteUrlaubstage: 5.0
        )

        let term = calc.calculateTermination(salaryInput: salary, terminationInput: termInput)
        let exitPayslip = calc.calculateMonthlyPayslip(
            salaryInput: salary,
            terminationInput: termInput,
            year: 2026,
            month: 6,
            considerTermination: true
        )

        #expect(exitPayslip.isTerminationMonth == true)
        #expect(exitPayslip.isAfterTermination == false)
        #expect(exitPayslip.summeBrutto == term.endabrechnungBrutto)
        #expect(exitPayslip.summeGesetzlicheAbzuege == AustrianPayrollCalculator.roundCents(term.endabrechnungSV + term.endabrechnungLSt))
        #expect(exitPayslip.summeNetto == term.endabrechnungNetto)
        #expect(exitPayslip.svBeitragSZVormonate < 0.0)
        #expect(exitPayslip.lstBeitragSZVormonate < 0.0)
        #expect(exitPayslip.jahressummen.jahressechstel == term.kontrollsechstel)

        let afterPayslip = calc.calculateMonthlyPayslip(
            salaryInput: salary,
            terminationInput: termInput,
            year: 2026,
            month: 7,
            considerTermination: true
        )
        #expect(afterPayslip.isAfterTermination == true)
        #expect(afterPayslip.summeBrutto == 0.0)
        #expect(afterPayslip.summeNetto == 0.0)
        #expect(afterPayslip.jahressummen == exitPayslip.jahressummen)
    }

    @Test("Codable JSON-Export für alle Eingaben und Berechnungsergebnisse")
    func testCodableJSONSerialization() throws {
        let salary = SalaryInput(
            grossMonthly: 4_678.86,
            bundesland: .wien,
            gehaltsmodell: .allIn,
            gehaltsanpassungen: [
                SalaryAdjustment(effectiveMonth: 7, newGrossMonthly: 4_807.53, bezeichnung: "Erhöhung Juli")
            ]
        )
        let termInput = TerminationInput(
            eintrittsdatum: makeDate(year: 2023, month: 6, day: 5),
            stichtag: makeDate(year: 2026, month: 10, day: 31),
            kuendigungsart: .einvernehmlicheLoesung,
            alreadyPaidUZBrutto: 4_678.86,
            includeUrlaubsersatzleistung: false
        )

        let annual = calc.calculateAnnualPayroll(input: salary)
        let termination = calc.calculateTermination(salaryInput: salary, terminationInput: termInput)
        let payslip = calc.calculateMonthlyPayslip(
            salaryInput: salary,
            terminationInput: termInput,
            year: 2026,
            month: 10,
            considerTermination: true
        )

        struct BundlePayload: Encodable {
            let salaryInput: SalaryInput
            let annualResult: AnnualPayrollResult
            let terminationInput: TerminationInput
            let terminationResult: TerminationResult
            let payslipResult: MonthlyPayslipResult
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        let payload = BundlePayload(
            salaryInput: salary,
            annualResult: annual,
            terminationInput: termInput,
            terminationResult: termination,
            payslipResult: payslip
        )
        let data = try encoder.encode(payload)
        let parsed = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        #expect(parsed != nil)
        #expect(parsed?["salaryInput"] != nil)
        #expect(parsed?["annualResult"] != nil)
        #expect(parsed?["terminationInput"] != nil)
        #expect(parsed?["terminationResult"] != nil)
        #expect(parsed?["payslipResult"] != nil)
    }
}
