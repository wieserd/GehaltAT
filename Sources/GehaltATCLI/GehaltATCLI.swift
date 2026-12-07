import Foundation
import GehaltATCore
import GehaltATUI

#if os(macOS)
import AppKit
#endif

private enum CLIMode: String {
    case gehaltszettel
    case bruttoNetto = "brutto-netto"
    case kuendigung
    case alle
}

@main
struct GehaltATCLI {
    @MainActor
    static func main() {
        let args = Array(CommandLine.arguments.dropFirst())
        if args.contains("--help") || args.contains("-h") {
            printHelp()
            return
        }

        do {
            let parsed = try parseArguments(args)
            run(parsed)
        } catch {
            fputs("Fehler: \(error)\n\n", stderr)
            printHelp()
            Foundation.exit(1)
        }
    }

    // MARK: - Parsed Config

    private struct ParsedCLI {
        var mode: CLIMode
        var salaryInput: SalaryInput
        var terminationInput: TerminationInput
        var month: Int
        var year: Int
        var considerTermination: Bool
        var pdfPath: String?
    }

    private enum CLIError: Error, CustomStringConvertible {
        case message(String)
        var description: String {
            switch self { case .message(let m): return m }
        }
    }

    private static func parseDouble(_ raw: String, flag: String) throws -> Double {
        let normalized = raw.replacingOccurrences(of: ",", with: ".")
        guard let val = Double(normalized) else {
            throw CLIError.message("Ungültige Zahl für \(flag): '\(raw)'")
        }
        return val
    }

    private static func parseInt(_ raw: String, flag: String) throws -> Int {
        guard let val = Int(raw) else {
            throw CLIError.message("Ungültige Ganzzahl für \(flag): '\(raw)'")
        }
        return val
    }

    private static func parseDate(_ raw: String, flag: String) throws -> Date {
        let tz = TimeZone(identifier: "Europe/Vienna") ?? .current
        let formats = ["yyyy-MM-dd", "dd.MM.yyyy"]
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = tz
        for fmt in formats {
            df.dateFormat = fmt
            if let d = df.date(from: raw) {
                return d
            }
        }
        throw CLIError.message("Ungültiges Datum für \(flag): '\(raw)' (erwartet YYYY-MM-DD oder DD.MM.YYYY)")
    }

    private static func parseBundesland(_ raw: String) throws -> Bundesland {
        switch raw.lowercased() {
        case "wien", "w": return .wien
        case "noe", "nö", "niederoesterreich", "niederösterreich": return .niederoesterreich
        case "ooe", "oö", "oberoesterreich", "oberösterreich": return .oberoesterreich
        case "stmk", "steiermark": return .steiermark
        case "tirol", "t": return .tirol
        case "ktn", "kaernten", "kärnten": return .kaernten
        case "sbg", "salzburg": return .salzburg
        case "vbg", "vorarlberg": return .vorarlberg
        case "bgld", "burgenland": return .burgenland
        default:
            throw CLIError.message("Unbekanntes Bundesland: '\(raw)'")
        }
    }

    private static func parsePendler(_ raw: String) throws -> PendlerpauschaleTyp {
        switch raw.lowercased() {
        case "keine", "none": return .keine
        case "klein20", "klein20bis40": return .klein20bis40
        case "klein40", "klein40bis60": return .klein40bis60
        case "klein60", "kleinueber60": return .kleinUeber60
        case "gross2", "groß2", "gross2bis20": return .gross2bis20
        case "gross20", "groß20", "gross20bis40": return .gross20bis40
        case "gross40", "groß40", "gross40bis60": return .gross40bis60
        case "gross60", "groß60", "grossueber60": return .grossUeber60
        default:
            throw CLIError.message("Unbekanntes Pendlerpauschale: '\(raw)'")
        }
    }

    private static func parseAdjustment(_ raw: String) throws -> SalaryAdjustment {
        let parts = raw.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 2, parts.count <= 4 else {
            throw CLIError.message("Ungültiges Format für --anpassung: '\(raw)' (erwartet Monat:Brutto[:UEP[:Bezeichnung]])")
        }
        let month = try parseInt(parts[0], flag: "--anpassung (Monat)")
        let gross = try parseDouble(parts[1], flag: "--anpassung (Brutto)")
        let uep: Double? = (parts.count >= 3 && !parts[2].isEmpty) ? try parseDouble(parts[2], flag: "--anpassung (UEP)") : nil
        let label = (parts.count >= 4 && !parts[3].isEmpty) ? parts[3] : "Gehaltsanpassung"
        return SalaryAdjustment(effectiveMonth: month, newGrossMonthly: gross, newUeberstundenpauschale: uep, bezeichnung: label)
    }

