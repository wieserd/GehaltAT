import Foundation

/// Austrian payroll, social security (ASVG), income tax (§ 33 EStG), special payments (§ 67 EStG),
/// allowances (§ 68, § 26, § 3 / § 124 EStG), and termination settlement (Kündigung zum Stichtag) calculator.
public struct AustrianPayrollCalculator: Sendable {
    public let params: TaxYearParameters

    public init(params: TaxYearParameters = .austria2026) {
        self.params = params
    }

    public static func roundCents(_ value: Double) -> Double {
        (value * 100.0).rounded(.toNearestOrAwayFromZero) / 100.0
    }

    // MARK: - § 68 Abs. 2 EStG Überstundenzuschläge aus ÜP / All-In

    /// Automatically calculates the tax-free § 68 Abs. 2 EStG overtime surcharge portion
    /// embedded within an Überstundenpauschale or All-In overpayment (2026: max 15 hrs / 170 €).
    public func calculateAutoParagraph68Abs2(input: SalaryInput) -> Double {
        guard input.autoExtractParagraph68Abs2,
              input.gehaltsmodell != .normal,
              input.pauschalierteUeberstunden > 0.0,
              input.uepOderAllInAnteilMonat > 0.0
        else {
            return 0.0
        }

        let grundgehalt = input.grundgehaltBruttoMonat
        guard grundgehalt > 0.0 else { return 0.0 }

        let teiler = max(1.0, input.ueberstundenTeiler)
        let stundensatz = grundgehalt / teiler
        let zuschlag50ProStunde = stundensatz * 0.50
        let cappedHours = min(max(0.0, input.pauschalierteUeberstunden), params.paragraph68Abs2MaxStunden)
        let rawSurcharge = cappedHours * zuschlag50ProStunde

        // A 50 % surcharge is at most 1/3 of a 150 % overtime lump sum.
        let maxFromOvertimePay = input.uepOderAllInAnteilMonat / 3.0
        return Self.roundCents(min(rawSurcharge, min(params.paragraph68Abs2LimitMonat, maxFromOvertimePay)))
    }

    // MARK: - Sozialversicherung (ASVG)

    /// Determines the employee unemployment insurance (AV) rate per § 2a AMPFG.
    public func avRate(forContributionBase base: Double) -> Double {
        let sanitized = max(0.0, base)
        for tier in params.avTiers where sanitized <= tier.upperBound {
            return tier.rate
        }
        return params.avRateFull
    }

    /// Calculates employee social security deductions for an ongoing monthly salary (laufender Bezug).
    public func calculateSVLaufend(
        grossCash: Double,
        sachbezug: Double,
        bundesland: Bundesland,
        hbgCapOverride: Double? = nil,
        geringfuegigOverride: Bool? = nil
    ) -> SVBreakdown {
        let totalGross = max(0.0, grossCash) + max(0.0, sachbezug)
        guard totalGross > 0.0 else { return .zero }

        let isGeringfuegig = geringfuegigOverride ?? (totalGross <= params.geringfuegigkeitsgrenze)
        if isGeringfuegig {
            return SVBreakdown(
                beitragsgrundlage: totalGross,
                isGeringfuegig: true,
                isCappedAtHBG: false,
                kv: 0.0,
                pv: 0.0,
                av: 0.0,
                avRate: 0.0,
                ak: 0.0,
                wf: 0.0,
                total: 0.0
            )
        }

        let hbgCap = max(0.0, hbgCapOverride ?? params.hbgLaufendMonat)
        let isCapped = totalGross > hbgCap
        let bgl = min(totalGross, hbgCap)

        let avRate = avRate(forContributionBase: bgl)
        let wfRate = bundesland.isWien ? params.wfRateWien : params.wfRateStandard

        let kv = Self.roundCents(bgl * params.kvRate)
        let pv = Self.roundCents(bgl * params.pvRate)
        let av = Self.roundCents(bgl * avRate)
        let ak = Self.roundCents(bgl * params.akRate)
        let wf = Self.roundCents(bgl * wfRate)
        let total = Self.roundCents(kv + pv + av + ak + wf)

        return SVBreakdown(
            beitragsgrundlage: Self.roundCents(bgl),
            isGeringfuegig: false,
            isCappedAtHBG: isCapped,
            kv: kv,
            pv: pv,
            av: av,
            avRate: avRate,
            ak: ak,
            wf: wf,
            total: total
        )
    }

    /// Calculates employee social security deductions for a special payment (Sonderzahlung: 13./14. Gehalt).
    /// Special payments are exempt from AK (0.50 %) and WF (0.50 % / 0.75 % in Wien),
    /// and share a combined annual HBG of 13.860 € (2026).
    public func calculateSVSonderzahlung(
        gross: Double,
        isGeringfuegig: Bool,
        remainingAnnualHBG: Double
    ) -> (breakdown: SVBreakdown, remainingHBG: Double) {
        let sanitizedGross = max(0.0, gross)
        guard sanitizedGross > 0.0 else { return (.zero, remainingAnnualHBG) }

        if isGeringfuegig {
            return (
                SVBreakdown(
                    beitragsgrundlage: sanitizedGross,
                    isGeringfuegig: true,
                    isCappedAtHBG: false,
                    kv: 0.0,
                    pv: 0.0,
                    av: 0.0,
                    avRate: 0.0,
                    ak: 0.0,
                    wf: 0.0,
                    total: 0.0
                ),
                remainingAnnualHBG
            )
        }

        let availableHBG = max(0.0, remainingAnnualHBG)
        let bgl = min(sanitizedGross, availableHBG)
        let isCapped = sanitizedGross > availableHBG
        let nextRemainingHBG = Self.roundCents(max(0.0, availableHBG - bgl))

        let avRate = avRate(forContributionBase: sanitizedGross)

        let kv = Self.roundCents(bgl * params.kvRate)
        let pv = Self.roundCents(bgl * params.pvRate)
        let av = Self.roundCents(bgl * avRate)
        let total = Self.roundCents(kv + pv + av)

        let breakdown = SVBreakdown(
            beitragsgrundlage: Self.roundCents(bgl),
            isGeringfuegig: false,
            isCappedAtHBG: isCapped,
            kv: kv,
            pv: pv,
            av: av,
            avRate: avRate,
            ak: 0.0,
            wf: 0.0,
            total: total
        )
        return (breakdown, nextRemainingHBG)
    }

    // MARK: - Einkommensteuer / Lohnsteuer (EStG § 33)

    /// Calculates annual tariff income tax before tax credits (Absetzbeträge).
    public func calculateAnnualTariffTax(taxableIncome: Double) -> (tax: Double, marginalRate: Double) {
        let income = max(0.0, taxableIncome)
        for bracket in params.taxBrackets {
            let matchesUpper = bracket.upperBound.map { income <= $0 } ?? true
            if matchesUpper {
                let rawTax = max(0.0, income * bracket.rate - bracket.deductionConstant)
                return (Self.roundCents(rawTax), bracket.rate)
            }
        }
        return (0.0, 0.0)
    }

    /// Calculates annual direct tax credits (Verkehrsabsetzbetrag, Pendlereuro, Familienbonus Plus, AVAB/AEAB).
    public func calculateAnnualCredits(input: SalaryInput) -> Double {
        var credits = params.verkehrsabsetzbetragJahr

        if input.pendlerpauschale != .keine, input.pendlerKm > 0 {
            credits += Double(input.pendlerKm) * params.pendlereuroPerKmJahr
        }

        let fbFactor = input.familienbonusHalb ? 0.5 : 1.0
        let under18 = Double(max(0, input.kinderUnter18))
        let over18 = Double(max(0, input.kinderAb18))
        credits += under18 * params.familienbonusUnder18Jahr * fbFactor
        credits += over18 * params.familienbonusOver18Jahr * fbFactor

        let totalChildren = max(0, input.kinderUnter18) + max(0, input.kinderAb18)
        if input.alleinverdienerOderErzieher, totalChildren > 0 {
            switch totalChildren {
            case 1:
                credits += params.avab1Kind
            case 2:
                credits += params.avab2Kinder
            default:
                credits += params.avab3Kinder + Double(totalChildren - 3) * params.avabZusatzKind
            }
        }

        return Self.roundCents(credits)
    }

    /// Calculates the monthly ongoing salary (laufender Bezug), including ÜP/All-In and all Lohnzettel lines.
    public func calculateMonthlyPayroll(input: SalaryInput) -> MonthlyPayrollResult {
        let grundgehaltBrutto = Self.roundCents(input.grundgehaltBruttoMonat)
        let uepOderAllInAnteil = Self.roundCents(input.uepOderAllInAnteilMonat)
        let resultierenderEndbetragBrutto = Self.roundCents(input.resultierenderLaufendBruttoMonat)

        let zulagen68Manuell = Self.roundCents(max(0.0, input.zulagenZuschlaege68ManuellMonat))
        let zulagen68Auto = calculateAutoParagraph68Abs2(input: input)
        let zulagen68ManuellSteuerfrei = min(zulagen68Manuell, params.paragraph68Abs1LimitMonat)
        let zulagen68SteuerfreiGesamt = Self.roundCents(zulagen68Auto + zulagen68ManuellSteuerfrei)

        let steuerfrei26 = Self.roundCents(max(0.0, input.steuerfrei26Monat))
        let steuerfrei3Und124 = Self.roundCents(max(0.0, input.steuerfrei3Und124Monat))
        let sachbezug = Self.roundCents(max(0.0, input.sachbezugMonthly))

        // L16 KZ 210 ongoing earnings excluding § 26 EStG
        let bezuegeOhne26Entgelt = Self.roundCents(
            resultierenderEndbetragBrutto + zulagen68Manuell + steuerfrei3Und124 + sachbezug
        )

        // SV base: ongoing cash (incl. § 68 allowances) + optional § 3/§ 124 (e.g. Mitarbeiterprämie 2026) + Sachbezug; § 26 is SV-free
        let svCashBase = Self.roundCents(
            resultierenderEndbetragBrutto + zulagen68Manuell + (input.steuerfrei3Und124SVPflichtig ? steuerfrei3Und124 : 0.0)
        )
        let sv = calculateSVLaufend(
            grossCash: svCashBase,
            sachbezug: sachbezug,
            bundesland: input.bundesland
        )

        let pendlerMonat = input.pendlerpauschale.monthlyAmount
        let taxBaseMonthly = max(
            0.0,
            bezuegeOhne26Entgelt - sv.total - zulagen68SteuerfreiGesamt - steuerfrei3Und124 - pendlerMonat
        )
        let taxBaseAnnual = max(0.0, Self.roundCents(taxBaseMonthly * 12.0 - params.werbungskostenpauschaleJahr))

        let (tariffTax, marginalRate) = calculateAnnualTariffTax(taxableIncome: taxBaseAnnual)
        let credits = calculateAnnualCredits(input: input)
        let annualLSt = max(0.0, tariffTax - credits)
        let monthlyLSt = Self.roundCents(annualLSt / 12.0)

        let grossCash = Self.roundCents(
            resultierenderEndbetragBrutto + zulagen68Manuell + steuerfrei3Und124 + steuerfrei26
        )
        let netto = Self.roundCents(grossCash - sv.total - monthlyLSt)

        let monthlyJ6 = Self.roundCents(2.0 * (resultierenderEndbetragBrutto + zulagen68Manuell + sachbezug))
        let lohnzettel = LohnzettelBreakdown(
            bezuegeOhne26Entgelt: bezuegeOhne26Entgelt,
            zulagenZuschlaege68: zulagen68SteuerfreiGesamt,
            steuerfrei26: steuerfrei26,
            steuerfrei3Und124: steuerfrei3Und124,
            svBeitragLaufend: sv.total,
            lstBeitragLaufend: monthlyLSt,
            bezuege67Abs1Und2: 0.0,
            jahressechstel: monthlyJ6,
            ueberhang67Abs1Und2: 0.0,
            bezuege67Abs3Bis8: 0.0,
            svBeitragSZ: 0.0,
            lstBeitragSZ: 0.0,
            endbetragNetto: netto
        )

        return MonthlyPayrollResult(
            grundgehaltBrutto: grundgehaltBrutto,
            uepOderAllInAnteil: uepOderAllInAnteil,
            resultierenderEndbetragBrutto: resultierenderEndbetragBrutto,
            zulagen68AutoAusUEP: zulagen68Auto,
            zulagen68Manuell: zulagen68Manuell,
            zulagen68SteuerfreiGesamt: zulagen68SteuerfreiGesamt,
            steuerfrei26: steuerfrei26,
            steuerfrei3Und124: steuerfrei3Und124,
            bezuegeOhne26Entgelt: bezuegeOhne26Entgelt,
            grossCash: grossCash,
            sachbezug: sachbezug,
            sv: sv,
            pendlerpauschaleMonat: pendlerMonat,
            taxBaseMonthly: Self.roundCents(taxBaseMonthly),
            taxBaseAnnual: Self.roundCents(taxBaseAnnual),
            marginalTaxRate: marginalRate,
            annualTariffTax: tariffTax,
            annualCreditsTotal: credits,
            lohnsteuer: monthlyLSt,
            netto: netto,
            lohnzettel: lohnzettel
        )
    }

