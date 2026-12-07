import Foundation

/// Tiered unemployment insurance rate (§ 2a AMPFG) based on monthly contribution base.
public struct AVTier: Sendable, Equatable, Codable {
    public let upperBound: Double
    public let rate: Double

    public init(upperBound: Double, rate: Double) {
        self.upperBound = upperBound
        self.rate = rate
    }
}

/// Progressive income tax bracket (§ 33 EStG).
public struct TaxBracket: Sendable, Equatable, Codable {
    public let lowerBound: Double
    public let upperBound: Double?
    public let rate: Double
    public let deductionConstant: Double

    public init(lowerBound: Double, upperBound: Double?, rate: Double, deductionConstant: Double) {
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.rate = rate
        self.deductionConstant = deductionConstant
    }
}

/// Statutory Austrian payroll, social security, and tax parameters for a given calendar year.
public struct TaxYearParameters: Sendable, Equatable, Codable {
    public let year: Int

    // Sozialversicherung (ASVG)
    public let geringfuegigkeitsgrenze: Double
    public let hbgLaufendMonat: Double
    public let hbgLaufendTag: Double
    public let hbgSonderzahlungJahr: Double
    public let kvRate: Double
    public let pvRate: Double
    public let akRate: Double
    public let wfRateStandard: Double
    public let wfRateWien: Double
    public let avRateFull: Double
    public let avTiers: [AVTier]
    public let bvkRate: Double

    // Einkommensteuer / Lohnsteuer (EStG § 33)
    public let werbungskostenpauschaleJahr: Double
    public let verkehrsabsetzbetragJahr: Double
    public let pendlereuroPerKmJahr: Double
    public let taxBrackets: [TaxBracket]

    // Sonderzahlungen (§ 67 EStG / § 77 Abs. 4 EStG)
    public let szFreibetrag: Double
    public let szFreigrenze: Double
    public let szEinschleifSockel: Double
    public let szEinschleifRate: Double
    public let szEinschleifMaxJ6: Double
    public let szTier1Limit: Double
    public let szTier2Limit: Double
    public let szTier3Limit: Double
    public let szRateTier1: Double
    public let szRateTier2: Double
    public let szRateTier3: Double
    public let paragraph67Abs3Bis8DefaultTaxRate: Double

    // Zulagen & Zuschläge (§ 68 EStG)
    public let paragraph68Abs1LimitMonat: Double
    public let paragraph68Abs2LimitMonat: Double
    public let paragraph68Abs2MaxStunden: Double
    public let standardUeberstundenTeiler: Double

    // Familienbonus Plus & AVAB/AEAB
    public let familienbonusUnder18Jahr: Double
    public let familienbonusOver18Jahr: Double
    public let avab1Kind: Double
    public let avab2Kinder: Double
    public let avab3Kinder: Double
    public let avabZusatzKind: Double

    public init(
        year: Int,
        geringfuegigkeitsgrenze: Double,
        hbgLaufendMonat: Double,
        hbgLaufendTag: Double,
        hbgSonderzahlungJahr: Double,
        kvRate: Double,
        pvRate: Double,
        akRate: Double,
        wfRateStandard: Double,
        wfRateWien: Double,
        avRateFull: Double,
        avTiers: [AVTier],
        bvkRate: Double,
        werbungskostenpauschaleJahr: Double,
        verkehrsabsetzbetragJahr: Double,
        pendlereuroPerKmJahr: Double,
        taxBrackets: [TaxBracket],
        szFreibetrag: Double,
        szFreigrenze: Double,
        szEinschleifSockel: Double,
        szEinschleifRate: Double,
        szEinschleifMaxJ6: Double,
        szTier1Limit: Double,
        szTier2Limit: Double,
        szTier3Limit: Double,
        szRateTier1: Double,
        szRateTier2: Double,
        szRateTier3: Double,
        paragraph67Abs3Bis8DefaultTaxRate: Double = 0.06,
        paragraph68Abs1LimitMonat: Double = 400.00,
        paragraph68Abs2LimitMonat: Double = 170.00,
        paragraph68Abs2MaxStunden: Double = 15.0,
        standardUeberstundenTeiler: Double = 167.0,
        familienbonusUnder18Jahr: Double,
        familienbonusOver18Jahr: Double,
        avab1Kind: Double,
        avab2Kinder: Double,
        avab3Kinder: Double,
        avabZusatzKind: Double
    ) {
        self.year = year
        self.geringfuegigkeitsgrenze = geringfuegigkeitsgrenze
        self.hbgLaufendMonat = hbgLaufendMonat
        self.hbgLaufendTag = hbgLaufendTag
        self.hbgSonderzahlungJahr = hbgSonderzahlungJahr
        self.kvRate = kvRate
        self.pvRate = pvRate
        self.akRate = akRate
        self.wfRateStandard = wfRateStandard
        self.wfRateWien = wfRateWien
        self.avRateFull = avRateFull
        self.avTiers = avTiers
        self.bvkRate = bvkRate
        self.werbungskostenpauschaleJahr = werbungskostenpauschaleJahr
        self.verkehrsabsetzbetragJahr = verkehrsabsetzbetragJahr
        self.pendlereuroPerKmJahr = pendlereuroPerKmJahr
        self.taxBrackets = taxBrackets
        self.szFreibetrag = szFreibetrag
        self.szFreigrenze = szFreigrenze
        self.szEinschleifSockel = szEinschleifSockel
        self.szEinschleifRate = szEinschleifRate
        self.szEinschleifMaxJ6 = szEinschleifMaxJ6
        self.szTier1Limit = szTier1Limit
        self.szTier2Limit = szTier2Limit
        self.szTier3Limit = szTier3Limit
        self.szRateTier1 = szRateTier1
        self.szRateTier2 = szRateTier2
        self.szRateTier3 = szRateTier3
        self.paragraph67Abs3Bis8DefaultTaxRate = paragraph67Abs3Bis8DefaultTaxRate
        self.paragraph68Abs1LimitMonat = paragraph68Abs1LimitMonat
        self.paragraph68Abs2LimitMonat = paragraph68Abs2LimitMonat
        self.paragraph68Abs2MaxStunden = paragraph68Abs2MaxStunden
        self.standardUeberstundenTeiler = standardUeberstundenTeiler
        self.familienbonusUnder18Jahr = familienbonusUnder18Jahr
        self.familienbonusOver18Jahr = familienbonusOver18Jahr
        self.avab1Kind = avab1Kind
        self.avab2Kinder = avab2Kinder
        self.avab3Kinder = avab3Kinder
        self.avabZusatzKind = avabZusatzKind
    }

