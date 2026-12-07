import Foundation

/// Austrian federal states (Wien has an elevated Wohnbauförderungsbeitrag in 2026).
public enum Bundesland: String, CaseIterable, Identifiable, Sendable, Codable {
    case wien
    case niederoesterreich
    case oberoesterreich
    case steiermark
    case tirol
    case kaernten
    case salzburg
    case vorarlberg
    case burgenland

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .wien: return "Wien"
        case .niederoesterreich: return "Niederösterreich"
        case .oberoesterreich: return "Oberösterreich"
        case .steiermark: return "Steiermark"
        case .tirol: return "Tirol"
        case .kaernten: return "Kärnten"
        case .salzburg: return "Salzburg"
        case .vorarlberg: return "Vorarlberg"
        case .burgenland: return "Burgenland"
        }
    }

    public var isWien: Bool {
        self == .wien
    }
}

/// Austrian salary agreement models (Grundgehalt, Überstundenpauschale, All-In).
public enum Gehaltsmodell: String, CaseIterable, Identifiable, Sendable, Codable {
    case normal
    case ueberstundenpauschale
    case allIn

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .normal: return "Grundgehalt"
        case .ueberstundenpauschale: return "Überstundenpauschale"
        case .allIn: return "All-In-Vereinbarung"
        }
    }
}

/// Valuation rule for 13th and 14th salary when mid-year salary adjustments occur.
public enum SZBemessungsModus: String, CaseIterable, Identifiable, Sendable, Codable {
    case faelligkeitsprinzip
    case mischberechnung

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .faelligkeitsprinzip: return "Fälligkeitsprinzip (Gehalt im Auszahlungsmonat)"
        case .mischberechnung: return "Mischberechnung (Jahresdurchschnitt)"
        }
    }
}

/// A mid-year salary adjustment starting from a given calendar month (2 = Feb ... 12 = Dez).
public struct SalaryAdjustment: Identifiable, Sendable, Equatable, Codable {
    public let id: UUID
    public var effectiveMonth: Int
    public var newGrossMonthly: Double
    public var newUeberstundenpauschale: Double?
    public var bezeichnung: String

    public init(
        id: UUID = UUID(),
        effectiveMonth: Int,
        newGrossMonthly: Double,
        newUeberstundenpauschale: Double? = nil,
        bezeichnung: String = "Gehaltsanpassung"
    ) {
        self.id = id
        self.effectiveMonth = min(12, max(2, effectiveMonth))
        self.newGrossMonthly = max(0.0, newGrossMonthly)
        self.newUeberstundenpauschale = newUeberstundenpauschale.map { max(0.0, $0) }
        self.bezeichnung = bezeichnung
    }
}

/// Austrian commuter lump-sum allowance options (Pendlerpauschale).
public enum PendlerpauschaleTyp: String, CaseIterable, Identifiable, Sendable, Codable {
    case keine
    case klein20bis40
    case klein40bis60
    case kleinUeber60
    case gross2bis20
    case gross20bis40
    case gross40bis60
    case grossUeber60

    public var id: String { rawValue }

    public var monthlyAmount: Double {
        switch self {
        case .keine: return 0.0
        case .klein20bis40: return 58.0
        case .klein40bis60: return 113.0
        case .kleinUeber60: return 168.0
        case .gross2bis20: return 31.0
        case .gross20bis40: return 123.0
        case .gross40bis60: return 214.0
        case .grossUeber60: return 306.0
        }
    }

    public var annualAmount: Double {
        monthlyAmount * 12.0
    }

    public var displayName: String {
        switch self {
        case .keine: return "Kein Pendlerpauschale"
        case .klein20bis40: return "Klein (20–40 km) · 58 €/Mo"
        case .klein40bis60: return "Klein (40–60 km) · 113 €/Mo"
        case .kleinUeber60: return "Klein (> 60 km) · 168 €/Mo"
        case .gross2bis20: return "Groß (2–20 km) · 31 €/Mo"
        case .gross20bis40: return "Groß (20–40 km) · 123 €/Mo"
        case .gross40bis60: return "Groß (40–60 km) · 214 €/Mo"
        case .grossUeber60: return "Groß (> 60 km) · 306 €/Mo"
        }
    }
}

/// User salary and tax deduction inputs.
public struct SalaryInput: Sendable, Equatable, Codable {
    public var grossMonthly: Double
    public var bundesland: Bundesland

    // Gehaltsmodell: Grundgehalt / Überstundenpauschale / All-In
    public var gehaltsmodell: Gehaltsmodell
    public var ueberstundenpauschaleMonat: Double
    public var allInGrundgehaltMonat: Double
    public var pauschalierteUeberstunden: Double
    public var ueberstundenTeiler: Double
    public var autoExtractParagraph68Abs2: Bool
    public var uepInSonderzahlungen: Bool

    // Lohnzettel-Positionen (§ 68, § 26, § 3 / § 124, § 67 Abs. 3–8)
    public var zulagenZuschlaege68ManuellMonat: Double
    public var steuerfrei26Monat: Double
    public var steuerfrei3Und124Monat: Double
    public var steuerfrei3Und124SVPflichtig: Bool
    public var bezuege67Abs3Bis8Jahr: Double

    // Sachbezug & Absetzbeträge
    public var sachbezugMonthly: Double
    public var pendlerpauschale: PendlerpauschaleTyp
    public var pendlerKm: Int
    public var kinderUnter18: Int
    public var kinderAb18: Int
    public var familienbonusHalb: Bool
    public var alleinverdienerOderErzieher: Bool