    private static func parseArguments(_ args: [String]) throws -> ParsedCLI {
        var salary = SalaryInput()

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        let defaultEntry = cal.date(from: DateComponents(year: 2025, month: 1, day: 1))!
        let defaultExit = cal.date(from: DateComponents(year: 2026, month: 6, day: 30))!
        var termination = TerminationInput(eintrittsdatum: defaultEntry, stichtag: defaultExit)

        var explicitMode: CLIMode? = nil
        var explicitModell = false
        var explicitMonth: Int? = nil
        var explicitYear: Int? = nil
        var considerTermination = false
        var pdfPath: String? = nil

        var idx = 0
        func nextValue(for flag: String) throws -> String {
            idx += 1
            guard idx < args.count else {
                throw CLIError.message("Fehlender Wert nach \(flag)")
            }
            return args[idx]
        }

        while idx < args.count {
            let flag = args[idx]
            switch flag {
            case "--mode":
                let val = try nextValue(for: flag).lowercased()
                guard let m = CLIMode(rawValue: val) else {
                    throw CLIError.message("Unbekannter Modus '\(val)' (erlaubt: gehaltszettel, brutto-netto, kuendigung, alle)")
                }
                explicitMode = m
            case "--brutto":
                salary.grossMonthly = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--modell":
                explicitModell = true
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "normal", "grundgehalt": salary.gehaltsmodell = .normal
                case "uep", "üp", "ueberstundenpauschale": salary.gehaltsmodell = .ueberstundenpauschale
                case "allin", "all-in": salary.gehaltsmodell = .allIn
                default: throw CLIError.message("Unbekanntes Modell '\(val)' (normal, uep, allin)")
                }
            case "--uep":
                salary.ueberstundenpauschaleMonat = try parseDouble(try nextValue(for: flag), flag: flag)
                if !explicitModell { salary.gehaltsmodell = .ueberstundenpauschale }
            case "--allin-grundgehalt":
                salary.allInGrundgehaltMonat = try parseDouble(try nextValue(for: flag), flag: flag)
                if !explicitModell { salary.gehaltsmodell = .allIn }
            case "--ueberstunden":
                salary.pauschalierteUeberstunden = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--teiler":
                salary.ueberstundenTeiler = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--no-auto-68":
                salary.autoExtractParagraph68Abs2 = false
            case "--uep-in-sz":
                salary.uepInSonderzahlungen = true
            case "--bundesland":
                salary.bundesland = try parseBundesland(try nextValue(for: flag))
            case "--zulagen68":
                salary.zulagenZuschlaege68ManuellMonat = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--steuerfrei26":
                salary.steuerfrei26Monat = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--steuerfrei3":
                salary.steuerfrei3Und124Monat = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--steuerfrei3-sv":
                salary.steuerfrei3Und124SVPflichtig = true
            case "--bezuege67-38":
                salary.bezuege67Abs3Bis8Jahr = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--sachbezug":
                salary.sachbezugMonthly = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--pendler":
                salary.pendlerpauschale = try parsePendler(try nextValue(for: flag))
            case "--pendler-km":
                salary.pendlerKm = try parseInt(try nextValue(for: flag), flag: flag)
            case "--kinder-u18":
                salary.kinderUnter18 = try parseInt(try nextValue(for: flag), flag: flag)
            case "--kinder-ab18":
                salary.kinderAb18 = try parseInt(try nextValue(for: flag), flag: flag)
            case "--fb-halb":
                salary.familienbonusHalb = true
            case "--avab":
                salary.alleinverdienerOderErzieher = true
            case "--uz-monat":
                salary.uzPayoutMonth = try parseInt(try nextValue(for: flag), flag: flag)
            case "--wr-monat":
                salary.wrPayoutMonth = try parseInt(try nextValue(for: flag), flag: flag)
            case "--uz-brutto":
                salary.customUZBrutto = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--wr-brutto":
                salary.customWRBrutto = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--bonus":
                salary.extraBonusBrutto = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--anpassung":
                salary.gehaltsanpassungen.append(try parseAdjustment(try nextValue(for: flag)))
            case "--sz-modus":
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "faelligkeit", "fälligkeit", "faelligkeitsprinzip": salary.szBemessungsModus = .faelligkeitsprinzip
                case "misch", "mischberechnung": salary.szBemessungsModus = .mischberechnung
                default: throw CLIError.message("Unbekannter SZ-Modus '\(val)' (faelligkeit, misch)")
                }
            case "--eintritt":
                termination.eintrittsdatum = try parseDate(try nextValue(for: flag), flag: flag)
            case "--austritt":
                termination.stichtag = try parseDate(try nextValue(for: flag), flag: flag)
                considerTermination = true
            case "--kuendigungsart":
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "dn", "dienstnehmer": termination.kuendigungsart = .dienstnehmerKuendigung
                case "dg", "dienstgeber": termination.kuendigungsart = .dienstgeberKuendigung
                case "einvernehmlich": termination.kuendigungsart = .einvernehmlicheLoesung
                case "entlassung": termination.kuendigungsart = .begruendeteEntlassung
                default: throw CLIError.message("Unbekannte Kündigungsart '\(val)' (dn, dg, einvernehmlich, entlassung)")
                }
            case "--aliquot":
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "kalendertage": termination.aliquotierungBasis = .kalendertage
                case "zwoelftel", "zwölftel", "monate": termination.aliquotierungBasis = .monateZwoelftel
                default: throw CLIError.message("Unbekannte Aliquotierung '\(val)' (kalendertage, zwoelftel)")
                }
            case "--erhalten-uz":
                termination.alreadyPaidUZBrutto = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--erhalten-wr":
                termination.alreadyPaidWRBrutto = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--no-uel":
                termination.includeUrlaubsersatzleistung = false
            case "--urlaubsmodell":
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "at25", "25": termination.urlaubsmodell = .arbeitstage25
                case "wt30", "30": termination.urlaubsmodell = .werktage30
                default: throw CLIError.message("Unbekanntes Urlaubsmodell '\(val)' (at25, wt30)")
                }
            case "--urlaubsjahr":
                let val = try nextValue(for: flag).lowercased()
                switch val {
                case "eintritt", "eintrittsdatum": termination.urlaubsjahrModus = .eintrittsdatum
                case "kalenderjahr": termination.urlaubsjahrModus = .kalenderjahr
                default: throw CLIError.message("Unbekannter Urlaubsjahr-Modus '\(val)' (eintritt, kalenderjahr)")
                }
            case "--urlaub-konsumiert":
                termination.konsumierteUrlaubstage = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--alturlaub":
                termination.alturlaubTage = try parseDouble(try nextValue(for: flag), flag: flag)
            case "--monat":
                explicitMonth = min(12, max(1, try parseInt(try nextValue(for: flag), flag: flag)))
            case "--jahr":
                explicitYear = try parseInt(try nextValue(for: flag), flag: flag)
            case "--pdf":
                pdfPath = try nextValue(for: flag)
            default:
                throw CLIError.message("Unbekannter Parameter: '\(flag)'")
            }
            idx += 1
        }

        let exitYear = cal.component(.year, from: termination.stichtag)
        let exitMonth = cal.component(.month, from: termination.stichtag)
        let finalYear = explicitYear ?? (considerTermination ? exitYear : 2026)
        let finalMonth = explicitMonth ?? (considerTermination ? exitMonth : 6)
        let finalMode: CLIMode = explicitMode ?? (considerTermination ? .alle : .gehaltszettel)

        return ParsedCLI(
            mode: finalMode,
            salaryInput: salary,
            terminationInput: termination,
            month: finalMonth,
            year: finalYear,
            considerTermination: considerTermination,
            pdfPath: pdfPath
        )
    }

    // MARK: - Execution & Output

    @MainActor
    private static func run(_ cfg: ParsedCLI) {
        let vm = SalaryViewModel()
        vm.salaryInput = cfg.salaryInput
        vm.terminationInput = cfg.terminationInput
        vm.payslipMonth = cfg.month
        vm.payslipConsiderTermination = cfg.considerTermination

        let calc = vm.calculator
        let payslip = calc.calculateMonthlyPayslip(
            salaryInput: cfg.salaryInput,
            terminationInput: cfg.terminationInput,
            year: cfg.year,
            month: cfg.month,
            considerTermination: cfg.considerTermination
        )

        switch cfg.mode {
        case .gehaltszettel:
            printGehaltszettel(payslip, vm: vm)
        case .bruttoNetto:
            printBruttoNetto(vm.annualResult, vm: vm)
        case .kuendigung:
            printKuendigung(vm.terminationResult, vm: vm)
        case .alle:
            if cfg.considerTermination {
                printGehaltszettel(payslip, vm: vm)
                print("")
                printKuendigung(vm.terminationResult, vm: vm)
            } else {
                printBruttoNetto(vm.annualResult, vm: vm)
                print("")
                printGehaltszettel(payslip, vm: vm)
            }
        }

        if let pdfPath = cfg.pdfPath {
            #if os(macOS)
            _ = NSApplication.shared
            #endif
            if let data = PayslipPDFExporter.renderPDFData(payslip: payslip, viewModel: vm) {
                let url = URL(fileURLWithPath: (pdfPath as NSString).expandingTildeInPath)
                do {
                    try FileManager.default.createDirectory(
                        at: url.deletingLastPathComponent(),
                        withIntermediateDirectories: true
                    )
                    try data.write(to: url, options: .atomic)
                    print("\nPDF erfolgreich erstellt: \(url.path) (\(data.count) Bytes)")
                } catch {
                    fputs("Fehler beim Schreiben der PDF-Datei: \(error)\n", stderr)
                    Foundation.exit(1)
                }
            } else {
                fputs("Fehler: PDF-Daten konnten nicht gerendert werden.\n", stderr)
                Foundation.exit(1)
            }
        }
    }

    // MARK: - Formatting Helpers

    private static func row(_ label: String, _ value: String) {
        let paddedLabel = label.padding(toLength: 42, withPad: " ", startingAt: 0)
        let paddedValue = String(repeating: " ", count: max(0, 18 - value.count)) + value
        print("  \(paddedLabel) \(paddedValue)")
    }

    private static func header(_ title: String) {
        print(String(repeating: "=", count: 64))
        print("  \(title)")
        print(String(repeating: "=", count: 64))
    }

    private static func subheader(_ title: String) {
        print("\n--- \(title) " + String(repeating: "-", count: max(4, 58 - title.count)))
    }

    @MainActor
    private static func signedOrPlain(_ value: Double, vm: SalaryViewModel) -> String {
        value < -0.005 ? "-\(vm.eur(abs(value)))" : vm.eur(value)
    }

    @MainActor
    private static func printGehaltszettel(_ p: MonthlyPayslipResult, vm: SalaryViewModel) {
        let mTitle = "\(SalaryViewModel.monthName(p.month)) \(p.year)"
        var title = "GEHALTSZETTEL \(mTitle) (\(vm.salaryInput.bundesland.displayName), \(vm.salaryInput.gehaltsmodell.displayName))"
        if p.isTerminationMonth, let d = p.terminationDate {
            title += " · ENDABRECHNUNG per \(vm.shortDate(d))"
        }
        header(title)

        if p.isAfterTermination {
            print("  Hinweis: Monat liegt nach dem Austrittsdatum. Keine laufende Abrechnung.")
        } else {
            subheader("Bezüge (Brutto)")
            row("Gehalt (brutto)", vm.eur(p.gehaltBrutto))
            if p.uestPauschaleGrundlohn > 0 || p.uestPauschaleZuschlagPflichtig > 0 || vm.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                row("ÜStd.Pauschale Grdl.", vm.eur(p.uestPauschaleGrundlohn))
                row("ÜStd.Pauschale ZS pfl.", vm.eur(p.uestPauschaleZuschlagPflichtig))
                if p.uestPauschaleZuschlagFrei > 0 {
                    row("ÜStd.Pauschale ZS frei (§ 68 Abs. 2)", vm.eur(p.uestPauschaleZuschlagFrei))
                }
            }
            if p.allInUeberzahlung > 0 { row("All-In Überzahlung", vm.eur(p.allInUeberzahlung)) }
            if p.zulagen68Manuell != 0 { row("Zulagen, Zuschläge § 68 EStG", vm.eur(p.zulagen68Manuell)) }
            if p.steuerfrei26 != 0 { row("Steuerfrei § 26 EStG", vm.eur(p.steuerfrei26)) }
            if p.steuerfrei3Und124 != 0 { row("Steuerfrei § 3 und § 124 EStG", vm.eur(p.steuerfrei3Und124)) }
            row("Urlaubszuschuss", signedOrPlain(p.urlaubszuschuss, vm: vm))
            if p.weihnachtsremuneration != 0 { row("Weihnachtsremuneration", signedOrPlain(p.weihnachtsremuneration, vm: vm)) }
            if p.extraBonus != 0 { row("Prämie / Bonus", vm.eur(p.extraBonus)) }
            if p.urlaubsersatzleistung != 0 { row("Urlaubsersatzleistung", vm.eur(p.urlaubsersatzleistung)) }
            row("Summe brutto", vm.eur(p.summeBrutto))

            subheader("Abzüge")
            row("SV-Beitrag lfd.", vm.eur(p.svBeitragLaufend))
            row("SV Beitrag SZ", vm.eur(p.svBeitragSZ))
            row("SV Beitrag SZ Vormonate", signedOrPlain(p.svBeitragSZVormonate, vm: vm))
            row("LSt-Beitrag lfd.", vm.eur(p.lstBeitragLaufend))
            if p.lstBeitragSZ != 0 { row("LSt Beitrag SZ", vm.eur(p.lstBeitragSZ)) }
            row("LSt Beitrag SZ Vormonate", signedOrPlain(p.lstBeitragSZVormonate, vm: vm))
            row("Summe gesetzliche Abzüge", vm.eur(p.summeGesetzlicheAbzuege))

            subheader("Auszahlung")
            row("Summe netto", vm.eur(p.summeNetto))

            subheader("Betriebliche Vorsorge & Urlaub")
            row("BV Beitrag", vm.eur(p.bvBeitragMonat))
            row("BV Beitrag Vormonate", vm.eur(p.bvBeitragVormonate))
            row("Aliquoter Resturlaub", "\(vm.daysFormat(p.aliquoterResturlaubTage)) Tage")
        }

        let j = p.jahressummen
        subheader("Jahressummen (kumuliert bis \(mTitle))")
        row("Bezüge ohne § 26 EStG / Entgelt", vm.eur(j.bezuegeOhne26Entgelt))
        row("Zulagen, Zuschläge § 68 EStG", vm.eur(j.zulagenZuschlaege68))
        row("Steuerfrei § 26 EStG", vm.eur(j.steuerfrei26))
        row("Steuerfrei § 3 und § 124 EStG", vm.eur(j.steuerfrei3Und124))
        row("SV-Beitrag lfd.", vm.eur(j.svBeitragLaufend))
        row("LSt-Beitrag lfd.", vm.eur(j.lstBeitragLaufend))
        row("Bezüge § 67 (1, 2) EStG", vm.eur(j.bezuege67Abs1Und2))
        row("Jahressechstel", vm.eur(j.jahressechstel))
        row("Überhang § 67 (1, 2) EStG", vm.eur(j.ueberhang67Abs1Und2))
        row("Bezüge § 67 (3-8) EStG", vm.eur(j.bezuege67Abs3Bis8))
        row("SV Beitrag SZ", vm.eur(j.svBeitragSZ))
        row("LSt Beitrag SZ", vm.eur(j.lstBeitragSZ))
    }

    @MainActor
    private static func printBruttoNetto(_ res: AnnualPayrollResult, vm: SalaryViewModel) {
        header("BRUTTO-NETTO JAHRESÜBERSICHT 2026 (\(vm.salaryInput.bundesland.displayName))")
        let m = res.monthly
        let sz = res.sonderzahlungen

        subheader("Laufend & Sonderzahlungen (Brutto / Netto)")
        row("Monat (Jän) Brutto / Netto", "\(vm.eur(m.grossCash)) / \(vm.eur(m.netto))")
        if res.hasMidYearAdjustments, let dec = res.monthlyBreakdown.last {
            row("Monat (Dez) Brutto / Netto", "\(vm.eur(dec.grossCash)) / \(vm.eur(dec.netto))")
        }
        row("13. Gehalt (UZ) Brutto / Netto", "\(vm.eur(sz.urlaubszuschuss.gross)) / \(vm.eur(sz.urlaubszuschuss.netto))")
        row("14. Gehalt (WR) Brutto / Netto", "\(vm.eur(sz.weihnachtsremuneration.gross)) / \(vm.eur(sz.weihnachtsremuneration.netto))")

        subheader("Jahressummen")
        row("Jahresbrutto gesamt", vm.eur(res.annualGrossCash))
        row("Sozialversicherung gesamt", "-\(vm.eur(res.annualSV))")
        row("Lohnsteuer gesamt", "-\(vm.eur(res.annualLohnsteuer))")
        if res.estimatedANVRefund > 0 {
            row("Geschätzte ANV-Steuergutschrift", "+\(vm.eur(res.estimatedANVRefund))")
        }
        row("Endbetrag Jahresnetto", vm.eur(res.annualNetto))
    }

    @MainActor
    private static func printKuendigung(_ t: TerminationResult, vm: SalaryViewModel) {
        header("KÜNDIGUNG ZUM STICHTAG – ENDABRECHNUNG")
        guard t.isValidDateRange else {
            print("  Fehler: Austrittsdatum liegt vor Eintrittsdatum.")
            return
        }

        subheader("Aliquotierung & Positionen")
        row("Kalendertage im Austrittsjahr", "\(t.daysEmployedInYear) / \(t.daysInYear) (\(vm.pct(t.aliquotFactor)))")
        row("Austrittsmonat (\(t.exitMonthWorkedDays)/\(t.exitMonthTotalDays) Tage) Brutto", vm.eur(t.exitMonthGross))
        row("Austrittsmonat Netto", vm.eur(t.exitMonthNetto))
        row("13. Gehalt Anspruch Brutto / Netto", "\(vm.eur(t.uzAnspruchBrutto)) / \(vm.eur(t.uzAnspruchNetto))")
        row("14. Gehalt Anspruch Brutto / Netto", "\(vm.eur(t.wrAnspruchBrutto)) / \(vm.eur(t.wrAnspruchNetto))")
        row("SZ Anspruch Netto (Soll)", vm.eur(t.szClaimNettoTotal))
        row("SZ bereits erhalten Netto (Ist)", vm.eur(t.szPaidNettoTotal))
        row("Sonderzahlungs-Differenz Netto", vm.signedEur(t.szDifferenzNetto))
        if let uel = t.uel {
            row("Urlaubsersatzleistung (\(vm.daysFormat(uel.gesamtOffeneTage)) T.) Brutto", vm.eur(uel.totalBrutto))
            row("Urlaubsersatzleistung Netto", vm.eur(uel.nettoTotal))
            row("SV-Verlängerung", "+\(uel.svVerlaengerungKalendertage) Tage (bis \(vm.shortDate(uel.svEndeDatum)))")
        }

        subheader("Sozialversicherung gesamt – Aufschlüsselung")
        row("SV laufend (Austrittsmonat)", "-\(vm.eur(t.exitMonthSV))")
        row("SV Sonderzahlungen (Differenz)", vm.signedEur(-t.szDifferenzSV))
        if let uel = t.uel, uel.svTotal > 0 {
            row("SV UEL (lfd. + SZ)", "-\(vm.eur(uel.svTotal))")
        }
        row("Sozialversicherung gesamt", "-\(vm.eur(t.endabrechnungSV))")

        subheader("Lohnsteuer gesamt – Aufschlüsselung")
        row("LSt laufend (Austrittsmonat)", "-\(vm.eur(t.exitMonthLSt))")
        row("LSt SZ § 67 (1) begünstigt (Diff)", vm.signedEur(-t.szDiffLStBeguenstigt))
        row("LSt Kontrollsechstel-Überhang (Diff)", vm.signedEur(-t.szDiffLStUeberhang))
        if let uel = t.uel, uel.lohnsteuerTotal > 0 {
            row("LSt UEL (lfd. + SZ)", "-\(vm.eur(uel.lohnsteuerTotal))")
        }
        row("Lohnsteuer gesamt", "-\(vm.eur(t.endabrechnungLSt))")

        subheader("Endergebnis")
        row("Endabrechnung Brutto gesamt", vm.eur(t.endabrechnungBrutto))
        row("Endbetrag Netto (Endabrechnung)", vm.eur(t.endabrechnungNetto))
    }

    private static func printHelp() {
        print("""
        gehalt-at — Österreichischer Gehalts-, Endabrechnungs- & Gehaltszettel-Rechner (2026)

        AUFRUF:
          gehalt-at [Optionen]

        WICHTIGSTE OPTIONEN:
          --mode <gehaltszettel|brutto-netto|kuendigung|alle>
          --monat <1..12>                     Abrechnungsmonat (Standard: 6 bzw. Austrittsmonat)
          --jahr <JJJJ>                       Abrechnungsjahr (Standard: 2026)
          --pdf <Pfad.pdf>                    Gehaltszettel zusätzlich als DIN-A4 PDF speichern

          --brutto <Betrag>                   Grundgehalt brutto/Monat (Standard: 3500)
          --modell <normal|uep|allin>         Gehaltsmodell
          --uep <Betrag>                      Überstundenpauschale €/Monat (aktiviert uep)
          --allin-grundgehalt <Betrag>        KV-Grundgehalt bei All-In (aktiviert allin)
          --ueberstunden <Std>                Pauschalierte/geleistete ÜStd./Mo (für § 68 Abs. 2)
          --teiler <Zahl>                     Überstundenteiler (Standard: 167)
          --no-auto-68                        Keine automatische § 68 Abs. 2 Herausrechnung
          --uep-in-sz                         ÜP auch in 13./14. Gehalt einrechnen
          --bundesland <wien|noe|ooe|stmk|tirol|ktn|sbg|vbg|bgld>

          --zulagen68 <Betrag>                Manuelle § 68 Zulagen €/Monat (SFN/SEG)
          --steuerfrei26 <Betrag>             Steuerfrei § 26 €/Monat (Diäten, km-Geld)
          --steuerfrei3 <Betrag>              Steuerfrei § 3 / § 124 €/Monat
          --steuerfrei3-sv                    § 3 / § 124 ist SV-pflichtig (z.B. Mitarbeiterprämie)
          --bezuege67-38 <Betrag>             Bezüge § 67 (3-8) €/Jahr
          --sachbezug <Betrag>                Sachbezug €/Monat
          --pendler <keine|klein20|klein40|klein60|gross2|gross20|gross40|gross60>
          --pendler-km <km>                   Einfache Fahrtstrecke für Pendlereuro (6 €/km)
          --kinder-u18 <Anz>                  Familienbonus Plus Kinder < 18
          --kinder-ab18 <Anz>                 Familienbonus Plus Kinder >= 18
          --fb-halb / --avab                  Halber Familienbonus / AVAB-AEAB

          --anpassung <Monat:Brutto[:UEP[:Name]]>  Unterjährige Gehaltsanpassung (mehrfach möglich)
          --sz-modus <faelligkeit|misch>      13./14. Bemessung bei unterjähriger Anpassung
          --uz-monat <1..12> / --wr-monat <1..12>
          --uz-brutto <B> / --wr-brutto <B> / --bonus <B>

          --eintritt <YYYY-MM-DD|DD.MM.YYYY>  Eintrittsdatum
          --austritt <YYYY-MM-DD|DD.MM.YYYY>  Austrittsdatum (aktiviert Endabrechnung)
          --kuendigungsart <dn|dg|einvernehmlich|entlassung>
          --aliquot <kalendertage|zwoelftel>
          --erhalten-uz <B> / --erhalten-wr <B>
          --no-uel                            Keine Urlaubsersatzleistung
          --urlaubsmodell <at25|wt30>         25 AT (Teiler 22) oder 30 WT (Teiler 26)
          --urlaubsjahr <eintritt|kalenderjahr>
          --urlaub-konsumiert <Tage>          Verbrauchte Urlaubstage im laufenden Urlaubsjahr
          --alturlaub <Tage>                  Resturlaub aus Vorjahren

        BEISPIEL:
          gehalt-at --brutto 3500 --uep 600 --ueberstunden 10 --bundesland wien \\
            --eintritt 2025-01-01 --austritt 2026-06-30 --erhalten-uz 3500 \\
            --urlaub-konsumiert 5 --pdf ~/Desktop/Gehaltszettel_Juni_2026.pdf
        """)
    }
}