    // MARK: - Sonderzahlungen (§ 67 EStG)

    /// Calculates 13th salary (UZ), 14th salary (WR), optional extra bonus (§ 67 Abs. 1, 2),
    /// and optional § 67 Abs. 3–8 EStG payments.
    public func calculateSonderzahlungen(
        input: SalaryInput,
        monthly: MonthlyPayrollResult,
        jahressechstelOverride: Double? = nil,
        sz13Override: Double? = nil,
        sz14Override: Double? = nil,
        extraBonusOverride: Double? = nil,
        bezuege67Abs3Bis8Override: Double? = nil
    ) -> SonderzahlungenSummary {
        let sz13Gross = Self.roundCents(max(0.0, sz13Override ?? input.effectiveUZBrutto))
        let sz14Gross = Self.roundCents(max(0.0, sz14Override ?? input.effectiveWRBrutto))
        let bonusGross = Self.roundCents(max(0.0, extraBonusOverride ?? input.extraBonusBrutto))
        let b67_38Brutto = Self.roundCents(max(0.0, bezuege67Abs3Bis8Override ?? input.bezuege67Abs3Bis8Jahr))

        let defaultJ6 = 2.0 * (monthly.resultierenderEndbetragBrutto + monthly.zulagen68Manuell + monthly.sachbezug)
        let jahressechstel = Self.roundCents(max(0.0, jahressechstelOverride ?? defaultJ6))

        var remainingJ6 = jahressechstel
        var remainingHBG = params.hbgSonderzahlungJahr
        var cumulativeTaxableWithinJ6 = 0.0
        var cumulativeRunningTaxBase = monthly.taxBaseAnnual

        struct RawItem {
            let label: String
            let gross: Double
            let withinJ6: Double
            let ueberhang: Double
            let sv: SVBreakdown
            let taxableWithinJ6: Double
            let taxBeguenstigtRaw: Double
            let taxUeberhang: Double
        }

        func processItem(label: String, gross: Double) -> RawItem {
            guard gross > 0.0 else {
                return RawItem(
                    label: label,
                    gross: 0.0,
                    withinJ6: 0.0,
                    ueberhang: 0.0,
                    sv: .zero,
                    taxableWithinJ6: 0.0,
                    taxBeguenstigtRaw: 0.0,
                    taxUeberhang: 0.0
                )
            }

            let withinJ6 = Self.roundCents(min(gross, remainingJ6))
            let ueberhang = Self.roundCents(max(0.0, gross - withinJ6))
            remainingJ6 = Self.roundCents(max(0.0, remainingJ6 - withinJ6))

            let (sv, nextHBG) = calculateSVSonderzahlung(
                gross: gross,
                isGeringfuegig: monthly.sv.isGeringfuegig,
                remainingAnnualHBG: remainingHBG
            )
            remainingHBG = nextHBG

            let svWithinJ6 = gross > 0.0 ? Self.roundCents(sv.total * (withinJ6 / gross)) : 0.0
            let svUeberhang = Self.roundCents(max(0.0, sv.total - svWithinJ6))

            let taxableWithinJ6 = Self.roundCents(max(0.0, withinJ6 - svWithinJ6))
            let taxableUeberhang = Self.roundCents(max(0.0, ueberhang - svUeberhang))

            let prevBase = cumulativeTaxableWithinJ6
            let nextBase = prevBase + taxableWithinJ6
            cumulativeTaxableWithinJ6 = nextBase

            let taxBeguenstigtRaw = Self.roundCents(
                max(0.0, cumulativeSZTax(upTo: nextBase, runningBase: monthly.taxBaseAnnual) -
                    cumulativeSZTax(upTo: prevBase, runningBase: monthly.taxBaseAnnual))
            )

            var taxUeberhang = 0.0
            if taxableUeberhang > 0.0 {
                let (taxBefore, _) = calculateAnnualTariffTax(taxableIncome: cumulativeRunningTaxBase)
                let (taxAfter, _) = calculateAnnualTariffTax(taxableIncome: cumulativeRunningTaxBase + taxableUeberhang)
                cumulativeRunningTaxBase += taxableUeberhang
                taxUeberhang = Self.roundCents(max(0.0, taxAfter - taxBefore))
            }

            return RawItem(
                label: label,
                gross: gross,
                withinJ6: withinJ6,
                ueberhang: ueberhang,
                sv: sv,
                taxableWithinJ6: taxableWithinJ6,
                taxBeguenstigtRaw: taxBeguenstigtRaw,
                taxUeberhang: taxUeberhang
            )
        }

        var rawItems = [
            processItem(label: "13. Gehalt (Urlaubszuschuss)", gross: sz13Gross),
            processItem(label: "14. Gehalt (Weihnachtsremuneration)", gross: sz14Gross)
        ]
        if bonusGross > 0.0 {
            rawItems.append(processItem(label: "Prämie / Bonus", gross: bonusGross))
        }

        let rawBeguenstigtSum = rawItems.reduce(0.0) { $0 + $1.taxBeguenstigtRaw }
        var adjustedBeguenstigtTaxes = rawItems.map(\.taxBeguenstigtRaw)
        var freigrenzeApplied = false
        var einschleifApplied = false

        if jahressechstel <= params.szFreigrenze {
            freigrenzeApplied = rawItems.contains { $0.gross > 0.0 }
            adjustedBeguenstigtTaxes = Array(repeating: 0.0, count: rawItems.count)
        } else if jahressechstel <= params.szEinschleifMaxJ6, rawBeguenstigtSum > 0.0 {
            let maxAllowedTax = Self.roundCents(
                max(0.0, (cumulativeTaxableWithinJ6 - params.szEinschleifSockel) * params.szEinschleifRate)
            )
            if maxAllowedTax < rawBeguenstigtSum {
                einschleifApplied = true
                let scale = maxAllowedTax / rawBeguenstigtSum
                var distributed = 0.0
                var lastNonZeroIndex: Int?
                for idx in rawItems.indices where rawItems[idx].taxBeguenstigtRaw > 0.0 {
                    lastNonZeroIndex = idx
                }
                for idx in rawItems.indices {
                    if idx == lastNonZeroIndex {
                        adjustedBeguenstigtTaxes[idx] = Self.roundCents(max(0.0, maxAllowedTax - distributed))
                    } else {
                        let part = Self.roundCents(rawItems[idx].taxBeguenstigtRaw * scale)
                        adjustedBeguenstigtTaxes[idx] = part
                        distributed += part
                    }
                }
            }
        }

        func finalize(_ idx: Int) -> SonderzahlungItemResult {
            let item = rawItems[idx]
            let lstBeguenstigt = adjustedBeguenstigtTaxes[idx]
            let lstTotal = Self.roundCents(lstBeguenstigt + item.taxUeberhang)
            let netto = Self.roundCents(item.gross - item.sv.total - lstTotal)
            return SonderzahlungItemResult(
                label: item.label,
                gross: item.gross,
                withinJahressechstel: item.withinJ6,
                sechstelueberhang: item.ueberhang,
                sv: item.sv,
                lohnsteuerBeguenstigt: lstBeguenstigt,
                lohnsteuerUeberhang: item.taxUeberhang,
                lohnsteuerTotal: lstTotal,
                netto: netto
            )
        }

        let uzResult = finalize(0)
        let wrResult = finalize(1)
        let bonusResult: SonderzahlungItemResult? = rawItems.count > 2 ? finalize(2) : nil

        let b67_38LSt = Self.roundCents(b67_38Brutto * params.paragraph67Abs3Bis8DefaultTaxRate)
        let b67_38Netto = Self.roundCents(b67_38Brutto - b67_38LSt)

        let allResults = [uzResult, wrResult] + (bonusResult.map { [$0] } ?? [])
        let totalGross = Self.roundCents(allResults.reduce(0.0) { $0 + $1.gross } + b67_38Brutto)
        let totalSV = Self.roundCents(allResults.reduce(0.0) { $0 + $1.sv.total })
        let totalLSt = Self.roundCents(allResults.reduce(0.0) { $0 + $1.lohnsteuerTotal } + b67_38LSt)
        let totalNetto = Self.roundCents(allResults.reduce(0.0) { $0 + $1.netto } + b67_38Netto)
        let totalUeberhang = Self.roundCents(allResults.reduce(0.0) { $0 + $1.sechstelueberhang })
        let hbgUsed = Self.roundCents(params.hbgSonderzahlungJahr - remainingHBG)

        return SonderzahlungenSummary(
            jahressechstel: jahressechstel,
            freigrenzeApplied: freigrenzeApplied,
            einschleifregelungApplied: einschleifApplied,
            urlaubszuschuss: uzResult,
            weihnachtsremuneration: wrResult,
            extraBonus: bonusResult,
            bezuege67Abs3Bis8Brutto: b67_38Brutto,
            bezuege67Abs3Bis8LSt: b67_38LSt,
            bezuege67Abs3Bis8Netto: b67_38Netto,
            totalGross: totalGross,
            totalSV: totalSV,
            totalLohnsteuer: totalLSt,
            totalNetto: totalNetto,
            totalSechstelueberhang: totalUeberhang,
            szHBGUsed: hbgUsed,
            szHBGLimit: params.hbgSonderzahlungJahr
        )
    }