    // Sonderzahlungen & unterjährige Gehaltsanpassungen
    public var customUZBrutto: Double?
    public var customWRBrutto: Double?
    public var extraBonusBrutto: Double
    public var uzPayoutMonth: Int
    public var wrPayoutMonth: Int
    public var gehaltsanpassungen: [SalaryAdjustment]
    public var szBemessungsModus: SZBemessungsModus

    public init(
        grossMonthly: Double = 3_500.0,
        bundesland: Bundesland = .wien,
        gehaltsmodell: Gehaltsmodell = .normal,
        ueberstundenpauschaleMonat: Double = 0.0,
        allInGrundgehaltMonat: Double = 3_000.0,
        pauschalierteUeberstunden: Double = 0.0,
        ueberstundenTeiler: Double = 167.0,
        autoExtractParagraph68Abs2: Bool = true,
        uepInSonderzahlungen: Bool = false,
        zulagenZuschlaege68ManuellMonat: Double = 0.0,
        steuerfrei26Monat: Double = 0.0,
        steuerfrei3Und124Monat: Double = 0.0,
        steuerfrei3Und124SVPflichtig: Bool = false,
        bezuege67Abs3Bis8Jahr: Double = 0.0,
        sachbezugMonthly: Double = 0.0,
        pendlerpauschale: PendlerpauschaleTyp = .keine,
        pendlerKm: Int = 0,
        kinderUnter18: Int = 0,
        kinderAb18: Int = 0,
        familienbonusHalb: Bool = false,
        alleinverdienerOderErzieher: Bool = false,
        customUZBrutto: Double? = nil,
        customWRBrutto: Double? = nil,
        extraBonusBrutto: Double = 0.0,
        uzPayoutMonth: Int = 6,
        wrPayoutMonth: Int = 11,
        gehaltsanpassungen: [SalaryAdjustment] = [],
        szBemessungsModus: SZBemessungsModus = .faelligkeitsprinzip
    ) {
        self.grossMonthly = grossMonthly
        self.bundesland = bundesland
        self.gehaltsmodell = gehaltsmodell
        self.ueberstundenpauschaleMonat = ueberstundenpauschaleMonat
        self.allInGrundgehaltMonat = allInGrundgehaltMonat
        self.pauschalierteUeberstunden = pauschalierteUeberstunden
        self.ueberstundenTeiler = ueberstundenTeiler
        self.autoExtractParagraph68Abs2 = autoExtractParagraph68Abs2
        self.uepInSonderzahlungen = uepInSonderzahlungen
        self.zulagenZuschlaege68ManuellMonat = zulagenZuschlaege68ManuellMonat
        self.steuerfrei26Monat = steuerfrei26Monat
        self.steuerfrei3Und124Monat = steuerfrei3Und124Monat
        self.steuerfrei3Und124SVPflichtig = steuerfrei3Und124SVPflichtig
        self.bezuege67Abs3Bis8Jahr = bezuege67Abs3Bis8Jahr
        self.sachbezugMonthly = sachbezugMonthly
        self.pendlerpauschale = pendlerpauschale
        self.pendlerKm = pendlerKm
        self.kinderUnter18 = kinderUnter18
        self.kinderAb18 = kinderAb18
        self.familienbonusHalb = familienbonusHalb
        self.alleinverdienerOderErzieher = alleinverdienerOderErzieher
        self.customUZBrutto = customUZBrutto
        self.customWRBrutto = customWRBrutto
        self.extraBonusBrutto = extraBonusBrutto
        self.uzPayoutMonth = uzPayoutMonth
        self.wrPayoutMonth = wrPayoutMonth
        self.gehaltsanpassungen = gehaltsanpassungen
        self.szBemessungsModus = szBemessungsModus
    }

    /// Returns a resolved `SalaryInput` snapshot for a specific calendar month (1 = Jän ... 12 = Dez),
    /// applying any mid-year adjustments effective on or before that month.
    public func inputForMonth(_ month: Int) -> SalaryInput {
        var copy = self
        copy.gehaltsanpassungen = []

        let sorted = gehaltsanpassungen.enumerated().sorted { lhs, rhs in
            if lhs.element.effectiveMonth == rhs.element.effectiveMonth {
                return lhs.offset < rhs.offset
            }
            return lhs.element.effectiveMonth < rhs.element.effectiveMonth
        }

        for (_, adj) in sorted where adj.effectiveMonth <= month {
            copy.grossMonthly = max(0.0, adj.newGrossMonthly)
            if let newUEP = adj.newUeberstundenpauschale {
                copy.ueberstundenpauschaleMonat = max(0.0, newUEP)
            }
        }
        return copy
    }

    public var grundgehaltBruttoMonat: Double {
        let g = max(0.0, grossMonthly)
        switch gehaltsmodell {
        case .normal, .ueberstundenpauschale:
            return g
        case .allIn:
            return min(max(0.0, allInGrundgehaltMonat), g)
        }
    }

    public var uepOderAllInAnteilMonat: Double {
        switch gehaltsmodell {
        case .normal:
            return 0.0
        case .ueberstundenpauschale:
            return max(0.0, ueberstundenpauschaleMonat)
        case .allIn:
            return max(0.0, max(0.0, grossMonthly) - grundgehaltBruttoMonat)
        }
    }

    public var resultierenderLaufendBruttoMonat: Double {
        switch gehaltsmodell {
        case .normal, .allIn:
            return max(0.0, grossMonthly)
        case .ueberstundenpauschale:
            return max(0.0, grossMonthly) + max(0.0, ueberstundenpauschaleMonat)
        }
    }

    public var effectiveUZBrutto: Double {
        if let custom = customUZBrutto {
            return max(0.0, custom)
        }
        switch gehaltsmodell {
        case .ueberstundenpauschale:
            return uepInSonderzahlungen ? resultierenderLaufendBruttoMonat : grundgehaltBruttoMonat
        case .normal, .allIn:
            return resultierenderLaufendBruttoMonat
        }
    }

