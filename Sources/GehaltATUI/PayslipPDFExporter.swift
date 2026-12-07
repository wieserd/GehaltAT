import SwiftUI
import CoreGraphics
import GehaltATCore

#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif

@MainActor
public enum PayslipPDFExporter {
    public static func renderPDFData(payslip: MonthlyPayslipResult, viewModel: SalaryViewModel) -> Data? {
        let pageWidth: CGFloat = 595.0
        let minPageHeight: CGFloat = 842.0

        let mutableData = NSMutableData()
        guard let consumer = CGDataConsumer(data: mutableData as CFMutableData) else {
            return nil
        }

        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: minPageHeight)
        guard let pdfContext = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else {
            return nil
        }

        let printView = PrintablePayslipView(payslip: payslip, viewModel: viewModel)
            .frame(width: pageWidth)
            .fixedSize(horizontal: false, vertical: true)

        let renderer = ImageRenderer(content: printView)
        renderer.scale = 2.0
        renderer.render { size, renderInContext in
            var pageBox = CGRect(x: 0, y: 0, width: pageWidth, height: max(minPageHeight, size.height))
            pdfContext.beginPage(mediaBox: &pageBox)
            if size.height < pageBox.height {
                pdfContext.translateBy(x: 0, y: pageBox.height - size.height)
            }
            renderInContext(pdfContext)
            pdfContext.endPage()
        }

        pdfContext.closePDF()
        return mutableData as Data
    }

    #if os(macOS)
    @discardableResult
    public static func saveWithPanel(payslip: MonthlyPayslipResult, viewModel: SalaryViewModel) -> URL? {
        guard let pdfData = renderPDFData(payslip: payslip, viewModel: viewModel) else {
            return nil
        }

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.title = "Gehaltszettel als PDF speichern"
        panel.nameFieldStringValue = defaultFilename(for: payslip)

        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }

        do {
            try pdfData.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    @discardableResult
    public static func exportAndOpenInPreview(payslip: MonthlyPayslipResult, viewModel: SalaryViewModel) -> URL? {
        guard let pdfData = renderPDFData(payslip: payslip, viewModel: viewModel) else {
            return nil
        }

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(defaultFilename(for: payslip))
        do {
            try pdfData.write(to: url, options: .atomic)
            NSWorkspace.shared.open(url)
            return url
        } catch {
            return nil
        }
    }
    #endif

    public static func defaultFilename(for payslip: MonthlyPayslipResult) -> String {
        String(format: "Gehaltszettel_%d_%02d.pdf", payslip.year, payslip.month)
    }
}

/// Clean DIN-A4 black-on-white print representation of an Austrian monthly payslip.
struct PrintablePayslipView: View {
    let payslip: MonthlyPayslipResult
    @ObservedObject var viewModel: SalaryViewModel

