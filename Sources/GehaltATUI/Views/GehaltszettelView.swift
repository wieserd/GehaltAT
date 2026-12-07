import SwiftUI
import GehaltATCore

@MainActor
private final class PayslipExportState: ObservableObject {
    @Published var savedMessage: String? = nil
    @Published var errorMessage: String? = nil
}

struct GehaltszettelView: View {
    @ObservedObject var viewModel: SalaryViewModel
    @StateObject private var exportState = PayslipExportState()

    private var exitMonth: Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        return cal.component(.month, from: viewModel.terminationInput.stichtag)
    }

    var body: some View {
        let payslip = viewModel.payslipResult
        let monthTitle = "\(SalaryViewModel.monthName(payslip.month)) \(String(payslip.year))"

        VStack(alignment: .leading, spacing: 18) {
            SectionCard(
                title: "Gehaltszettel – Monatsauswahl & PDF-Export",
                subtitle: "Monatliche Abrechnung inklusive unterjähriger Anpassungen, ÜStd.Pauschale, Austrittsdatum & Jahressummen",
                badge: payslip.isTerminationMonth ? "Endabrechnung" : monthTitle
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        HStack {
                            Text("Abrechnungsmonat:")
                                .foregroundStyle(.secondary)
                            Picker("Monat", selection: $viewModel.payslipMonth) {
                                ForEach(1...12, id: \.self) { m in
                                    Text("\(SalaryViewModel.monthName(m)) \(String(payslip.year))").tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 135)
                        }

                        Toggle(
                            "Austrittsdatum (\(viewModel.shortDate(viewModel.terminationInput.stichtag))) berücksichtigen",
                            isOn: $viewModel.payslipConsiderTermination
                        )

                        if viewModel.payslipConsiderTermination && viewModel.payslipMonth != exitMonth {
                            Button("Zum Austrittsmonat (\(SalaryViewModel.monthName(exitMonth)))") {
                                viewModel.payslipMonth = exitMonth
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                    }

                    #if os(macOS)
                    if !payslip.isAfterTermination {
                        HStack(spacing: 10) {
                            Button {
                                exportState.errorMessage = nil
                                if let url = PayslipPDFExporter.saveWithPanel(payslip: payslip, viewModel: viewModel) {
                                    exportState.savedMessage = "PDF gespeichert: \(url.lastPathComponent)"
                                }
                            } label: {
                                Label("Als PDF speichern…", systemImage: "arrow.down.doc.fill")
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                exportState.errorMessage = nil
                                if let url = PayslipPDFExporter.exportAndOpenInPreview(payslip: payslip, viewModel: viewModel) {
                                    exportState.savedMessage = "PDF in Vorschau geöffnet: \(url.lastPathComponent)"
                                } else {
                                    exportState.errorMessage = "PDF konnte nicht erstellt werden."
                                }
                            } label: {
                                Label("PDF in Vorschau öffnen / Drucken", systemImage: "printer.fill")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    #endif

                    if let msg = exportState.savedMessage {
                        InfoBanner(text: msg, style: .success)
                    }
                    if let err = exportState.errorMessage {
                        InfoBanner(text: err, style: .warning)
                    }
                }
            }

            if payslip.isAfterTermination {
                InfoBanner(
                    text: "Der ausgewählte Monat (\(monthTitle)) liegt nach dem Austrittsdatum (\(viewModel.shortDate(viewModel.terminationInput.stichtag))). Es erfolgt keine laufende Abrechnung mehr; die Jahressummen entsprechen dem Stand zum Austritt.",
                    style: .info
                )
            }

            if !payslip.isAfterTermination {
                // 1. BEZÜGE (BRUTTO)
                SectionCard(
                    title: "Gehaltszettel \(monthTitle) – Bezüge",
                    subtitle: payslip.isTerminationMonth
                        ? "Endabrechnung zum Stichtag (\(payslip.workedDaysInMonth)/\(payslip.totalDaysInMonth) Kalendertage)"
                        : "\(viewModel.salaryInput.gehaltsmodell.displayName) · \(viewModel.salaryInput.bundesland.displayName)",
                    badge: viewModel.eur(payslip.summeBrutto)
                ) {
                    VStack(spacing: 6) {
                        CurrencyRow(label: "Gehalt (brutto)", value: viewModel.eur(payslip.gehaltBrutto))

                        if payslip.uestPauschaleGrundlohn > 0 || payslip.uestPauschaleZuschlagPflichtig > 0 || viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                            CurrencyRow(
                                label: "ÜStd.Pauschale Grdl.",
                                value: viewModel.eur(payslip.uestPauschaleGrundlohn),
                                detail: "Grundlohn-Anteil (2/3 der Überstundenpauschale)"
                            )
                            CurrencyRow(
                                label: "ÜStd.Pauschale ZS pfl.",
                                value: viewModel.eur(payslip.uestPauschaleZuschlagPflichtig),
                                detail: "Steuerpflichtiger Zuschlagsanteil"
                            )
                            if payslip.uestPauschaleZuschlagFrei > 0 {
                                CurrencyRow(
                                    label: "ÜStd.Pauschale ZS frei (§ 68 Abs. 2)",
                                    value: viewModel.eur(payslip.uestPauschaleZuschlagFrei),
                                    detail: "Steuerfreier 50 %-Zuschlag (max. 15 Std. / 170 €)"
                                )
                            }
                        }

                        if payslip.allInUeberzahlung > 0 {
                            CurrencyRow(label: "All-In Überzahlung", value: viewModel.eur(payslip.allInUeberzahlung))
                        }
                        if payslip.zulagen68Manuell != 0 {
                            CurrencyRow(label: "Zulagen, Zuschläge § 68 EStG", value: viewModel.eur(payslip.zulagen68Manuell))
                        }
                        if payslip.steuerfrei26 != 0 {
                            CurrencyRow(label: "Steuerfrei § 26 EStG", value: viewModel.eur(payslip.steuerfrei26))
                        }
                        if payslip.steuerfrei3Und124 != 0 {
                            CurrencyRow(label: "Steuerfrei § 3 und § 124 EStG", value: viewModel.eur(payslip.steuerfrei3Und124))
                        }

                        CurrencyRow(
                            label: "Urlaubszuschuss",
                            value: signedOrPlainEur(payslip.urlaubszuschuss),
                            valueColor: payslip.urlaubszuschuss < -0.005 ? .red : .primary
                        )

                        if payslip.weihnachtsremuneration != 0 {
                            CurrencyRow(
                                label: "Weihnachtsremuneration",
                                value: signedOrPlainEur(payslip.weihnachtsremuneration),
                                valueColor: payslip.weihnachtsremuneration < -0.005 ? .red : .primary
                            )
                        }
                        if payslip.extraBonus != 0 {
                            CurrencyRow(label: "Prämie / Bonus", value: viewModel.eur(payslip.extraBonus))
                        }
                        if payslip.urlaubsersatzleistung != 0 {
                            CurrencyRow(label: "Urlaubsersatzleistung", value: viewModel.eur(payslip.urlaubsersatzleistung))
                        }

                        Divider()
                        CurrencyRow(label: "Summe brutto", value: viewModel.eur(payslip.summeBrutto), isBold: true)
                    }
                }

                // 2. ABZÜGE
                SectionCard(
                    title: "Abzüge",
                    subtitle: "Gesetzliche Sozialversicherung und Lohnsteuer (inkl. SZ-Vormonate-Aufrollung)",
                    badge: "-\(viewModel.eur(payslip.summeGesetzlicheAbzuege))"
                ) {
                    VStack(spacing: 6) {
                        CurrencyRow(label: "SV-Beitrag lfd.", value: viewModel.eur(payslip.svBeitragLaufend), valueColor: .orange)
                        CurrencyRow(label: "SV Beitrag SZ", value: viewModel.eur(payslip.svBeitragSZ), valueColor: .orange)
                        CurrencyRow(
                            label: "SV Beitrag SZ Vormonate",
                            value: signedOrPlainEur(payslip.svBeitragSZVormonate),
                            detail: payslip.svBeitragSZVormonate < 0 ? "Gegenrechnung bereits einbehaltener SZ-SV" : nil,
                            valueColor: .orange
                        )
                        CurrencyRow(label: "LSt-Beitrag lfd.", value: viewModel.eur(payslip.lstBeitragLaufend), valueColor: .red)
                        if payslip.lstBeitragSZ != 0 {
                            CurrencyRow(label: "LSt Beitrag SZ", value: viewModel.eur(payslip.lstBeitragSZ), valueColor: .red)
                        }
                        CurrencyRow(
                            label: "LSt Beitrag SZ Vormonate",
                            value: signedOrPlainEur(payslip.lstBeitragSZVormonate),
                            detail: payslip.lstBeitragSZVormonate < 0 ? "Gegenrechnung bereits einbehaltener SZ-LSt" : nil,
                            valueColor: .red
                        )
                        Divider()
                        CurrencyRow(
                            label: "Summe gesetzliche Abzüge",
                            value: viewModel.eur(payslip.summeGesetzlicheAbzuege),
                            isBold: true
                        )
                    }
                }

                // 3. SUMME NETTO
                SectionCard(
                    title: "Auszahlungsbetrag \(monthTitle)",
                    subtitle: "Summe brutto minus Summe gesetzliche Abzüge",
                    badge: "Summe netto"
                ) {
                    CurrencyRow(
                        label: "Summe netto",
                        value: viewModel.eur(payslip.summeNetto),
                        isBold: true,
                        valueColor: payslip.summeNetto >= 0 ? .green : .red
                    )
                    .padding(12)
                    .background {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill((payslip.summeNetto >= 0 ? Color.green : Color.red).opacity(0.09))
                    }
                }

                // 4. BV BEITRAG & ALIQUOTER RESTURLAUB
                SectionCard(
                    title: "Betriebliche Vorsorge (BVK 1,53 %) & Urlaubsstand",
                    subtitle: "Arbeitgeberbeitrag zur Mitarbeitervorsorgekasse und aktueller Resturlaub"
                ) {
                    VStack(spacing: 6) {
                        CurrencyRow(label: "BV Beitrag", value: viewModel.eur(payslip.bvBeitragMonat))
                        CurrencyRow(label: "BV Beitrag Vormonate", value: viewModel.eur(payslip.bvBeitragVormonate))
                        Divider()
                        CurrencyRow(
                            label: "Aliquoter Resturlaub",
                            value: "\(viewModel.daysFormat(payslip.aliquoterResturlaubTage)) Tage",
                            detail: "Stand per \(payslip.isTerminationMonth && payslip.terminationDate != nil ? viewModel.shortDate(payslip.terminationDate!) : "Monatsende \(monthTitle)")",
                            isBold: true
                        )
                    }
                }
            }

            // 5. JAHRESSUMMEN (auch nach Austritt sichtbar)
            let j = payslip.jahressummen
            SectionCard(
                title: "Jahressummen",
                subtitle: "Kumulierte Jahreswerte (Jänner bis \(payslip.isAfterTermination && payslip.terminationDate != nil ? viewModel.shortDate(payslip.terminationDate!) : monthTitle))",
                badge: "L16"
            ) {
                VStack(spacing: 6) {
                    CurrencyRow(label: "Bezüge ohne § 26 EStG / Entgelt", value: viewModel.eur(j.bezuegeOhne26Entgelt))
                    CurrencyRow(label: "Zulagen, Zuschläge § 68 EStG", value: viewModel.eur(j.zulagenZuschlaege68))
                    CurrencyRow(label: "Steuerfrei § 26 EStG", value: viewModel.eur(j.steuerfrei26))
                    CurrencyRow(label: "Steuerfrei § 3 und § 124 EStG", value: viewModel.eur(j.steuerfrei3Und124))
                    CurrencyRow(label: "SV-Beitrag lfd.", value: viewModel.eur(j.svBeitragLaufend), valueColor: .orange)
                    CurrencyRow(label: "LSt-Beitrag lfd.", value: viewModel.eur(j.lstBeitragLaufend), valueColor: .red)
                    Divider()
                    CurrencyRow(label: "Bezüge § 67 (1, 2) EStG", value: viewModel.eur(j.bezuege67Abs1Und2))
                    CurrencyRow(label: "Jahressechstel", value: viewModel.eur(j.jahressechstel))
                    CurrencyRow(label: "Überhang § 67 (1, 2) EStG", value: viewModel.eur(j.ueberhang67Abs1Und2), valueColor: j.ueberhang67Abs1Und2 > 0 ? .orange : .primary)
                    CurrencyRow(label: "Bezüge § 67 (3-8) EStG", value: viewModel.eur(j.bezuege67Abs3Bis8))
                    CurrencyRow(label: "SV Beitrag SZ", value: viewModel.eur(j.svBeitragSZ), valueColor: .orange)
                    CurrencyRow(label: "LSt Beitrag SZ", value: viewModel.eur(j.lstBeitragSZ), valueColor: .red)
                }
            }
        }
    }

    private func signedOrPlainEur(_ value: Double) -> String {
        if value < -0.005 {
            return "-\(viewModel.eur(abs(value)))"
        }
        return viewModel.eur(value)
    }
}