    public var effectiveWRBrutto: Double {
        if let custom = customWRBrutto {
            return max(0.0, custom)
        }
        switch gehaltsmodell {
        case .ueberstundenpauschale:
            return uepInSonderzahlungen ? resultierenderLaufendBruttoMonat : grundgehaltBruttoMonat
        case .normal, .allIn:
            return resultierenderLaufendBruttoMonat
        }
    }
}

/// Complete statutory Lohnzettel (L16) breakdown lines + final net payout.
public struct LohnzettelBreakdown: Sendable, Equatable, Codable {
    public let bezuegeOhne26Entgelt: Double
    public let zulagenZuschlaege68: Double
    public let steuerfrei26: Double
    public let steuerfrei3Und124: Double
    public let svBeitragLaufend: Double
    public let lstBeitragLaufend: Double
    public let bezuege67Abs1Und2: Double
    public let jahressechstel: Double
    public let ueberhang67Abs1Und2: Double
    public let bezuege67Abs3Bis8: Double
    public let svBeitragSZ: Double
    public let lstBeitragSZ: Double
    public let endbetragNetto: Double

    public static let zero = LohnzettelBreakdown(
        bezuegeOhne26Entgelt: 0.0,
        zulagenZuschlaege68: 0.0,
        steuerfrei26: 0.0,
        steuerfrei3Und124: 0.0,
        svBeitragLaufend: 0.0,
        lstBeitragLaufend: 0.0,
        bezuege67Abs1Und2: 0.0,
        jahressechstel: 0.0,
        ueberhang67Abs1Und2: 0.0,
        bezuege67Abs3Bis8: 0.0,
        svBeitragSZ: 0.0,
        lstBeitragSZ: 0.0,
        endbetragNetto: 0.0
    )

    public init(
        bezuegeOhne26Entgelt: Double,
        zulagenZuschlaege68: Double,
        steuerfrei26: Double,
        steuerfrei3Und124: Double,
        svBeitragLaufend: Double,
        lstBeitragLaufend: Double,
        bezuege67Abs1Und2: Double,
        jahressechstel: Double,
        ueberhang67Abs1Und2: Double,
        bezuege67Abs3Bis8: Double,
        svBeitragSZ: Double,
        lstBeitragSZ: Double,
        endbetragNetto: Double
    ) {
        self.bezuegeOhne26Entgelt = bezuegeOhne26Entgelt
        self.zulagenZuschlaege68 = zulagenZuschlaege68
        self.steuerfrei26 = steuerfrei26
        self.steuerfrei3Und124 = steuerfrei3Und124
        self.svBeitragLaufend = svBeitragLaufend
        self.lstBeitragLaufend = lstBeitragLaufend
        self.bezuege67Abs1Und2 = bezuege67Abs1Und2
        self.jahressechstel = jahressechstel
        self.ueberhang67Abs1Und2 = ueberhang67Abs1Und2
        self.bezuege67Abs3Bis8 = bezuege67Abs3Bis8
        self.svBeitragSZ = svBeitragSZ
        self.lstBeitragSZ = lstBeitragSZ
        self.endbetragNetto = endbetragNetto
    }
}

/// Detailed social security breakdown for a single payroll element.
public struct SVBreakdown: Sendable, Equatable, Codable {
    public let beitragsgrundlage: Double
    public let isGeringfuegig: Bool
    public let isCappedAtHBG: Bool
    public let kv: Double
    public let pv: Double
    public let av: Double
    public let avRate: Double
    public let ak: Double
    public let wf: Double
    public let total: Double

    public static let zero = SVBreakdown(
        beitragsgrundlage: 0.0,
        isGeringfuegig: false,
        isCappedAtHBG: false,
        kv: 0.0,
        pv: 0.0,
        av: 0.0,
        avRate: 0.0,
        ak: 0.0,
        wf: 0.0,
        total: 0.0
    )

    public init(
        beitragsgrundlage: Double,
        isGeringfuegig: Bool,
        isCappedAtHBG: Bool,
        kv: Double,
        pv: Double,
        av: Double,
        avRate: Double,
        ak: Double,
        wf: Double,
        total: Double
    ) {
        self.beitragsgrundlage = beitragsgrundlage
        self.isGeringfuegig = isGeringfuegig
        self.isCappedAtHBG = isCappedAtHBG
        self.kv = kv
        self.pv = pv
        self.av = av
        self.avRate = avRate
        self.ak = ak
        self.wf = wf
        self.total = total
    }
}

/// Monthly ongoing payroll result (laufender Bezug).
public struct MonthlyPayrollResult: Sendable, Equatable, Codable {
    public let grundgehaltBrutto: Double
    public let uepOderAllInAnteil: Double
    public let resultierenderEndbetragBrutto: Double
    public let zulagen68AutoAusUEP: Double
    public let zulagen68Manuell: Double
    public let zulagen68SteuerfreiGesamt: Double
    public let steuerfrei26: Double
    public let steuerfrei3Und124: Double
    public let bezuegeOhne26Entgelt: Double
    public let grossCash: Double
    public let sachbezug: Double
    public let sv: SVBreakdown
    public let pendlerpauschaleMonat: Double
    public let taxBaseMonthly: Double
    public let taxBaseAnnual: Double
    public let marginalTaxRate: Double
    public let annualTariffTax: Double
    public let annualCreditsTotal: Double
    public let lohnsteuer: Double
    public let netto: Double
    public let lohnzettel: LohnzettelBreakdown