    private var monthTitle: String {
        "\(SalaryViewModel.monthName(payslip.month)) \(String(payslip.year))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("GEHALTSZETTEL / MONATSABRECHNUNG")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.black)
                    Text("Abrechnungszeitraum: \(monthTitle) · Bundesland: \(viewModel.salaryInput.bundesland.displayName) · \(viewModel.salaryInput.gehaltsmodell.displayName)")
                        .font(.system(size: 9.5))
                        .foregroundStyle(Color(white: 0.3))
                }
                Spacer()
                if payslip.isTerminationMonth, let exitDate = payslip.terminationDate {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("ENDABRECHNUNG")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(.red)
                        Text("Austritt: \(viewModel.shortDate(exitDate)) (\(payslip.workedDaysInMonth)/\(payslip.totalDaysInMonth) Tage)")
                            .font(.system(size: 8.5))
                            .foregroundStyle(Color(white: 0.3))
                    }
                    .padding(6)
                    .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.red.opacity(0.6), lineWidth: 1))
                }
            }

            Divider().background(Color.black)

            // 1. Bezüge
            printSection(title: "Bezüge (Brutto)") {
                printRow("Gehalt (brutto)", value: viewModel.eur(payslip.gehaltBrutto))
                if payslip.uestPauschaleGrundlohn > 0 || viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                    printRow("ÜStd.Pauschale Grdl.", value: viewModel.eur(payslip.uestPauschaleGrundlohn))
                    printRow("ÜStd.Pauschale ZS pfl.", value: viewModel.eur(payslip.uestPauschaleZuschlagPflichtig))
                    if payslip.uestPauschaleZuschlagFrei > 0 {
                        printRow("ÜStd.Pauschale ZS frei (§ 68 Abs. 2)", value: viewModel.eur(payslip.uestPauschaleZuschlagFrei))
                    }
                }
                if payslip.allInUeberzahlung > 0 {
                    printRow("All-In Überzahlung", value: viewModel.eur(payslip.allInUeberzahlung))
                }
                if payslip.zulagen68Manuell != 0 {
                    printRow("Zulagen, Zuschläge § 68 EStG", value: viewModel.eur(payslip.zulagen68Manuell))
                }
                if payslip.steuerfrei26 != 0 {
                    printRow("Steuerfrei § 26 EStG", value: viewModel.eur(payslip.steuerfrei26))
                }
                if payslip.steuerfrei3Und124 != 0 {
                    printRow("Steuerfrei § 3 und § 124 EStG", value: viewModel.eur(payslip.steuerfrei3Und124))
                }
                printRow("Urlaubszuschuss", value: viewModel.signedEurIfNegative(payslip.urlaubszuschuss))
                if payslip.weihnachtsremuneration != 0 {
                    printRow("Weihnachtsremuneration", value: viewModel.signedEurIfNegative(payslip.weihnachtsremuneration))
                }
                if payslip.extraBonus != 0 {
                    printRow("Prämie / Bonus", value: viewModel.eur(payslip.extraBonus))
                }
                if payslip.urlaubsersatzleistung != 0 {
                    printRow("Urlaubsersatzleistung", value: viewModel.eur(payslip.urlaubsersatzleistung))
                }
                Divider()
                printRow("Summe brutto", value: viewModel.eur(payslip.summeBrutto), isBold: true)
            }

            // 2. Abzüge
            printSection(title: "Abzüge") {
                printRow("SV-Beitrag lfd.", value: viewModel.eur(payslip.svBeitragLaufend))
                printRow("SV Beitrag SZ", value: viewModel.eur(payslip.svBeitragSZ))
                printRow("SV Beitrag SZ Vormonate", value: viewModel.signedEurIfNegative(payslip.svBeitragSZVormonate))
                printRow("LSt-Beitrag lfd.", value: viewModel.eur(payslip.lstBeitragLaufend))
                if payslip.lstBeitragSZ != 0 {
                    printRow("LSt Beitrag SZ", value: viewModel.eur(payslip.lstBeitragSZ))
                }
                printRow("LSt Beitrag SZ Vormonate", value: viewModel.signedEurIfNegative(payslip.lstBeitragSZVormonate))
                Divider()
                printRow("Summe gesetzliche Abzüge", value: viewModel.eur(payslip.summeGesetzlicheAbzuege), isBold: true)
            }

            // 3. Summe netto
            HStack {
                Text("Summe netto")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.black)
                Spacer()
                Text(viewModel.eur(payslip.summeNetto))
                    .font(.system(size: 13, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.black)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color(white: 0.93))
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color.black, lineWidth: 1))

            // 4. BV & Aliquoter Resturlaub
            printSection(title: "Betriebliche Vorsorge (BVK 1,53 %) & Urlaub") {
                printRow("BV Beitrag", value: viewModel.eur(payslip.bvBeitragMonat))
                printRow("BV Beitrag Vormonate", value: viewModel.eur(payslip.bvBeitragVormonate))
                printRow("Aliquoter Resturlaub", value: "\(viewModel.daysFormat(payslip.aliquoterResturlaubTage)) Tage")
            }

            // 5. Jahressummen
            let j = payslip.jahressummen
            printSection(title: "Jahressummen (kumuliert bis \(monthTitle))") {
                printRow("Bezüge ohne § 26 EStG / Entgelt", value: viewModel.eur(j.bezuegeOhne26Entgelt))
                printRow("Zulagen, Zuschläge § 68 EStG", value: viewModel.eur(j.zulagenZuschlaege68))
                printRow("Steuerfrei § 26 EStG", value: viewModel.eur(j.steuerfrei26))
                printRow("Steuerfrei § 3 und § 124 EStG", value: viewModel.eur(j.steuerfrei3Und124))
                printRow("SV-Beitrag lfd.", value: viewModel.eur(j.svBeitragLaufend))
                printRow("LSt-Beitrag lfd.", value: viewModel.eur(j.lstBeitragLaufend))
                printRow("Bezüge § 67 (1, 2) EStG", value: viewModel.eur(j.bezuege67Abs1Und2))
                printRow("Jahressechstel", value: viewModel.eur(j.jahressechstel))
                printRow("Überhang § 67 (1, 2) EStG", value: viewModel.eur(j.ueberhang67Abs1Und2))
                printRow("Bezüge § 67 (3-8) EStG", value: viewModel.eur(j.bezuege67Abs3Bis8))
                printRow("SV Beitrag SZ", value: viewModel.eur(j.svBeitragSZ))
                printRow("LSt Beitrag SZ", value: viewModel.eur(j.lstBeitragSZ))
            }

            Text("Stand: Österreichisches Steuer- & Sozialversicherungsrecht 2026. Alle Angaben sind Richtwerte ohne Gewähr – maßgeblich ist der jeweilige Kollektivvertrag.")
                .font(.system(size: 7.5))
                .foregroundStyle(Color(white: 0.45))
                .padding(.top, 4)
        }
        .padding(28)
        .background(Color.white)
        .foregroundStyle(Color.black)
    }

    @ViewBuilder
    private func printSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(.black)
            VStack(spacing: 3) {
                content()
            }
            .padding(8)
            .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(white: 0.75), lineWidth: 0.75))
        }
    }

    @ViewBuilder
    private func printRow(_ label: String, value: String, isBold: Bool = false) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 9.5, weight: isBold ? .bold : .regular))
                .foregroundStyle(.black)
            Spacer()
            Text(value)
                .font(.system(size: 9.5, weight: isBold ? .bold : .medium))
                .monospacedDigit()
                .foregroundStyle(.black)
        }
    }
}

private extension SalaryViewModel {
    func signedEurIfNegative(_ value: Double) -> String {
        if value < -0.005 {
            return "-\(eur(abs(value)))"
        }
        return eur(value)
    }
}