    /// Official Austrian payroll tax & social insurance parameters for 2026.
    public static let austria2026 = TaxYearParameters(
        year: 2026,
        geringfuegigkeitsgrenze: 551.10,
        hbgLaufendMonat: 6_930.00,
        hbgLaufendTag: 231.00,
        hbgSonderzahlungJahr: 13_860.00,
        kvRate: 0.0387,
        pvRate: 0.1025,
        akRate: 0.0050,
        wfRateStandard: 0.0050,
        wfRateWien: 0.0075,
        avRateFull: 0.0295,
        avTiers: [
            AVTier(upperBound: 2_225.00, rate: 0.00),
            AVTier(upperBound: 2_427.00, rate: 0.01),
            AVTier(upperBound: 2_630.00, rate: 0.02)
        ],
        bvkRate: 0.0153,
        werbungskostenpauschaleJahr: 132.00,
        verkehrsabsetzbetragJahr: 496.00,
        pendlereuroPerKmJahr: 6.00,
        taxBrackets: [
            TaxBracket(lowerBound: 0.0, upperBound: 13_539.0, rate: 0.00, deductionConstant: 0.0),
            TaxBracket(lowerBound: 13_539.0, upperBound: 21_992.0, rate: 0.20, deductionConstant: 2_707.80),
            TaxBracket(lowerBound: 21_992.0, upperBound: 36_458.0, rate: 0.30, deductionConstant: 4_907.00),
            TaxBracket(lowerBound: 36_458.0, upperBound: 70_365.0, rate: 0.40, deductionConstant: 8_552.80),
            TaxBracket(lowerBound: 70_365.0, upperBound: 104_859.0, rate: 0.48, deductionConstant: 14_182.00),
            TaxBracket(lowerBound: 104_859.0, upperBound: 1_000_000.0, rate: 0.50, deductionConstant: 16_279.18),
            TaxBracket(lowerBound: 1_000_000.0, upperBound: nil, rate: 0.55, deductionConstant: 66_279.18)
        ],
        szFreibetrag: 620.00,
        szFreigrenze: 2_615.00,
        szEinschleifSockel: 2_490.00,
        szEinschleifRate: 0.30,
        szEinschleifMaxJ6: 25_000.00,
        szTier1Limit: 25_000.00,
        szTier2Limit: 50_000.00,
        szTier3Limit: 83_333.00,
        szRateTier1: 0.06,
        szRateTier2: 0.27,
        szRateTier3: 0.3575,
        paragraph67Abs3Bis8DefaultTaxRate: 0.06,
        paragraph68Abs1LimitMonat: 400.00,
        paragraph68Abs2LimitMonat: 170.00,
        paragraph68Abs2MaxStunden: 15.0,
        standardUeberstundenTeiler: 167.0,
        familienbonusUnder18Jahr: 2_000.16,
        familienbonusOver18Jahr: 700.08,
        avab1Kind: 612.00,
        avab2Kinder: 828.00,
        avab3Kinder: 1_101.00,
        avabZusatzKind: 273.00
    )
}