    public init(
        grundgehaltBrutto: Double,
        uepOderAllInAnteil: Double,
        resultierenderEndbetragBrutto: Double,
        zulagen68AutoAusUEP: Double,
        zulagen68Manuell: Double,
        zulagen68SteuerfreiGesamt: Double,
        steuerfrei26: Double,
        steuerfrei3Und124: Double,
        bezuegeOhne26Entgelt: Double,
        grossCash: Double,
        sachbezug: Double,
        sv: SVBreakdown,
        pendlerpauschaleMonat: Double,
        taxBaseMonthly: Double,
        taxBaseAnnual: Double,
        marginalTaxRate: Double,
        annualTariffTax: Double,
        annualCreditsTotal: Double,
        lohnsteuer: Double,
        netto: Double,
        lohnzettel: LohnzettelBreakdown
    ) {
        self.grundgehaltBrutto = grundgehaltBrutto
        self.uepOderAllInAnteil = uepOderAllInAnteil
        self.resultierenderEndbetragBrutto = resultierenderEndbetragBrutto
        self.zulagen68AutoAusUEP = zulagen68AutoAusUEP
        self.zulagen68Manuell = zulagen68Manuell
        self.zulagen68SteuerfreiGesamt = zulagen68SteuerfreiGesamt
        self.steuerfrei26 = steuerfrei26
        self.steuerfrei3Und124 = steuerfrei3Und124
        self.bezuegeOhne26Entgelt = bezuegeOhne26Entgelt
        self.grossCash = grossCash
        self.sachbezug = sachbezug
        self.sv = sv
        self.pendlerpauschaleMonat = pendlerpauschaleMonat
        self.taxBaseMonthly = taxBaseMonthly
        self.taxBaseAnnual = taxBaseAnnual
        self.marginalTaxRate = marginalTaxRate
        self.annualTariffTax = annualTariffTax
        self.annualCreditsTotal = annualCreditsTotal
        self.lohnsteuer = lohnsteuer
        self.netto = netto
        self.lohnzettel = lohnzettel
    }
}

/// Result for an individual special payment (13th, 14th, or bonus).
public struct SonderzahlungItemResult: Sendable, Equatable, Codable {
    public let label: String
    public let gross: Double
    public let withinJahressechstel: Double
    public let sechstelueberhang: Double
    public let sv: SVBreakdown
    public let lohnsteuerBeguenstigt: Double
    public let lohnsteuerUeberhang: Double
    public let lohnsteuerTotal: Double
    public let netto: Double

    public init(
        label: String,
        gross: Double,
        withinJahressechstel: Double,
        sechstelueberhang: Double,
        sv: SVBreakdown,
        lohnsteuerBeguenstigt: Double,
        lohnsteuerUeberhang: Double,
        lohnsteuerTotal: Double,
        netto: Double
    ) {
        self.label = label
        self.gross = gross
        self.withinJahressechstel = withinJahressechstel
        self.sechstelueberhang = sechstelueberhang
        self.sv = sv
        self.lohnsteuerBeguenstigt = lohnsteuerBeguenstigt
        self.lohnsteuerUeberhang = lohnsteuerUeberhang
        self.lohnsteuerTotal = lohnsteuerTotal
        self.netto = netto
    }
}

/// Combined summary for 13th, 14th, optional extra bonus, and § 67 (3-8) payments.
public struct SonderzahlungenSummary: Sendable, Equatable, Codable {
    public let jahressechstel: Double
    public let freigrenzeApplied: Bool
    public let einschleifregelungApplied: Bool
    public let urlaubszuschuss: SonderzahlungItemResult
    public let weihnachtsremuneration: SonderzahlungItemResult
    public let extraBonus: SonderzahlungItemResult?
    public let bezuege67Abs3Bis8Brutto: Double
    public let bezuege67Abs3Bis8LSt: Double
    public let bezuege67Abs3Bis8Netto: Double
    public let totalGross: Double
    public let totalSV: Double
    public let totalLohnsteuer: Double
    public let totalNetto: Double
    public let totalSechstelueberhang: Double
    public let szHBGUsed: Double
    public let szHBGLimit: Double

    public init(
        jahressechstel: Double,
        freigrenzeApplied: Bool,
        einschleifregelungApplied: Bool,
        urlaubszuschuss: SonderzahlungItemResult,
        weihnachtsremuneration: SonderzahlungItemResult,
        extraBonus: SonderzahlungItemResult?,
        bezuege67Abs3Bis8Brutto: Double,
        bezuege67Abs3Bis8LSt: Double,
        bezuege67Abs3Bis8Netto: Double,
        totalGross: Double,
        totalSV: Double,
        totalLohnsteuer: Double,
        totalNetto: Double,
        totalSechstelueberhang: Double,
        szHBGUsed: Double,
        szHBGLimit: Double
    ) {
        self.jahressechstel = jahressechstel
        self.freigrenzeApplied = freigrenzeApplied
        self.einschleifregelungApplied = einschleifregelungApplied
        self.urlaubszuschuss = urlaubszuschuss
        self.weihnachtsremuneration = weihnachtsremuneration
        self.extraBonus = extraBonus
        self.bezuege67Abs3Bis8Brutto = bezuege67Abs3Bis8Brutto
        self.bezuege67Abs3Bis8LSt = bezuege67Abs3Bis8LSt
        self.bezuege67Abs3Bis8Netto = bezuege67Abs3Bis8Netto
        self.totalGross = totalGross
        self.totalSV = totalSV
        self.totalLohnsteuer = totalLohnsteuer
        self.totalNetto = totalNetto
        self.totalSechstelueberhang = totalSechstelueberhang
        self.szHBGUsed = szHBGUsed
        self.szHBGLimit = szHBGLimit
    }
}