    private func cumulativeSZTax(upTo taxableAmount: Double, runningBase: Double) -> Double {
        guard taxableAmount > params.szFreibetrag else { return 0.0 }

        var tax = 0.0
        let tier1Span = max(0.0, min(taxableAmount, params.szTier1Limit) - params.szFreibetrag)
        tax += tier1Span * params.szRateTier1

        if taxableAmount > params.szTier1Limit {
            let tier2Span = max(0.0, min(taxableAmount, params.szTier2Limit) - params.szTier1Limit)
            tax += tier2Span * params.szRateTier2
        }

        if taxableAmount > params.szTier2Limit {
            let tier3Span = max(0.0, min(taxableAmount, params.szTier3Limit) - params.szTier2Limit)
            tax += tier3Span * params.szRateTier3
        }

        if taxableAmount > params.szTier3Limit {
            let excess = taxableAmount - params.szTier3Limit
            let (baseTax, _) = calculateAnnualTariffTax(taxableIncome: runningBase)
            let (topTax, _) = calculateAnnualTariffTax(taxableIncome: runningBase + excess)
            tax += max(0.0, topTax - baseTax)
        }

        return tax
    }

    // MARK: - Annual Payroll

    public func calculateAnnualPayroll(input: SalaryInput) -> AnnualPayrollResult {
        let monthlyBreakdown = (1...12).map { calculateMonthlyPayroll(input: input.inputForMonth($0)) }
        let firstMonth = monthlyBreakdown[0]
        let hasAdjustments = !input.gehaltsanpassungen.isEmpty

        if !hasAdjustments {
            let sz = calculateSonderzahlungen(input: input, monthly: firstMonth)

            let annualGrossCash = Self.roundCents(firstMonth.grossCash * 12.0 + sz.totalGross)
            let annualSV = Self.roundCents(firstMonth.sv.total * 12.0 + sz.totalSV)
            let annualLStWithheldMonthly = Self.roundCents(firstMonth.lohnsteuer * 12.0)
            let annualLSt = Self.roundCents(annualLStWithheldMonthly + sz.totalLohnsteuer)
            let annualNetto = Self.roundCents(firstMonth.netto * 12.0 + sz.totalNetto)

            let avg12 = Self.roundCents(annualNetto / 12.0)
            let avg14 = Self.roundCents(annualNetto / 14.0)

            let bvkMonthlyBase = firstMonth.resultierenderEndbetragBrutto
                + firstMonth.zulagen68Manuell
                + (input.steuerfrei3Und124SVPflichtig ? firstMonth.steuerfrei3Und124 : 0.0)
                + firstMonth.sachbezug
            let bvkAnnualBase = bvkMonthlyBase * 12.0 + (sz.totalGross - sz.bezuege67Abs3Bis8Brutto)
            let bvkEmployer = Self.roundCents(bvkAnnualBase * params.bvkRate)

            let lohnzettelJahr = LohnzettelBreakdown(
                bezuegeOhne26Entgelt: Self.roundCents(firstMonth.bezuegeOhne26Entgelt * 12.0),
                zulagenZuschlaege68: Self.roundCents(firstMonth.zulagen68SteuerfreiGesamt * 12.0),
                steuerfrei26: Self.roundCents(firstMonth.steuerfrei26 * 12.0),
                steuerfrei3Und124: Self.roundCents(firstMonth.steuerfrei3Und124 * 12.0),
                svBeitragLaufend: Self.roundCents(firstMonth.sv.total * 12.0),
                lstBeitragLaufend: annualLStWithheldMonthly,
                bezuege67Abs1Und2: Self.roundCents(sz.totalGross - sz.bezuege67Abs3Bis8Brutto - sz.totalSechstelueberhang),
                jahressechstel: sz.jahressechstel,
                ueberhang67Abs1Und2: sz.totalSechstelueberhang,
                bezuege67Abs3Bis8: sz.bezuege67Abs3Bis8Brutto,
                svBeitragSZ: sz.totalSV,
                lstBeitragSZ: sz.totalLohnsteuer,
                endbetragNetto: annualNetto
            )

            return AnnualPayrollResult(
                params: params,
                monthly: firstMonth,
                monthlyBreakdown: monthlyBreakdown,
                hasMidYearAdjustments: false,
                sonderzahlungen: sz,
                annualGrossCash: annualGrossCash,
                annualSV: annualSV,
                annualLohnsteuer: annualLSt,
                annualLStWithheldMonthly: annualLStWithheldMonthly,
                annualLStActualTariff: annualLStWithheldMonthly,
                estimatedANVRefund: 0.0,
                annualNetto: annualNetto,
                averageMonthlyNetto12: avg12,
                averageMonthlyNetto14: avg14,
                bvkAnnualEmployer: bvkEmployer,
                lohnzettelJahr: lohnzettelJahr
            )
        }

        // Mid-year salary adjustments active: compute true annual Kontrollsechstel & ANV reconciliation
        let annualSechstelBase = monthlyBreakdown.reduce(0.0) {
            $0 + $1.resultierenderEndbetragBrutto + $1.zulagen68Manuell + $1.sachbezug
        }
        let trueJ6 = Self.roundCents(annualSechstelBase / 6.0)

        let uzGross: Double
        let wrGross: Double
        switch input.szBemessungsModus {
        case .faelligkeitsprinzip:
            let uzMonth = min(12, max(1, input.uzPayoutMonth))
            let wrMonth = min(12, max(1, input.wrPayoutMonth))
            uzGross = input.customUZBrutto ?? input.inputForMonth(uzMonth).effectiveUZBrutto
            wrGross = input.customWRBrutto ?? input.inputForMonth(wrMonth).effectiveWRBrutto
        case .mischberechnung:
            let avgUZ = Self.roundCents((1...12).reduce(0.0) { $0 + input.inputForMonth($1).effectiveUZBrutto } / 12.0)
            let avgWR = Self.roundCents((1...12).reduce(0.0) { $0 + input.inputForMonth($1).effectiveWRBrutto } / 12.0)
            uzGross = input.customUZBrutto ?? avgUZ
            wrGross = input.customWRBrutto ?? avgWR
        }

        let sumMonthlyTaxBase = monthlyBreakdown.reduce(0.0) { $0 + $1.taxBaseMonthly }
        let actualAnnualTaxBase = max(0.0, Self.roundCents(sumMonthlyTaxBase - params.werbungskostenpauschaleJahr))
        let (actualTariffTax, actualMarginalRate) = calculateAnnualTariffTax(taxableIncome: actualAnnualTaxBase)
        let annualCredits = calculateAnnualCredits(input: input)
        let annualLStActual = Self.roundCents(max(0.0, actualTariffTax - annualCredits))
        let sumMonthlyLSt = Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.lohnsteuer })
        let estimatedANVRefund = Self.roundCents(max(0.0, sumMonthlyLSt - annualLStActual))

        let lastMonth = monthlyBreakdown[11]
        let allGeringfuegig = monthlyBreakdown.allSatisfy { $0.sv.isGeringfuegig }
        let svRef = SVBreakdown(
            beitragsgrundlage: lastMonth.sv.beitragsgrundlage,
            isGeringfuegig: allGeringfuegig,
            isCappedAtHBG: lastMonth.sv.isCappedAtHBG,
            kv: lastMonth.sv.kv,
            pv: lastMonth.sv.pv,
            av: lastMonth.sv.av,
            avRate: lastMonth.sv.avRate,
            ak: lastMonth.sv.ak,
            wf: lastMonth.sv.wf,
            total: lastMonth.sv.total
        )
        let referenceMonthly = MonthlyPayrollResult(
            grundgehaltBrutto: lastMonth.grundgehaltBrutto,
            uepOderAllInAnteil: lastMonth.uepOderAllInAnteil,
            resultierenderEndbetragBrutto: lastMonth.resultierenderEndbetragBrutto,
            zulagen68AutoAusUEP: lastMonth.zulagen68AutoAusUEP,
            zulagen68Manuell: lastMonth.zulagen68Manuell,
            zulagen68SteuerfreiGesamt: lastMonth.zulagen68SteuerfreiGesamt,
            steuerfrei26: lastMonth.steuerfrei26,
            steuerfrei3Und124: lastMonth.steuerfrei3Und124,
            bezuegeOhne26Entgelt: lastMonth.bezuegeOhne26Entgelt,
            grossCash: lastMonth.grossCash,
            sachbezug: lastMonth.sachbezug,
            sv: svRef,
            pendlerpauschaleMonat: lastMonth.pendlerpauschaleMonat,
            taxBaseMonthly: lastMonth.taxBaseMonthly,
            taxBaseAnnual: actualAnnualTaxBase,
            marginalTaxRate: actualMarginalRate,
            annualTariffTax: actualTariffTax,
            annualCreditsTotal: annualCredits,
            lohnsteuer: lastMonth.lohnsteuer,
            netto: lastMonth.netto,
            lohnzettel: lastMonth.lohnzettel
        )

        let sz = calculateSonderzahlungen(
            input: input,
            monthly: referenceMonthly,
            jahressechstelOverride: trueJ6,
            sz13Override: uzGross,
            sz14Override: wrGross
        )

        let sumMonthlyGrossCash = Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.grossCash })
        let sumMonthlySV = Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.sv.total })
        let sumMonthlyNetto = Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.netto })

        let annualGrossCash = Self.roundCents(sumMonthlyGrossCash + sz.totalGross)
        let annualSV = Self.roundCents(sumMonthlySV + sz.totalSV)
        let annualLSt = Self.roundCents(sumMonthlyLSt + sz.totalLohnsteuer)
        let annualNetto = Self.roundCents(sumMonthlyNetto + sz.totalNetto)

        let avg12 = Self.roundCents(annualNetto / 12.0)
        let avg14 = Self.roundCents(annualNetto / 14.0)

        let bvkMonthlySum = monthlyBreakdown.reduce(0.0) { acc, m in
            acc + m.resultierenderEndbetragBrutto
                + m.zulagen68Manuell
                + (input.steuerfrei3Und124SVPflichtig ? m.steuerfrei3Und124 : 0.0)
                + m.sachbezug
        }
        let bvkAnnualBase = bvkMonthlySum + (sz.totalGross - sz.bezuege67Abs3Bis8Brutto)
        let bvkEmployer = Self.roundCents(bvkAnnualBase * params.bvkRate)

        let lohnzettelJahr = LohnzettelBreakdown(
            bezuegeOhne26Entgelt: Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.bezuegeOhne26Entgelt }),
            zulagenZuschlaege68: Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.zulagen68SteuerfreiGesamt }),
            steuerfrei26: Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.steuerfrei26 }),
            steuerfrei3Und124: Self.roundCents(monthlyBreakdown.reduce(0.0) { $0 + $1.steuerfrei3Und124 }),
            svBeitragLaufend: sumMonthlySV,
            lstBeitragLaufend: sumMonthlyLSt,
            bezuege67Abs1Und2: Self.roundCents(sz.totalGross - sz.bezuege67Abs3Bis8Brutto - sz.totalSechstelueberhang),
            jahressechstel: sz.jahressechstel,
            ueberhang67Abs1Und2: sz.totalSechstelueberhang,
            bezuege67Abs3Bis8: sz.bezuege67Abs3Bis8Brutto,
            svBeitragSZ: sz.totalSV,
            lstBeitragSZ: sz.totalLohnsteuer,
            endbetragNetto: annualNetto
        )

        return AnnualPayrollResult(
            params: params,
            monthly: firstMonth,
            monthlyBreakdown: monthlyBreakdown,
            hasMidYearAdjustments: true,
            sonderzahlungen: sz,
            annualGrossCash: annualGrossCash,
            annualSV: annualSV,
            annualLohnsteuer: annualLSt,
            annualLStWithheldMonthly: sumMonthlyLSt,
            annualLStActualTariff: annualLStActual,
            estimatedANVRefund: estimatedANVRefund,
            annualNetto: annualNetto,
            averageMonthlyNetto12: avg12,
            averageMonthlyNetto14: avg14,
            bvkAnnualEmployer: bvkEmployer,
            lohnzettelJahr: lohnzettelJahr
        )
    }

    // MARK: - Kündigung zum Stichtag (Endabrechnung)

    public func calculateTermination(
        salaryInput: SalaryInput,
        terminationInput: TerminationInput,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> TerminationResult {
        var fixedCal = calendar
        fixedCal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current

        let entryDay = fixedCal.startOfDay(for: terminationInput.eintrittsdatum)
        let exitDay = fixedCal.startOfDay(for: terminationInput.stichtag)
        let exitYear = fixedCal.component(.year, from: exitDay)

        let jan1 = fixedCal.date(from: DateComponents(year: exitYear, month: 1, day: 1))!
        let dec31 = fixedCal.date(from: DateComponents(year: exitYear, month: 12, day: 31))!
        let daysInYear = (fixedCal.dateComponents([.day], from: jan1, to: dec31).day ?? 364) + 1

        if exitDay < entryDay {
            return TerminationResult(
                isValidDateRange: false,
                year: exitYear,
                daysInYear: daysInYear,
                daysEmployedInYear: 0,
                aliquotFactor: 0.0,
                exitMonthWorkedDays: 0,
                exitMonthTotalDays: 30,
                exitMonthGross: 0.0,
                exitMonthSVBreakdown: .zero,
                exitMonthSV: 0.0,
                exitMonthMarginalTaxRate: 0.0,
                exitMonthLSt: 0.0,
                exitMonthNetto: 0.0,
                uzAnspruchBrutto: 0.0,
                uzClaimSV: 0.0,
                uzClaimLSt: 0.0,
                uzAnspruchNetto: 0.0,
                uzBereitsErhaltenBrutto: terminationInput.alreadyPaidUZBrutto,
                uzPaidNetto: 0.0,
                uzDifferenzBrutto: 0.0,
                wrAnspruchBrutto: 0.0,
                wrClaimSV: 0.0,
                wrClaimLSt: 0.0,
                wrAnspruchNetto: 0.0,
                wrBereitsErhaltenBrutto: terminationInput.alreadyPaidWRBrutto,
                wrPaidNetto: 0.0,
                wrDifferenzBrutto: 0.0,
                szDifferenzGesamtBrutto: 0.0,
                szClaimNettoTotal: 0.0,
                szPaidNettoTotal: 0.0,
                szClaimSVTotal: 0.0,
                szPaidSVTotal: 0.0,
                szDiffKV: 0.0,
                szDiffPV: 0.0,
                szDiffAV: 0.0,
                szDifferenzSV: 0.0,
                szClaimLStBeguenstigt: 0.0,
                szClaimLStUeberhang: 0.0,
                szPaidLStTotal: 0.0,
                szDiffLStBeguenstigt: 0.0,
                szDiffLStUeberhang: 0.0,
                szDifferenzLSt: 0.0,
                szDifferenzNetto: 0.0,
                ytdLaufendBrutto: 0.0,
                kontrollsechstel: 0.0,
                kontrollsechstelUeberhang: 0.0,
                uel: nil,
                endabrechnungBrutto: 0.0,
                endabrechnungSV: 0.0,
                endabrechnungLSt: 0.0,
                endabrechnungNetto: 0.0,
                lohnzettelEndabrechnung: .zero,
                hinweise: ["Das Austrittsdatum (Stichtag) liegt vor dem Eintrittsdatum."]
            )
        }

        let effectiveStartInYear = max(jan1, entryDay)
        let daysEmployedInYear = (fixedCal.dateComponents([.day], from: effectiveStartInYear, to: exitDay).day ?? 0) + 1

        let exitMonth = fixedCal.component(.month, from: exitDay)
        let exitMonthStart = fixedCal.date(from: DateComponents(year: exitYear, month: exitMonth, day: 1))!
        let exitMonthTotalDays = fixedCal.range(of: .day, in: .month, for: exitDay)?.count ?? 30
        let firstWorkedInExitMonth = max(exitMonthStart, entryDay)
        let exitMonthWorkedDays = (fixedCal.dateComponents([.day], from: firstWorkedInExitMonth, to: exitDay).day ?? 0) + 1
        let isFullExitMonth = (exitMonthWorkedDays == exitMonthTotalDays)
        let exitMonthFactor = isFullExitMonth ? 1.0 : (Double(exitMonthWorkedDays) / Double(exitMonthTotalDays))

        let exitMonthInput = salaryInput.inputForMonth(exitMonth)
        let fullMonthly = calculateMonthlyPayroll(input: exitMonthInput)

        let exitMonthGross: Double
        let exitMonthSVBreakdown: SVBreakdown
        let exitMonthSV: Double
        let exitMonthLSt: Double
        let exitMonthNetto: Double

        if isFullExitMonth {
            exitMonthGross = fullMonthly.grossCash
            exitMonthSVBreakdown = fullMonthly.sv
            exitMonthSV = fullMonthly.sv.total
            exitMonthLSt = fullMonthly.lohnsteuer
            exitMonthNetto = fullMonthly.netto
        } else {
            exitMonthGross = Self.roundCents(fullMonthly.grossCash * exitMonthFactor)
            let svBaseCashFull = fullMonthly.resultierenderEndbetragBrutto
                + fullMonthly.zulagen68Manuell
                + (exitMonthInput.steuerfrei3Und124SVPflichtig ? fullMonthly.steuerfrei3Und124 : 0.0)
            let proratedSVCash = Self.roundCents(svBaseCashFull * exitMonthFactor)
            let proratedSachbezug = Self.roundCents(fullMonthly.sachbezug * exitMonthFactor)
            let dailyCap = min(params.hbgLaufendMonat, params.hbgLaufendTag * Double(exitMonthWorkedDays))
            let sv = calculateSVLaufend(
                grossCash: proratedSVCash,
                sachbezug: proratedSachbezug,
                bundesland: exitMonthInput.bundesland,
                hbgCapOverride: dailyCap,
                geringfuegigOverride: fullMonthly.sv.isGeringfuegig
            )
            exitMonthSVBreakdown = sv
            exitMonthSV = sv.total
            exitMonthLSt = Self.roundCents(fullMonthly.lohnsteuer * exitMonthFactor)
            exitMonthNetto = Self.roundCents(exitMonthGross - exitMonthSV - exitMonthLSt)
        }

        let aliquotFactor: Double
        switch terminationInput.aliquotierungBasis {
        case .kalendertage:
            aliquotFactor = Double(daysEmployedInYear) / Double(daysInYear)
        case .monateZwoelftel:
            let startMonth = fixedCal.component(.month, from: effectiveStartInYear)
            var months = Double(max(0, exitMonth - startMonth))
            months += Double(exitMonthWorkedDays) / Double(exitMonthTotalDays)
            aliquotFactor = min(1.0, months / 12.0)
        }

        let losesSZ = (terminationInput.kuendigungsart == .begruendeteEntlassung && terminationInput.szVerlustBeiEntlassung)
        let uzReferenceBrutto: Double
        let wrReferenceBrutto: Double
        if salaryInput.gehaltsanpassungen.isEmpty || salaryInput.szBemessungsModus == .faelligkeitsprinzip {
            uzReferenceBrutto = exitMonthInput.effectiveUZBrutto
            wrReferenceBrutto = exitMonthInput.effectiveWRBrutto
        } else {
            let weighted = computeWeightedSZReference(
                salaryInput: salaryInput,
                startInYear: effectiveStartInYear,
                exitDay: exitDay,
                calendar: fixedCal
            )
            uzReferenceBrutto = salaryInput.customUZBrutto ?? weighted.uz
            wrReferenceBrutto = salaryInput.customWRBrutto ?? weighted.wr
        }

        let uzAnspruch = losesSZ ? 0.0 : Self.roundCents(uzReferenceBrutto * aliquotFactor)
        let wrAnspruch = losesSZ ? 0.0 : Self.roundCents(wrReferenceBrutto * aliquotFactor)

        let paidUZ = Self.roundCents(max(0.0, terminationInput.alreadyPaidUZBrutto))
        let paidWR = Self.roundCents(max(0.0, terminationInput.alreadyPaidWRBrutto))

        let uzDiff = Self.roundCents(uzAnspruch - paidUZ)
        let wrDiff = Self.roundCents(wrAnspruch - paidWR)
        let szDiffBrutto = Self.roundCents(uzDiff + wrDiff)

        let ytdLaufendBrutto = Self.roundCents(
            computeYTDLaufendGross(
                salaryInput: salaryInput,
                startInYear: effectiveStartInYear,
                exitDay: exitDay,
                calendar: fixedCal
            )
        )
        let kontrollsechstel = Self.roundCents(ytdLaufendBrutto / 6.0)

        let claimSZSummary = calculateSonderzahlungen(
            input: exitMonthInput,
            monthly: fullMonthly,
            jahressechstelOverride: kontrollsechstel,
            sz13Override: uzAnspruch,
            sz14Override: wrAnspruch,
            extraBonusOverride: 0.0,
            bezuege67Abs3Bis8Override: 0.0
        )
        let paidSZSummary = calculateSonderzahlungen(
            input: exitMonthInput,
            monthly: fullMonthly,
            jahressechstelOverride: kontrollsechstel,
            sz13Override: paidUZ,
            sz14Override: paidWR,
            extraBonusOverride: 0.0,
            bezuege67Abs3Bis8Override: 0.0
        )

        let szDiffSV = Self.roundCents(claimSZSummary.totalSV - paidSZSummary.totalSV)
        let szDiffLSt = Self.roundCents(claimSZSummary.totalLohnsteuer - paidSZSummary.totalLohnsteuer)
        let szDiffNetto = Self.roundCents(szDiffBrutto - szDiffSV - szDiffLSt)
        let kontrollsechstelUeberhang = claimSZSummary.totalSechstelueberhang

        let szClaimKV = claimSZSummary.urlaubszuschuss.sv.kv + claimSZSummary.weihnachtsremuneration.sv.kv
        let szClaimPV = claimSZSummary.urlaubszuschuss.sv.pv + claimSZSummary.weihnachtsremuneration.sv.pv
        let szClaimAV = claimSZSummary.urlaubszuschuss.sv.av + claimSZSummary.weihnachtsremuneration.sv.av
        let szPaidKV = paidSZSummary.urlaubszuschuss.sv.kv + paidSZSummary.weihnachtsremuneration.sv.kv
        let szPaidPV = paidSZSummary.urlaubszuschuss.sv.pv + paidSZSummary.weihnachtsremuneration.sv.pv
        let szPaidAV = paidSZSummary.urlaubszuschuss.sv.av + paidSZSummary.weihnachtsremuneration.sv.av
        let szDiffKV = Self.roundCents(szClaimKV - szPaidKV)
        let szDiffPV = Self.roundCents(szClaimPV - szPaidPV)
        let szDiffAV = Self.roundCents(szClaimAV - szPaidAV)

        let szClaimLStBeg = Self.roundCents(claimSZSummary.urlaubszuschuss.lohnsteuerBeguenstigt + claimSZSummary.weihnachtsremuneration.lohnsteuerBeguenstigt)
        let szClaimLStUeb = Self.roundCents(claimSZSummary.urlaubszuschuss.lohnsteuerUeberhang + claimSZSummary.weihnachtsremuneration.lohnsteuerUeberhang)
        let szPaidLStBeg = Self.roundCents(paidSZSummary.urlaubszuschuss.lohnsteuerBeguenstigt + paidSZSummary.weihnachtsremuneration.lohnsteuerBeguenstigt)
        let szPaidLStUeb = Self.roundCents(paidSZSummary.urlaubszuschuss.lohnsteuerUeberhang + paidSZSummary.weihnachtsremuneration.lohnsteuerUeberhang)
        let szDiffLStBeg = Self.roundCents(szClaimLStBeg - szPaidLStBeg)
        let szDiffLStUeb = Self.roundCents(szClaimLStUeb - szPaidLStUeb)

        var uelResult: UrlaubsersatzleistungResult?
        if terminationInput.includeUrlaubsersatzleistung {
            let vacStart = vacationYearStart(
                eintrittsdatum: entryDay,
                stichtag: exitDay,
                modus: terminationInput.urlaubsjahrModus,
                calendar: fixedCal
            )
            let vacYearEnd = fixedCal.date(byAdding: DateComponents(year: 1, day: -1), to: vacStart)!
            let daysInVacYear = (fixedCal.dateComponents([.day], from: vacStart, to: vacYearEnd).day ?? 364) + 1
            let workedDaysInVacYear = max(0, (fixedCal.dateComponents([.day], from: vacStart, to: exitDay).day ?? 0) + 1)

            let annualVacationDays = terminationInput.urlaubsmodell.annualDays
            let aliquoteTage = Self.roundCents(annualVacationDays * Double(workedDaysInVacYear) / Double(daysInVacYear))
            let consumed = max(0.0, terminationInput.konsumierteUrlaubstage)
            let offeneTageLaufend = Self.roundCents(max(0.0, aliquoteTage - consumed))
            let alturlaub = Self.roundCents(max(0.0, terminationInput.alturlaubTage))
            let gesamtOffeneTage = Self.roundCents(offeneTageLaufend + alturlaub)

            let divisor = terminationInput.urlaubsmodell.divisor
            let laufendTagessatz = fullMonthly.resultierenderEndbetragBrutto / divisor
            let szTagessatz = ((exitMonthInput.effectiveUZBrutto + exitMonthInput.effectiveWRBrutto) / 12.0) / divisor

            let uelLaufendBrutto = Self.roundCents(gesamtOffeneTage * laufendTagessatz)
            let uelSZBrutto = Self.roundCents(gesamtOffeneTage * szTagessatz)
            let uelTotalBrutto = Self.roundCents(uelLaufendBrutto + uelSZBrutto)

            let svExtensionDays = gesamtOffeneTage > 0.0
                ? max(1, Int((gesamtOffeneTage * terminationInput.urlaubsmodell.svExtensionMultiplier).rounded(.down)))
                : 0
            let svEndeDatum = fixedCal.date(byAdding: .day, value: svExtensionDays, to: exitDay) ?? exitDay

            var uelSVLaufend = 0.0
            var uelSVSZ = 0.0
            var uelSV = 0.0
            var uelLStLaufend = 0.0
            var uelLStSZBeg = 0.0
            var uelLStSZUeb = 0.0
            var uelLSt = 0.0

            if uelTotalBrutto > 0.0 {
                let laufendHBGCap = params.hbgLaufendTag * Double(max(1, svExtensionDays))
                let svLaufend = calculateSVLaufend(
                    grossCash: uelLaufendBrutto,
                    sachbezug: 0.0,
                    bundesland: salaryInput.bundesland,
                    hbgCapOverride: laufendHBGCap,
                    geringfuegigOverride: fullMonthly.sv.isGeringfuegig
                )

                let remainingSZHBG = max(0.0, params.hbgSonderzahlungJahr - claimSZSummary.szHBGUsed)
                let (svSZ, _) = calculateSVSonderzahlung(
                    gross: uelSZBrutto,
                    isGeringfuegig: fullMonthly.sv.isGeringfuegig,
                    remainingAnnualHBG: remainingSZHBG
                )
                uelSVLaufend = svLaufend.total
                uelSVSZ = svSZ.total
                uelSV = Self.roundCents(uelSVLaufend + uelSVSZ)

                let taxableUELLaufend = max(0.0, uelLaufendBrutto - svLaufend.total)
                let (taxBefore, _) = calculateAnnualTariffTax(taxableIncome: fullMonthly.taxBaseAnnual)
                let (taxAfter, _) = calculateAnnualTariffTax(taxableIncome: fullMonthly.taxBaseAnnual + taxableUELLaufend)
                uelLStLaufend = Self.roundCents(max(0.0, taxAfter - taxBefore))

                let taxableUELSZ = max(0.0, uelSZBrutto - svSZ.total)
                let remainingJ6ForUEL = max(0.0, kontrollsechstel - (uzAnspruch + wrAnspruch))
                let withinJ6SZ = min(uelSZBrutto, remainingJ6ForUEL)
                let ratioWithin = uelSZBrutto > 0.0 ? (withinJ6SZ / uelSZBrutto) : 0.0
                uelLStSZBeg = Self.roundCents(taxableUELSZ * ratioWithin * params.szRateTier1)
                let ueberhangUELSZ = taxableUELSZ * (1.0 - ratioWithin)
                let (taxBeforeU, _) = calculateAnnualTariffTax(taxableIncome: fullMonthly.taxBaseAnnual + taxableUELLaufend)
                let (taxAfterU, _) = calculateAnnualTariffTax(taxableIncome: fullMonthly.taxBaseAnnual + taxableUELLaufend + ueberhangUELSZ)
                uelLStSZUeb = Self.roundCents(max(0.0, taxAfterU - taxBeforeU))

                uelLSt = Self.roundCents(uelLStLaufend + uelLStSZBeg + uelLStSZUeb)
            }

            let uelNetto = Self.roundCents(uelTotalBrutto - uelSV - uelLSt)
            uelResult = UrlaubsersatzleistungResult(
                aliquoteTageLaufendesJahr: aliquoteTage,
                offeneTageLaufendesJahr: offeneTageLaufend,
                alturlaubTage: alturlaub,
                gesamtOffeneTage: gesamtOffeneTage,
                laufendBrutto: uelLaufendBrutto,
                szAnteilBrutto: uelSZBrutto,
                totalBrutto: uelTotalBrutto,
                svLaufend: uelSVLaufend,
                svSZ: uelSVSZ,
                svTotal: uelSV,
                lstLaufend: uelLStLaufend,
                lstSZBeguenstigt: uelLStSZBeg,
                lstSZUeberhang: uelLStSZUeb,
                lohnsteuerTotal: uelLSt,
                nettoTotal: uelNetto,
                svVerlaengerungKalendertage: svExtensionDays,
                svEndeDatum: svEndeDatum
            )
        }

        let uelBrutto = uelResult?.totalBrutto ?? 0.0
        let uelSV = uelResult?.svTotal ?? 0.0
        let uelLSt = uelResult?.lohnsteuerTotal ?? 0.0
        let uelNetto = uelResult?.nettoTotal ?? 0.0

        let endBrutto = Self.roundCents(exitMonthGross + szDiffBrutto + uelBrutto)
        let endSV = Self.roundCents(exitMonthSV + szDiffSV + uelSV)
        let endLSt = Self.roundCents(exitMonthLSt + szDiffLSt + uelLSt)
        let endNetto = Self.roundCents(exitMonthNetto + szDiffNetto + uelNetto)

        let bezuege67Abs1Und2End = szDiffBrutto >= 0.0
            ? Self.roundCents(max(0.0, szDiffBrutto - kontrollsechstelUeberhang))
            : szDiffBrutto

        let lohnzettelEndabrechnung = LohnzettelBreakdown(
            bezuegeOhne26Entgelt: Self.roundCents(fullMonthly.bezuegeOhne26Entgelt * exitMonthFactor),
            zulagenZuschlaege68: Self.roundCents(fullMonthly.zulagen68SteuerfreiGesamt * exitMonthFactor),
            steuerfrei26: Self.roundCents(fullMonthly.steuerfrei26 * exitMonthFactor),
            steuerfrei3Und124: Self.roundCents(fullMonthly.steuerfrei3Und124 * exitMonthFactor),
            svBeitragLaufend: exitMonthSV,
            lstBeitragLaufend: exitMonthLSt,
            bezuege67Abs1Und2: bezuege67Abs1Und2End,
            jahressechstel: kontrollsechstel,
            ueberhang67Abs1Und2: kontrollsechstelUeberhang,
            bezuege67Abs3Bis8: uelBrutto,
            svBeitragSZ: Self.roundCents(szDiffSV + uelSV),
            lstBeitragSZ: Self.roundCents(szDiffLSt + uelLSt),
            endbetragNetto: endNetto
        )

        var hinweise: [String] = [terminationInput.kuendigungsart.hinweisText]
        if !salaryInput.gehaltsanpassungen.isEmpty {
            hinweise.append("Unterjährige Gehaltsanpassungen wurden bei Austrittsmonat, YTD-Kontrollsechstel und anteiligen Sonderzahlungen (\(salaryInput.szBemessungsModus.displayName)) berücksichtigt.")
        }
        if szDiffBrutto < 0.0 {
            hinweise.append("Achtung Rückverrechnung: Es wurden bereits mehr Sonderzahlungen ausbezahlt, als bis zum Stichtag aliquot zustehen. Je nach Kollektivvertrag kann eine Rückforderung (insb. bei Dienstgeberkündigung) ausgeschlossen sein.")
        }
        if kontrollsechstelUeberhang > 0.0 {
            hinweise.append("Kontrollsechstel-Überhang: Durch die unterjährige Beendigung übersteigen die zustehenden Sonderzahlungen 1/6 der Jahresbezüge (§ 77 Abs. 4a EStG) – der Überhang wird zum Tarif nachversteuert (entfällt ggf. bei anschließendem Jobwechsel).")
        }
        if let uel = uelResult, uel.svVerlaengerungKalendertage > 0 {
            hinweise.append("Sozialversicherungs-Verlängerung: Die Urlaubsersatzleistung verlängert die Pflichtversicherung um \(uel.svVerlaengerungKalendertage) Kalendertage (wichtig für Arbeitslosengeld / nahtlose Versicherung).")
        }

        return TerminationResult(
            isValidDateRange: true,
            year: exitYear,
            daysInYear: daysInYear,
            daysEmployedInYear: daysEmployedInYear,
            aliquotFactor: aliquotFactor,
            exitMonthWorkedDays: exitMonthWorkedDays,
            exitMonthTotalDays: exitMonthTotalDays,
            exitMonthGross: exitMonthGross,
            exitMonthSVBreakdown: exitMonthSVBreakdown,
            exitMonthSV: exitMonthSV,
            exitMonthMarginalTaxRate: fullMonthly.marginalTaxRate,
            exitMonthLSt: exitMonthLSt,
            exitMonthNetto: exitMonthNetto,
            uzAnspruchBrutto: uzAnspruch,
            uzClaimSV: claimSZSummary.urlaubszuschuss.sv.total,
            uzClaimLSt: claimSZSummary.urlaubszuschuss.lohnsteuerTotal,
            uzAnspruchNetto: claimSZSummary.urlaubszuschuss.netto,
            uzBereitsErhaltenBrutto: paidUZ,
            uzPaidNetto: paidSZSummary.urlaubszuschuss.netto,
            uzDifferenzBrutto: uzDiff,
            wrAnspruchBrutto: wrAnspruch,
            wrClaimSV: claimSZSummary.weihnachtsremuneration.sv.total,
            wrClaimLSt: claimSZSummary.weihnachtsremuneration.lohnsteuerTotal,
            wrAnspruchNetto: claimSZSummary.weihnachtsremuneration.netto,
            wrBereitsErhaltenBrutto: paidWR,
            wrPaidNetto: paidSZSummary.weihnachtsremuneration.netto,
            wrDifferenzBrutto: wrDiff,
            szDifferenzGesamtBrutto: szDiffBrutto,
            szClaimNettoTotal: claimSZSummary.totalNetto,
            szPaidNettoTotal: paidSZSummary.totalNetto,
            szClaimSVTotal: claimSZSummary.totalSV,
            szPaidSVTotal: paidSZSummary.totalSV,
            szDiffKV: szDiffKV,
            szDiffPV: szDiffPV,
            szDiffAV: szDiffAV,
            szDifferenzSV: szDiffSV,
            szClaimLStBeguenstigt: szClaimLStBeg,
            szClaimLStUeberhang: szClaimLStUeb,
            szPaidLStTotal: paidSZSummary.totalLohnsteuer,
            szDiffLStBeguenstigt: szDiffLStBeg,
            szDiffLStUeberhang: szDiffLStUeb,
            szDifferenzLSt: szDiffLSt,
            szDifferenzNetto: szDiffNetto,
            ytdLaufendBrutto: ytdLaufendBrutto,
            kontrollsechstel: kontrollsechstel,
            kontrollsechstelUeberhang: kontrollsechstelUeberhang,
            uel: uelResult,
            endabrechnungBrutto: endBrutto,
            endabrechnungSV: endSV,
            endabrechnungLSt: endLSt,
            endabrechnungNetto: endNetto,
            lohnzettelEndabrechnung: lohnzettelEndabrechnung,
            hinweise: hinweise
        )
    }

    private func computeYTDLaufendGross(
        salaryInput: SalaryInput,
        startInYear: Date,
        exitDay: Date,
        calendar: Calendar
    ) -> Double {
        let startMonth = calendar.component(.month, from: startInYear)
        let exitMonth = calendar.component(.month, from: exitDay)
        let year = calendar.component(.year, from: exitDay)

        var total = 0.0
        for month in startMonth...exitMonth {
            let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
            let totalDays = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
            let monthEnd = calendar.date(from: DateComponents(year: year, month: month, day: totalDays))!
            let effectiveFrom = max(monthStart, startInYear)
            let effectiveTo = min(monthEnd, exitDay)
            if effectiveTo >= effectiveFrom {
                let mMonthly = calculateMonthlyPayroll(input: salaryInput.inputForMonth(month))
                let sechstelBasis = mMonthly.resultierenderEndbetragBrutto + mMonthly.zulagen68Manuell + mMonthly.sachbezug
                let worked = (calendar.dateComponents([.day], from: effectiveFrom, to: effectiveTo).day ?? 0) + 1
                if worked == totalDays {
                    total += sechstelBasis
                } else {
                    total += sechstelBasis * (Double(worked) / Double(totalDays))
                }
            }
        }
        return total
    }

    private func computeWeightedSZReference(
        salaryInput: SalaryInput,
        startInYear: Date,
        exitDay: Date,
        calendar: Calendar
    ) -> (uz: Double, wr: Double) {
        let startMonth = calendar.component(.month, from: startInYear)
        let exitMonth = calendar.component(.month, from: exitDay)
        let year = calendar.component(.year, from: exitDay)

        var totalDays = 0
        var weightedUZ = 0.0
        var weightedWR = 0.0

        for month in startMonth...exitMonth {
            let monthStart = calendar.date(from: DateComponents(year: year, month: month, day: 1))!
            let daysInMonth = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
            let monthEnd = calendar.date(from: DateComponents(year: year, month: month, day: daysInMonth))!
            let effectiveFrom = max(monthStart, startInYear)
            let effectiveTo = min(monthEnd, exitDay)
            if effectiveTo >= effectiveFrom {
                let worked = (calendar.dateComponents([.day], from: effectiveFrom, to: effectiveTo).day ?? 0) + 1
                let mInput = salaryInput.inputForMonth(month)
                totalDays += worked
                weightedUZ += mInput.effectiveUZBrutto * Double(worked)
                weightedWR += mInput.effectiveWRBrutto * Double(worked)
            }
        }
        guard totalDays > 0 else {
            return (salaryInput.effectiveUZBrutto, salaryInput.effectiveWRBrutto)
        }
        return (weightedUZ / Double(totalDays), weightedWR / Double(totalDays))
    }

    private func vacationYearStart(
        eintrittsdatum: Date,
        stichtag: Date,
        modus: UrlaubsjahrModus,
        calendar: Calendar
    ) -> Date {
        let exitYear = calendar.component(.year, from: stichtag)
        switch modus {
        case .kalenderjahr:
            let jan1 = calendar.date(from: DateComponents(year: exitYear, month: 1, day: 1))!
            return max(eintrittsdatum, jan1)
        case .eintrittsdatum:
            let entryMonth = calendar.component(.month, from: eintrittsdatum)
            let entryDay = calendar.component(.day, from: eintrittsdatum)
            let candidateThisYear = calendar.date(from: DateComponents(year: exitYear, month: entryMonth, day: entryDay))
                ?? calendar.date(from: DateComponents(year: exitYear, month: entryMonth, day: 28))!
            if candidateThisYear <= stichtag {
                return max(eintrittsdatum, candidateThisYear)
            } else {
                let prevYear = exitYear - 1
                let candidatePrevYear = calendar.date(from: DateComponents(year: prevYear, month: entryMonth, day: entryDay))
                    ?? calendar.date(from: DateComponents(year: prevYear, month: entryMonth, day: 28))!
                return max(eintrittsdatum, candidatePrevYear)
            }
        }
    }

    // MARK: - Monats-Gehaltszettel (inkl. Austrittsdatum & Jahressummen)

    public func calculateMonthlyPayslip(
        salaryInput: SalaryInput,
        terminationInput: TerminationInput,
        year: Int,
        month: Int,
        considerTermination: Bool,
        calendar: Calendar = Calendar(identifier: .gregorian)
    ) -> MonthlyPayslipResult {
        var fixedCal = calendar
        fixedCal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current

        let clampedMonth = min(12, max(1, month))
        let entryDay = fixedCal.startOfDay(for: terminationInput.eintrittsdatum)
        let exitDay = fixedCal.startOfDay(for: terminationInput.stichtag)
        let exitYear = fixedCal.component(.year, from: exitDay)
        let exitMonth = fixedCal.component(.month, from: exitDay)
        let entryYear = fixedCal.component(.year, from: entryDay)
        let entryMonth = fixedCal.component(.month, from: entryDay)

        let terminationApplies = considerTermination && (exitYear == year) && (exitDay >= entryDay)

        if terminationApplies && clampedMonth > exitMonth {
            let exitPayslip = calculateMonthlyPayslip(
                salaryInput: salaryInput,
                terminationInput: terminationInput,
                year: year,
                month: exitMonth,
                considerTermination: true,
                calendar: fixedCal
            )
            let monthStart = fixedCal.date(from: DateComponents(year: year, month: clampedMonth, day: 1))!
            let totalDays = fixedCal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
            return MonthlyPayslipResult(
                year: year,
                month: clampedMonth,
                isAfterTermination: true,
                isTerminationMonth: false,
                terminationDate: exitDay,
                workedDaysInMonth: 0,
                totalDaysInMonth: totalDays,
                gehaltBrutto: 0.0,
                uestPauschaleGrundlohn: 0.0,
                uestPauschaleZuschlagFrei: 0.0,
                uestPauschaleZuschlagPflichtig: 0.0,
                allInUeberzahlung: 0.0,
                zulagen68Manuell: 0.0,
                steuerfrei26: 0.0,
                steuerfrei3Und124: 0.0,
                urlaubszuschuss: 0.0,
                weihnachtsremuneration: 0.0,
                extraBonus: 0.0,
                urlaubsersatzleistung: 0.0,
                summeBrutto: 0.0,
                svBeitragLaufend: 0.0,
                svBeitragSZ: 0.0,
                svBeitragSZVormonate: 0.0,
                lstBeitragLaufend: 0.0,
                lstBeitragSZ: 0.0,
                lstBeitragSZVormonate: 0.0,
                summeGesetzlicheAbzuege: 0.0,
                summeNetto: 0.0,
                bvBeitragMonat: 0.0,
                bvBeitragVormonate: Self.roundCents(exitPayslip.bvBeitragVormonate + exitPayslip.bvBeitragMonat),
                aliquoterResturlaubTage: 0.0,
                jahressummen: exitPayslip.jahressummen
            )
        }

        let annual = calculateAnnualPayroll(input: salaryInput)
        let sz = annual.sonderzahlungen

        func splitCompensation(
            mRes: MonthlyPayrollResult,
            modell: Gehaltsmodell,
            factor: Double
        ) -> (gehalt: Double, uepGrdl: Double, uepZSFrei: Double, uepZSPfl: Double, allInUeberz: Double) {
            let targetTotal = Self.roundCents(mRes.resultierenderEndbetragBrutto * factor)
            let gehalt = Self.roundCents(mRes.grundgehaltBrutto * factor)
            switch modell {
            case .normal:
                return (targetTotal, 0.0, 0.0, 0.0, 0.0)
            case .ueberstundenpauschale:
                let uestTotal = Self.roundCents(max(0.0, targetTotal - gehalt))
                let uepGrdl = Self.roundCents(uestTotal * (2.0 / 3.0))
                let zuschlagTotal = Self.roundCents(uestTotal - uepGrdl)
                let uepZSFrei = min(zuschlagTotal, Self.roundCents(mRes.zulagen68AutoAusUEP * factor))
                let uepZSPfl = Self.roundCents(max(0.0, zuschlagTotal - uepZSFrei))
                return (gehalt, uepGrdl, uepZSFrei, uepZSPfl, 0.0)
            case .allIn:
                let allInUeberz = Self.roundCents(max(0.0, targetTotal - gehalt))
                return (gehalt, 0.0, 0.0, 0.0, allInUeberz)
            }
        }

        func computeRemainingVacation(asOf date: Date) -> Double {
            if date < entryDay { return 0.0 }
            let vacStart = vacationYearStart(
                eintrittsdatum: entryDay,
                stichtag: date,
                modus: terminationInput.urlaubsjahrModus,
                calendar: fixedCal
            )
            let vacYearEnd = fixedCal.date(byAdding: DateComponents(year: 1, day: -1), to: vacStart)!
            let daysInVacYear = (fixedCal.dateComponents([.day], from: vacStart, to: vacYearEnd).day ?? 364) + 1
            let workedDaysInVacYear = max(0, (fixedCal.dateComponents([.day], from: vacStart, to: date).day ?? 0) + 1)
            let aliquoteTage = Self.roundCents(terminationInput.urlaubsmodell.annualDays * Double(workedDaysInVacYear) / Double(daysInVacYear))
            let offeneLaufend = max(0.0, aliquoteTage - max(0.0, terminationInput.konsumierteUrlaubstage))
            return Self.roundCents(offeneLaufend + max(0.0, terminationInput.alturlaubTage))
        }

        func ongoingBVBase(mRes: MonthlyPayrollResult, mInput: SalaryInput, factor: Double) -> Double {
            (mRes.resultierenderEndbetragBrutto
                + mRes.zulagen68Manuell
                + (mInput.steuerfrei3Und124SVPflichtig ? mRes.steuerfrei3Und124 : 0.0)
                + mRes.sachbezug) * factor
        }

        let startActiveMonth = (entryYear == year) ? entryMonth : 1
        let isTerminationMonth = terminationApplies && (clampedMonth == exitMonth)

        if isTerminationMonth {
            let term = calculateTermination(salaryInput: salaryInput, terminationInput: terminationInput, calendar: fixedCal)
            let exitInput = salaryInput.inputForMonth(exitMonth)
            let exitFullMonthly = calculateMonthlyPayroll(input: exitInput)
            let factor = (term.exitMonthWorkedDays == term.exitMonthTotalDays)
                ? 1.0
                : (Double(term.exitMonthWorkedDays) / Double(term.exitMonthTotalDays))

            var (gehalt, uepGrdl, uepZSFrei, uepZSPfl, allInUeberz) = splitCompensation(
                mRes: exitFullMonthly,
                modell: exitInput.gehaltsmodell,
                factor: factor
            )
            let zul68Man = Self.roundCents(exitFullMonthly.zulagen68Manuell * factor)
            let sf26 = Self.roundCents(exitFullMonthly.steuerfrei26 * factor)
            let sf3_124 = Self.roundCents(exitFullMonthly.steuerfrei3Und124 * factor)

            // Ensure partial-month ongoing lines sum identically to term.exitMonthGross
            let ongoingLinesSum = Self.roundCents(
                gehalt + uepGrdl + uepZSFrei + uepZSPfl + allInUeberz + zul68Man + sf26 + sf3_124
            )
            let centDiff = Self.roundCents(term.exitMonthGross - ongoingLinesSum)
            if abs(centDiff) > 0.0 && abs(centDiff) <= 0.05 {
                gehalt = Self.roundCents(gehalt + centDiff)
            }

            let uz = term.uzDifferenzBrutto
            let wr = term.wrDifferenzBrutto
            let uel = term.uel?.totalBrutto ?? 0.0
            let summeBrutto = term.endabrechnungBrutto

            let svSZ: Double
            let svSZVormonate: Double
            let lstSZ: Double
            let lstSZVormonate: Double
            if term.szPaidSVTotal > 0.0 || term.szPaidLStTotal > 0.0 {
                svSZ = Self.roundCents(term.szClaimSVTotal + (term.uel?.svTotal ?? 0.0))
                svSZVormonate = Self.roundCents(-term.szPaidSVTotal)
                lstSZ = Self.roundCents(term.szClaimLStBeguenstigt + term.szClaimLStUeberhang + (term.uel?.lohnsteuerTotal ?? 0.0))
                lstSZVormonate = Self.roundCents(-term.szPaidLStTotal)
            } else {
                svSZ = Self.roundCents(term.szDifferenzSV + (term.uel?.svTotal ?? 0.0))
                svSZVormonate = 0.0
                lstSZ = Self.roundCents(term.szDifferenzLSt + (term.uel?.lohnsteuerTotal ?? 0.0))
                lstSZVormonate = 0.0
            }

            let summeAbzuege = Self.roundCents(
                term.exitMonthSV + svSZ + svSZVormonate + term.exitMonthLSt + lstSZ + lstSZVormonate
            )
            let summeNetto = Self.roundCents(summeBrutto - summeAbzuege)

            // Prior months BV (1 ..< exitMonth)
            var bvVormonateBase = 0.0
            if startActiveMonth < exitMonth {
                for m in startActiveMonth..<exitMonth {
                    let mInput = salaryInput.inputForMonth(m)
                    let mRes = annual.monthlyBreakdown[m - 1]
                    bvVormonateBase += ongoingBVBase(mRes: mRes, mInput: mInput, factor: 1.0)
                }
            }
            bvVormonateBase += term.uzBereitsErhaltenBrutto + term.wrBereitsErhaltenBrutto
            let bvVormonate = Self.roundCents(bvVormonateBase * params.bvkRate)

            let bvMonatBase = ongoingBVBase(mRes: exitFullMonthly, mInput: exitInput, factor: factor)
                + term.szDifferenzGesamtBrutto
                + uel
            let bvMonat = Self.roundCents(max(0.0, bvMonatBase) * params.bvkRate)

            let resturlaub = term.uel?.gesamtOffeneTage ?? computeRemainingVacation(asOf: exitDay)

            // YTD L16 Jahressummen up to exitDay
            var ytdBezuegeOhne26 = 0.0
            var ytdZul68 = 0.0
            var ytdSF26 = 0.0
            var ytdSF3_124 = 0.0
            var ytdSVLfd = 0.0
            var ytdLStLfd = 0.0
            var ytdSachbezug = 0.0
            if startActiveMonth <= exitMonth {
                for m in startActiveMonth...exitMonth {
                    if m == exitMonth {
                        ytdBezuegeOhne26 += Self.roundCents(exitFullMonthly.bezuegeOhne26Entgelt * factor)
                        ytdZul68 += Self.roundCents(exitFullMonthly.zulagen68SteuerfreiGesamt * factor)
                        ytdSF26 += sf26
                        ytdSF3_124 += sf3_124
                        ytdSVLfd += term.exitMonthSV
                        ytdLStLfd += term.exitMonthLSt
                        ytdSachbezug += Self.roundCents(exitFullMonthly.sachbezug * factor)
                    } else {
                        let mRes = annual.monthlyBreakdown[m - 1]
                        ytdBezuegeOhne26 += mRes.bezuegeOhne26Entgelt
                        ytdZul68 += mRes.zulagen68SteuerfreiGesamt
                        ytdSF26 += mRes.steuerfrei26
                        ytdSF3_124 += mRes.steuerfrei3Und124
                        ytdSVLfd += mRes.sv.total
                        ytdLStLfd += mRes.lohnsteuer
                        ytdSachbezug += mRes.sachbezug
                    }
                }
            }

            let ytdSZ67_12 = Self.roundCents(max(0.0, term.uzAnspruchBrutto + term.wrAnspruchBrutto - term.kontrollsechstelUeberhang))
            let ytdSVSZ = Self.roundCents(term.szClaimSVTotal + (term.uel?.svTotal ?? 0.0))
            let ytdLStSZ = Self.roundCents(term.szClaimLStBeguenstigt + term.szClaimLStUeberhang + (term.uel?.lohnsteuerTotal ?? 0.0))
            let ytdNetto = Self.roundCents(
                (ytdBezuegeOhne26 + ytdSF26 - ytdSachbezug)
                - ytdSVLfd - ytdLStLfd
                + term.uzAnspruchBrutto + term.wrAnspruchBrutto + uel
                - ytdSVSZ - ytdLStSZ
            )

            let jahressummen = LohnzettelBreakdown(
                bezuegeOhne26Entgelt: Self.roundCents(ytdBezuegeOhne26),
                zulagenZuschlaege68: Self.roundCents(ytdZul68),
                steuerfrei26: Self.roundCents(ytdSF26),
                steuerfrei3Und124: Self.roundCents(ytdSF3_124),
                svBeitragLaufend: Self.roundCents(ytdSVLfd),
                lstBeitragLaufend: Self.roundCents(ytdLStLfd),
                bezuege67Abs1Und2: ytdSZ67_12,
                jahressechstel: term.kontrollsechstel,
                ueberhang67Abs1Und2: term.kontrollsechstelUeberhang,
                bezuege67Abs3Bis8: uel,
                svBeitragSZ: ytdSVSZ,
                lstBeitragSZ: ytdLStSZ,
                endbetragNetto: ytdNetto
            )

            return MonthlyPayslipResult(
                year: year,
                month: clampedMonth,
                isAfterTermination: false,
                isTerminationMonth: true,
                terminationDate: exitDay,
                workedDaysInMonth: term.exitMonthWorkedDays,
                totalDaysInMonth: term.exitMonthTotalDays,
                gehaltBrutto: gehalt,
                uestPauschaleGrundlohn: uepGrdl,
                uestPauschaleZuschlagFrei: uepZSFrei,
                uestPauschaleZuschlagPflichtig: uepZSPfl,
                allInUeberzahlung: allInUeberz,
                zulagen68Manuell: zul68Man,
                steuerfrei26: sf26,
                steuerfrei3Und124: sf3_124,
                urlaubszuschuss: uz,
                weihnachtsremuneration: wr,
                extraBonus: 0.0,
                urlaubsersatzleistung: uel,
                summeBrutto: summeBrutto,
                svBeitragLaufend: term.exitMonthSV,
                svBeitragSZ: svSZ,
                svBeitragSZVormonate: svSZVormonate,
                lstBeitragLaufend: term.exitMonthLSt,
                lstBeitragSZ: lstSZ,
                lstBeitragSZVormonate: lstSZVormonate,
                summeGesetzlicheAbzuege: summeAbzuege,
                summeNetto: summeNetto,
                bvBeitragMonat: bvMonat,
                bvBeitragVormonate: bvVormonate,
                aliquoterResturlaubTage: resturlaub,
                jahressummen: jahressummen
            )
        }

        // Regular (non-termination) month
        let monthStart = fixedCal.date(from: DateComponents(year: year, month: clampedMonth, day: 1))!
        let totalDays = fixedCal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let monthEnd = fixedCal.date(from: DateComponents(year: year, month: clampedMonth, day: totalDays))!

        let mInput = salaryInput.inputForMonth(clampedMonth)
        let mRes = annual.monthlyBreakdown[clampedMonth - 1]
        let (gehalt, uepGrdl, uepZSFrei, uepZSPfl, allInUeberz) = splitCompensation(
            mRes: mRes,
            modell: mInput.gehaltsmodell,
            factor: 1.0
        )

        let uzGross = (clampedMonth == salaryInput.uzPayoutMonth) ? sz.urlaubszuschuss.gross : 0.0
        let wrGross = (clampedMonth == salaryInput.wrPayoutMonth) ? sz.weihnachtsremuneration.gross : 0.0
        let bonusGross = (clampedMonth == salaryInput.wrPayoutMonth) ? (sz.extraBonus?.gross ?? 0.0) : 0.0
        let b67_38Gross = (clampedMonth == 12) ? sz.bezuege67Abs3Bis8Brutto : 0.0

        let summeBrutto = Self.roundCents(
            gehalt + uepGrdl + uepZSFrei + uepZSPfl + allInUeberz
            + mRes.zulagen68Manuell + mRes.steuerfrei26 + mRes.steuerfrei3Und124
            + uzGross + wrGross + bonusGross + b67_38Gross
        )

        let svSZ = Self.roundCents(
            ((clampedMonth == salaryInput.uzPayoutMonth) ? sz.urlaubszuschuss.sv.total : 0.0)
            + ((clampedMonth == salaryInput.wrPayoutMonth) ? (sz.weihnachtsremuneration.sv.total + (sz.extraBonus?.sv.total ?? 0.0)) : 0.0)
        )
        let lstSZ = Self.roundCents(
            ((clampedMonth == salaryInput.uzPayoutMonth) ? sz.urlaubszuschuss.lohnsteuerTotal : 0.0)
            + ((clampedMonth == salaryInput.wrPayoutMonth) ? (sz.weihnachtsremuneration.lohnsteuerTotal + (sz.extraBonus?.lohnsteuerTotal ?? 0.0)) : 0.0)
            + ((clampedMonth == 12) ? sz.bezuege67Abs3Bis8LSt : 0.0)
        )

        let summeAbzuege = Self.roundCents(mRes.sv.total + svSZ + mRes.lohnsteuer + lstSZ)
        let summeNetto = Self.roundCents(summeBrutto - summeAbzuege)

        let bvMonatBase = ongoingBVBase(mRes: mRes, mInput: mInput, factor: 1.0) + uzGross + wrGross + bonusGross
        let bvMonat = Self.roundCents(bvMonatBase * params.bvkRate)

        var bvVormonateBase = 0.0
        if startActiveMonth < clampedMonth {
            for m in startActiveMonth..<clampedMonth {
                let pmInput = salaryInput.inputForMonth(m)
                let pmRes = annual.monthlyBreakdown[m - 1]
                bvVormonateBase += ongoingBVBase(mRes: pmRes, mInput: pmInput, factor: 1.0)
                if m == salaryInput.uzPayoutMonth { bvVormonateBase += sz.urlaubszuschuss.gross }
                if m == salaryInput.wrPayoutMonth {
                    bvVormonateBase += sz.weihnachtsremuneration.gross + (sz.extraBonus?.gross ?? 0.0)
                }
            }
        }
        let bvVormonate = Self.roundCents(bvVormonateBase * params.bvkRate)

        let resturlaub = computeRemainingVacation(asOf: monthEnd)

        // Cumulative Jahressummen 1...clampedMonth
        var ytdBezuegeOhne26 = 0.0
        var ytdZul68 = 0.0
        var ytdSF26 = 0.0
        var ytdSF3_124 = 0.0
        var ytdSVLfd = 0.0
        var ytdLStLfd = 0.0
        var ytdSechstelBase = 0.0
        var ytdNetto = 0.0
        var activeMonths = 0

        if startActiveMonth <= clampedMonth {
            for m in startActiveMonth...clampedMonth {
                let ymRes = annual.monthlyBreakdown[m - 1]
                ytdBezuegeOhne26 += ymRes.bezuegeOhne26Entgelt
                ytdZul68 += ymRes.zulagen68SteuerfreiGesamt
                ytdSF26 += ymRes.steuerfrei26
                ytdSF3_124 += ymRes.steuerfrei3Und124
                ytdSVLfd += ymRes.sv.total
                ytdLStLfd += ymRes.lohnsteuer
                ytdSechstelBase += ymRes.resultierenderEndbetragBrutto + ymRes.zulagen68Manuell + ymRes.sachbezug
                ytdNetto += ymRes.netto
                activeMonths += 1
            }
        }

        var ytdSZ67_12 = 0.0
        var ytdUeberhang = 0.0
        var ytdSVSZ = 0.0
        var ytdLStSZ = 0.0
        var ytdSZ67_38 = 0.0

        if clampedMonth >= salaryInput.uzPayoutMonth && salaryInput.uzPayoutMonth >= startActiveMonth {
            ytdSZ67_12 += sz.urlaubszuschuss.withinJahressechstel
            ytdUeberhang += sz.urlaubszuschuss.sechstelueberhang
            ytdSVSZ += sz.urlaubszuschuss.sv.total
            ytdLStSZ += sz.urlaubszuschuss.lohnsteuerTotal
            ytdNetto += sz.urlaubszuschuss.netto
        }
        if clampedMonth >= salaryInput.wrPayoutMonth && salaryInput.wrPayoutMonth >= startActiveMonth {
            ytdSZ67_12 += sz.weihnachtsremuneration.withinJahressechstel + (sz.extraBonus?.withinJahressechstel ?? 0.0)
            ytdUeberhang += sz.weihnachtsremuneration.sechstelueberhang + (sz.extraBonus?.sechstelueberhang ?? 0.0)
            ytdSVSZ += sz.weihnachtsremuneration.sv.total + (sz.extraBonus?.sv.total ?? 0.0)
            ytdLStSZ += sz.weihnachtsremuneration.lohnsteuerTotal + (sz.extraBonus?.lohnsteuerTotal ?? 0.0)
            ytdNetto += sz.weihnachtsremuneration.netto + (sz.extraBonus?.netto ?? 0.0)
        }
        if clampedMonth == 12 {
            ytdSZ67_38 = sz.bezuege67Abs3Bis8Brutto
            ytdLStSZ += sz.bezuege67Abs3Bis8LSt
            ytdNetto += sz.bezuege67Abs3Bis8Netto
        }

        let ytdJ6 = (clampedMonth == 12)
            ? sz.jahressechstel
            : (activeMonths > 0 ? Self.roundCents((ytdSechstelBase / Double(activeMonths)) * 12.0 / 6.0) : 0.0)

        let jahressummen = LohnzettelBreakdown(
            bezuegeOhne26Entgelt: Self.roundCents(ytdBezuegeOhne26),
            zulagenZuschlaege68: Self.roundCents(ytdZul68),
            steuerfrei26: Self.roundCents(ytdSF26),
            steuerfrei3Und124: Self.roundCents(ytdSF3_124),
            svBeitragLaufend: Self.roundCents(ytdSVLfd),
            lstBeitragLaufend: Self.roundCents(ytdLStLfd),
            bezuege67Abs1Und2: Self.roundCents(ytdSZ67_12),
            jahressechstel: ytdJ6,
            ueberhang67Abs1Und2: Self.roundCents(ytdUeberhang),
            bezuege67Abs3Bis8: Self.roundCents(ytdSZ67_38),
            svBeitragSZ: Self.roundCents(ytdSVSZ),
            lstBeitragSZ: Self.roundCents(ytdLStSZ),
            endbetragNetto: Self.roundCents(ytdNetto)
        )

        return MonthlyPayslipResult(
            year: year,
            month: clampedMonth,
            isAfterTermination: false,
            isTerminationMonth: false,
            terminationDate: nil,
            workedDaysInMonth: totalDays,
            totalDaysInMonth: totalDays,
            gehaltBrutto: gehalt,
            uestPauschaleGrundlohn: uepGrdl,
            uestPauschaleZuschlagFrei: uepZSFrei,
            uestPauschaleZuschlagPflichtig: uepZSPfl,
            allInUeberzahlung: allInUeberz,
            zulagen68Manuell: mRes.zulagen68Manuell,
            steuerfrei26: mRes.steuerfrei26,
            steuerfrei3Und124: mRes.steuerfrei3Und124,
            urlaubszuschuss: uzGross,
            weihnachtsremuneration: wrGross,
            extraBonus: bonusGross,
            urlaubsersatzleistung: 0.0,
            summeBrutto: summeBrutto,
            svBeitragLaufend: mRes.sv.total,
            svBeitragSZ: svSZ,
            svBeitragSZVormonate: 0.0,
            lstBeitragLaufend: mRes.lohnsteuer,
            lstBeitragSZ: lstSZ,
            lstBeitragSZVormonate: 0.0,
            summeGesetzlicheAbzuege: summeAbzuege,
            summeNetto: summeNetto,
            bvBeitragMonat: bvMonat,
            bvBeitragVormonate: bvVormonate,
            aliquoterResturlaubTage: resturlaub,
            jahressummen: jahressummen
        )
    }
}