/// Full annual payroll result (12 ongoing months + 13th + 14th + optional bonus / § 67 (3-8)).
public struct AnnualPayrollResult: Sendable, Equatable, Codable {
    public let params: TaxYearParameters
    public let monthly: MonthlyPayrollResult
    public let monthlyBreakdown: [MonthlyPayrollResult]
    public let hasMidYearAdjustments: Bool
    public let sonderzahlungen: SonderzahlungenSummary
    public let annualGrossCash: Double
    public let annualSV: Double
    public let annualLohnsteuer: Double
    public let annualLStWithheldMonthly: Double
    public let annualLStActualTariff: Double
    public let estimatedANVRefund: Double
    public let annualNetto: Double
    public let averageMonthlyNetto12: Double
    public let averageMonthlyNetto14: Double
    public let bvkAnnualEmployer: Double
    public let lohnzettelJahr: LohnzettelBreakdown

    public init(
        params: TaxYearParameters,
        monthly: MonthlyPayrollResult,
        monthlyBreakdown: [MonthlyPayrollResult],
        hasMidYearAdjustments: Bool,
        sonderzahlungen: SonderzahlungenSummary,
        annualGrossCash: Double,
        annualSV: Double,
        annualLohnsteuer: Double,
        annualLStWithheldMonthly: Double,
        annualLStActualTariff: Double,
        estimatedANVRefund: Double,
        annualNetto: Double,
        averageMonthlyNetto12: Double,
        averageMonthlyNetto14: Double,
        bvkAnnualEmployer: Double,
        lohnzettelJahr: LohnzettelBreakdown
    ) {
        self.params = params
        self.monthly = monthly
        self.monthlyBreakdown = monthlyBreakdown
        self.hasMidYearAdjustments = hasMidYearAdjustments
        self.sonderzahlungen = sonderzahlungen
        self.annualGrossCash = annualGrossCash
        self.annualSV = annualSV
        self.annualLohnsteuer = annualLohnsteuer
        self.annualLStWithheldMonthly = annualLStWithheldMonthly
        self.annualLStActualTariff = annualLStActualTariff
        self.estimatedANVRefund = estimatedANVRefund
        self.annualNetto = annualNetto
        self.averageMonthlyNetto12 = averageMonthlyNetto12
        self.averageMonthlyNetto14 = averageMonthlyNetto14
        self.bvkAnnualEmployer = bvkAnnualEmployer
        self.lohnzettelJahr = lohnzettelJahr
    }
}

// MARK: - Termination (Kündigung zum Stichtag)

public enum Kuendigungsart: String, CaseIterable, Identifiable, Sendable, Codable {
    case dienstnehmerKuendigung
    case dienstgeberKuendigung
    case einvernehmlicheLoesung
    case begruendeteEntlassung

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .dienstnehmerKuendigung: return "Dienstnehmerkündigung"
        case .dienstgeberKuendigung: return "Dienstgeberkündigung"
        case .einvernehmlicheLoesung: return "Einvernehmliche Auflösung"
        case .begruendeteEntlassung: return "Begründete Entlassung / unber. Austritt"
        }
    }

    public var hinweisText: String {
        switch self {
        case .dienstnehmerKuendigung:
            return "Bei Dienstnehmerkündigung gebühren 13. und 14. Gehalt grundsätzlich aliquot bis zum Stichtag. Wurde bereits zu viel ausbezahlt, kann der Kollektivvertrag eine Rückverrechnung vorsehen."
        case .dienstgeberKuendigung:
            return "Bei Dienstgeberkündigung gebühren Sonderzahlungen aliquot bis zum Stichtag. Manche Kollektivverträge schließen eine Rückverrechnung bereits bezogener Sonderzahlungen bei DG-Kündigung aus."
        case .einvernehmlicheLoesung:
            return "Bei einvernehmlicher Auflösung gebühren Sonderzahlungen und Urlaubsersatzleistung grundsätzlich aliquot bis zum vereinbarten Stichtag."
        case .begruendeteEntlassung:
            return "Bei verschuldeter Entlassung oder unberechtigtem vorzeitigem Austritt sehen viele Kollektivverträge (und § 16 AngG teilweise) den Verlust noch nicht fälliger Sonderzahlungsansprüche vor."
        }
    }
}

public enum AliquotierungBasis: String, CaseIterable, Identifiable, Sendable, Codable {
    case kalendertage
    case monateZwoelftel

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .kalendertage: return "Kalendertage (365/366) – Standard"
        case .monateZwoelftel: return "Monatszwölftel (1/12)"
        }
    }
}

public enum Urlaubsmodell: String, CaseIterable, Identifiable, Sendable, Codable {
    case arbeitstage25
    case werktage30

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .arbeitstage25: return "5-Tage-Woche (25 AT, Teiler 22)"
        case .werktage30: return "6-Tage-Woche (30 WT, Teiler 26)"
        }
    }

    public var annualDays: Double {
        switch self {
        case .arbeitstage25: return 25.0
        case .werktage30: return 30.0
        }
    }

    public var divisor: Double {
        switch self {
        case .arbeitstage25: return 22.0
        case .werktage30: return 26.0
        }
    }

    public var svExtensionMultiplier: Double {
        switch self {
        case .arbeitstage25: return 7.0 / 5.0
        case .werktage30: return 7.0 / 6.0
        }
    }
}

public enum UrlaubsjahrModus: String, CaseIterable, Identifiable, Sendable, Codable {
    case eintrittsdatum
    case kalenderjahr

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .eintrittsdatum: return "Ab Eintrittsdatum (gesetzl. Standard)"
        case .kalenderjahr: return "Kalenderjahr (1. Jänner)"
        }
    }
}

public struct TerminationInput: Sendable, Equatable, Codable {
    public var eintrittsdatum: Date
    public var stichtag: Date
    public var kuendigungsart: Kuendigungsart
    public var aliquotierungBasis: AliquotierungBasis
    public var alreadyPaidUZBrutto: Double
    public var alreadyPaidWRBrutto: Double
    public var szVerlustBeiEntlassung: Bool
    public var includeUrlaubsersatzleistung: Bool
    public var urlaubsmodell: Urlaubsmodell
    public var urlaubsjahrModus: UrlaubsjahrModus
    public var konsumierteUrlaubstage: Double
    public var alturlaubTage: Double

    public init(
        eintrittsdatum: Date,
        stichtag: Date,
        kuendigungsart: Kuendigungsart = .dienstnehmerKuendigung,
        aliquotierungBasis: AliquotierungBasis = .kalendertage,
        alreadyPaidUZBrutto: Double = 0.0,
        alreadyPaidWRBrutto: Double = 0.0,
        szVerlustBeiEntlassung: Bool = true,
        includeUrlaubsersatzleistung: Bool = true,
        urlaubsmodell: Urlaubsmodell = .arbeitstage25,
        urlaubsjahrModus: UrlaubsjahrModus = .eintrittsdatum,
        konsumierteUrlaubstage: Double = 0.0,
        alturlaubTage: Double = 0.0
    ) {
        self.eintrittsdatum = eintrittsdatum
        self.stichtag = stichtag
        self.kuendigungsart = kuendigungsart
        self.aliquotierungBasis = aliquotierungBasis
        self.alreadyPaidUZBrutto = alreadyPaidUZBrutto
        self.alreadyPaidWRBrutto = alreadyPaidWRBrutto
        self.szVerlustBeiEntlassung = szVerlustBeiEntlassung
        self.includeUrlaubsersatzleistung = includeUrlaubsersatzleistung
        self.urlaubsmodell = urlaubsmodell
        self.urlaubsjahrModus = urlaubsjahrModus
        self.konsumierteUrlaubstage = konsumierteUrlaubstage
        self.alturlaubTage = alturlaubTage
    }
}

public struct UrlaubsersatzleistungResult: Sendable, Equatable, Codable {
    public let aliquoteTageLaufendesJahr: Double
    public let offeneTageLaufendesJahr: Double
    public let alturlaubTage: Double
    public let gesamtOffeneTage: Double
    public let laufendBrutto: Double
    public let szAnteilBrutto: Double
    public let totalBrutto: Double
    public let svLaufend: Double
    public let svSZ: Double
    public let svTotal: Double
    public let lstLaufend: Double
    public let lstSZBeguenstigt: Double
    public let lstSZUeberhang: Double
    public let lohnsteuerTotal: Double
    public let nettoTotal: Double
    public let svVerlaengerungKalendertage: Int
    public let svEndeDatum: Date

    public init(
        aliquoteTageLaufendesJahr: Double,
        offeneTageLaufendesJahr: Double,
        alturlaubTage: Double,
        gesamtOffeneTage: Double,
        laufendBrutto: Double,
        szAnteilBrutto: Double,
        totalBrutto: Double,
        svLaufend: Double,
        svSZ: Double,
        svTotal: Double,
        lstLaufend: Double,
        lstSZBeguenstigt: Double,
        lstSZUeberhang: Double,
        lohnsteuerTotal: Double,
        nettoTotal: Double,
        svVerlaengerungKalendertage: Int,
        svEndeDatum: Date
    ) {
        self.aliquoteTageLaufendesJahr = aliquoteTageLaufendesJahr
        self.offeneTageLaufendesJahr = offeneTageLaufendesJahr
        self.alturlaubTage = alturlaubTage
        self.gesamtOffeneTage = gesamtOffeneTage
        self.laufendBrutto = laufendBrutto
        self.szAnteilBrutto = szAnteilBrutto
        self.totalBrutto = totalBrutto
        self.svLaufend = svLaufend
        self.svSZ = svSZ
        self.svTotal = svTotal
        self.lstLaufend = lstLaufend
        self.lstSZBeguenstigt = lstSZBeguenstigt
        self.lstSZUeberhang = lstSZUeberhang
        self.lohnsteuerTotal = lohnsteuerTotal
        self.nettoTotal = nettoTotal
        self.svVerlaengerungKalendertage = svVerlaengerungKalendertage
        self.svEndeDatum = svEndeDatum
    }
}

public struct TerminationResult: Sendable, Equatable, Codable {
    public let isValidDateRange: Bool
    public let year: Int
    public let daysInYear: Int
    public let daysEmployedInYear: Int
    public let aliquotFactor: Double
    public let exitMonthWorkedDays: Int
    public let exitMonthTotalDays: Int
    public let exitMonthGross: Double
    public let exitMonthSVBreakdown: SVBreakdown
    public let exitMonthSV: Double
    public let exitMonthMarginalTaxRate: Double
    public let exitMonthLSt: Double
    public let exitMonthNetto: Double
    public let uzAnspruchBrutto: Double
    public let uzClaimSV: Double
    public let uzClaimLSt: Double
    public let uzAnspruchNetto: Double
    public let uzBereitsErhaltenBrutto: Double
    public let uzPaidNetto: Double
    public let uzDifferenzBrutto: Double
    public let wrAnspruchBrutto: Double
    public let wrClaimSV: Double
    public let wrClaimLSt: Double
    public let wrAnspruchNetto: Double
    public let wrBereitsErhaltenBrutto: Double
    public let wrPaidNetto: Double
    public let wrDifferenzBrutto: Double
    public let szDifferenzGesamtBrutto: Double
    public let szClaimNettoTotal: Double
    public let szPaidNettoTotal: Double
    public let szClaimSVTotal: Double
    public let szPaidSVTotal: Double
    public let szDiffKV: Double
    public let szDiffPV: Double
    public let szDiffAV: Double
    public let szDifferenzSV: Double
    public let szClaimLStBeguenstigt: Double
    public let szClaimLStUeberhang: Double
    public let szPaidLStTotal: Double
    public let szDiffLStBeguenstigt: Double
    public let szDiffLStUeberhang: Double
    public let szDifferenzLSt: Double
    public let szDifferenzNetto: Double
    public let ytdLaufendBrutto: Double
    public let kontrollsechstel: Double
    public let kontrollsechstelUeberhang: Double
    public let uel: UrlaubsersatzleistungResult?
    public let endabrechnungBrutto: Double
    public let endabrechnungSV: Double
    public let endabrechnungLSt: Double
    public let endabrechnungNetto: Double
    public let lohnzettelEndabrechnung: LohnzettelBreakdown
    public let hinweise: [String]

    public init(
        isValidDateRange: Bool,
        year: Int,
        daysInYear: Int,
        daysEmployedInYear: Int,
        aliquotFactor: Double,
        exitMonthWorkedDays: Int,
        exitMonthTotalDays: Int,
        exitMonthGross: Double,
        exitMonthSVBreakdown: SVBreakdown,
        exitMonthSV: Double,
        exitMonthMarginalTaxRate: Double,
        exitMonthLSt: Double,
        exitMonthNetto: Double,
        uzAnspruchBrutto: Double,
        uzClaimSV: Double,
        uzClaimLSt: Double,
        uzAnspruchNetto: Double,
        uzBereitsErhaltenBrutto: Double,
        uzPaidNetto: Double,
        uzDifferenzBrutto: Double,
        wrAnspruchBrutto: Double,
        wrClaimSV: Double,
        wrClaimLSt: Double,
        wrAnspruchNetto: Double,
        wrBereitsErhaltenBrutto: Double,
        wrPaidNetto: Double,
        wrDifferenzBrutto: Double,
        szDifferenzGesamtBrutto: Double,
        szClaimNettoTotal: Double,
        szPaidNettoTotal: Double,
        szClaimSVTotal: Double,
        szPaidSVTotal: Double,
        szDiffKV: Double,
        szDiffPV: Double,
        szDiffAV: Double,
        szDifferenzSV: Double,
        szClaimLStBeguenstigt: Double,
        szClaimLStUeberhang: Double,
        szPaidLStTotal: Double,
        szDiffLStBeguenstigt: Double,
        szDiffLStUeberhang: Double,
        szDifferenzLSt: Double,
        szDifferenzNetto: Double,
        ytdLaufendBrutto: Double,
        kontrollsechstel: Double,
        kontrollsechstelUeberhang: Double,
        uel: UrlaubsersatzleistungResult?,
        endabrechnungBrutto: Double,
        endabrechnungSV: Double,
        endabrechnungLSt: Double,
        endabrechnungNetto: Double,
        lohnzettelEndabrechnung: LohnzettelBreakdown,
        hinweise: [String]
    ) {
        self.isValidDateRange = isValidDateRange
        self.year = year
        self.daysInYear = daysInYear
        self.daysEmployedInYear = daysEmployedInYear
        self.aliquotFactor = aliquotFactor
        self.exitMonthWorkedDays = exitMonthWorkedDays
        self.exitMonthTotalDays = exitMonthTotalDays
        self.exitMonthGross = exitMonthGross
        self.exitMonthSVBreakdown = exitMonthSVBreakdown
        self.exitMonthSV = exitMonthSV
        self.exitMonthMarginalTaxRate = exitMonthMarginalTaxRate
        self.exitMonthLSt = exitMonthLSt
        self.exitMonthNetto = exitMonthNetto
        self.uzAnspruchBrutto = uzAnspruchBrutto
        self.uzClaimSV = uzClaimSV
        self.uzClaimLSt = uzClaimLSt
        self.uzAnspruchNetto = uzAnspruchNetto
        self.uzBereitsErhaltenBrutto = uzBereitsErhaltenBrutto
        self.uzPaidNetto = uzPaidNetto
        self.uzDifferenzBrutto = uzDifferenzBrutto
        self.wrAnspruchBrutto = wrAnspruchBrutto
        self.wrClaimSV = wrClaimSV
        self.wrClaimLSt = wrClaimLSt
        self.wrAnspruchNetto = wrAnspruchNetto
        self.wrBereitsErhaltenBrutto = wrBereitsErhaltenBrutto
        self.wrPaidNetto = wrPaidNetto
        self.wrDifferenzBrutto = wrDifferenzBrutto
        self.szDifferenzGesamtBrutto = szDifferenzGesamtBrutto
        self.szClaimNettoTotal = szClaimNettoTotal
        self.szPaidNettoTotal = szPaidNettoTotal
        self.szClaimSVTotal = szClaimSVTotal
        self.szPaidSVTotal = szPaidSVTotal
        self.szDiffKV = szDiffKV
        self.szDiffPV = szDiffPV
        self.szDiffAV = szDiffAV
        self.szDifferenzSV = szDifferenzSV
        self.szClaimLStBeguenstigt = szClaimLStBeguenstigt
        self.szClaimLStUeberhang = szClaimLStUeberhang
        self.szPaidLStTotal = szPaidLStTotal
        self.szDiffLStBeguenstigt = szDiffLStBeguenstigt
        self.szDiffLStUeberhang = szDiffLStUeberhang
        self.szDifferenzLSt = szDifferenzLSt
        self.szDifferenzNetto = szDifferenzNetto
        self.ytdLaufendBrutto = ytdLaufendBrutto
        self.kontrollsechstel = kontrollsechstel
        self.kontrollsechstelUeberhang = kontrollsechstelUeberhang
        self.uel = uel
        self.endabrechnungBrutto = endabrechnungBrutto
        self.endabrechnungSV = endabrechnungSV
        self.endabrechnungLSt = endabrechnungLSt
        self.endabrechnungNetto = endabrechnungNetto
        self.lohnzettelEndabrechnung = lohnzettelEndabrechnung
        self.hinweise = hinweise
    }
}

// MARK: - Monthly Payslip (Gehaltszettel)

/// Complete monthly Austrian payslip (Gehaltszettel) for a given calendar month,
/// including ÜStd.Pauschale Grdl./ZS split, SZ, Vormonate Aufrollung, BV, Resturlaub, and L16 Jahressummen.
public struct MonthlyPayslipResult: Sendable, Equatable, Codable {
    public let year: Int
    public let month: Int
    public let isAfterTermination: Bool
    public let isTerminationMonth: Bool
    public let terminationDate: Date?
    public let workedDaysInMonth: Int
    public let totalDaysInMonth: Int

    // Bezüge (Brutto)
    public let gehaltBrutto: Double
    public let uestPauschaleGrundlohn: Double
    public let uestPauschaleZuschlagFrei: Double
    public let uestPauschaleZuschlagPflichtig: Double
    public let allInUeberzahlung: Double
    public let zulagen68Manuell: Double
    public let steuerfrei26: Double
    public let steuerfrei3Und124: Double
    public let urlaubszuschuss: Double
    public let weihnachtsremuneration: Double
    public let extraBonus: Double
    public let urlaubsersatzleistung: Double
    public let summeBrutto: Double

    // Abzüge
    public let svBeitragLaufend: Double
    public let svBeitragSZ: Double
    public let svBeitragSZVormonate: Double
    public let lstBeitragLaufend: Double
    public let lstBeitragSZ: Double
    public let lstBeitragSZVormonate: Double
    public let summeGesetzlicheAbzuege: Double

    // Netto
    public let summeNetto: Double

    // BV & Urlaub
    public let bvBeitragMonat: Double
    public let bvBeitragVormonate: Double
    public let aliquoterResturlaubTage: Double

    // Jahressummen (kumuliert bis inkl. gewählter Monat bzw. Stichtag)
    public let jahressummen: LohnzettelBreakdown

    public init(
        year: Int,
        month: Int,
        isAfterTermination: Bool,
        isTerminationMonth: Bool,
        terminationDate: Date?,
        workedDaysInMonth: Int,
        totalDaysInMonth: Int,
        gehaltBrutto: Double,
        uestPauschaleGrundlohn: Double,
        uestPauschaleZuschlagFrei: Double,
        uestPauschaleZuschlagPflichtig: Double,
        allInUeberzahlung: Double,
        zulagen68Manuell: Double,
        steuerfrei26: Double,
        steuerfrei3Und124: Double,
        urlaubszuschuss: Double,
        weihnachtsremuneration: Double,
        extraBonus: Double,
        urlaubsersatzleistung: Double,
        summeBrutto: Double,
        svBeitragLaufend: Double,
        svBeitragSZ: Double,
        svBeitragSZVormonate: Double,
        lstBeitragLaufend: Double,
        lstBeitragSZ: Double,
        lstBeitragSZVormonate: Double,
        summeGesetzlicheAbzuege: Double,
        summeNetto: Double,
        bvBeitragMonat: Double,
        bvBeitragVormonate: Double,
        aliquoterResturlaubTage: Double,
        jahressummen: LohnzettelBreakdown
    ) {
        self.year = year
        self.month = month
        self.isAfterTermination = isAfterTermination
        self.isTerminationMonth = isTerminationMonth
        self.terminationDate = terminationDate
        self.workedDaysInMonth = workedDaysInMonth
        self.totalDaysInMonth = totalDaysInMonth
        self.gehaltBrutto = gehaltBrutto
        self.uestPauschaleGrundlohn = uestPauschaleGrundlohn
        self.uestPauschaleZuschlagFrei = uestPauschaleZuschlagFrei
        self.uestPauschaleZuschlagPflichtig = uestPauschaleZuschlagPflichtig
        self.allInUeberzahlung = allInUeberzahlung
        self.zulagen68Manuell = zulagen68Manuell
        self.steuerfrei26 = steuerfrei26
        self.steuerfrei3Und124 = steuerfrei3Und124
        self.urlaubszuschuss = urlaubszuschuss
        self.weihnachtsremuneration = weihnachtsremuneration
        self.extraBonus = extraBonus
        self.urlaubsersatzleistung = urlaubsersatzleistung
        self.summeBrutto = summeBrutto
        self.svBeitragLaufend = svBeitragLaufend
        self.svBeitragSZ = svBeitragSZ
        self.svBeitragSZVormonate = svBeitragSZVormonate
        self.lstBeitragLaufend = lstBeitragLaufend
        self.lstBeitragSZ = lstBeitragSZ
        self.lstBeitragSZVormonate = lstBeitragSZVormonate
        self.summeGesetzlicheAbzuege = summeGesetzlicheAbzuege
        self.summeNetto = summeNetto
        self.bvBeitragMonat = bvBeitragMonat
        self.bvBeitragVormonate = bvBeitragVormonate
        self.aliquoterResturlaubTage = aliquoterResturlaubTage
        self.jahressummen = jahressummen
    }
}
