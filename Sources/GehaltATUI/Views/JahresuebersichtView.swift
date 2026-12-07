import SwiftUI
import Charts
import GehaltATCore

@MainActor
private final class ChartHoverState: ObservableObject {
    @Published var hoveredMonth: String? = nil
}

struct JahresuebersichtView: View {
    @ObservedObject var viewModel: SalaryViewModel
    @StateObject private var hoverState = ChartHoverState()

    private struct MonthBarItem: Identifiable {
        let id: String
        let monthIndex: Int
        let monthLabel: String
        let category: String
        let amount: Double
    }

    var body: some View {
        let result = viewModel.annualResult
        let monthly = result.monthly
        let sz = result.sonderzahlungen

        let items: [MonthBarItem] = (1...12).flatMap { month -> [MonthBarItem] in
            let label = SalaryViewModel.monthName(month)
            let mRes = result.monthlyBreakdown[month - 1]
            var list = [
                MonthBarItem(
                    id: "\(month)-lfd",
                    monthIndex: month,
                    monthLabel: label,
                    category: "Laufendes Netto",
                    amount: mRes.netto
                )
            ]
            if month == viewModel.salaryInput.uzPayoutMonth {
                list.append(
                    MonthBarItem(
                        id: "\(month)-uz",
                        monthIndex: month,
                        monthLabel: label,
                        category: "13. Gehalt (UZ)",
                        amount: sz.urlaubszuschuss.netto
                    )
                )
            }
            if month == viewModel.salaryInput.wrPayoutMonth {
                list.append(
                    MonthBarItem(
                        id: "\(month)-wr",
                        monthIndex: month,
                        monthLabel: label,
                        category: "14. Gehalt (WR)",
                        amount: sz.weihnachtsremuneration.netto
                    )
                )
            }
            return list
        }

        let sumMonthlyGrossCash = AustrianPayrollCalculator.roundCents(result.monthlyBreakdown.reduce(0.0) { $0 + $1.grossCash })
        let sumMonthlyNetto = AustrianPayrollCalculator.roundCents(result.monthlyBreakdown.reduce(0.0) { $0 + $1.netto })

        VStack(alignment: .leading, spacing: 18) {
            SalaryAdjustmentsCard(viewModel: viewModel)

            SectionCard(
                title: "Monatliche Netto-Auszahlung im Jahresverlauf",
                subtitle: "Inklusive Urlaubszuschuss (13.), Weihnachtsremuneration (14.) und Gehaltsanpassungen"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 20) {
                        HStack {
                            Text("Auszahlung 13. Gehalt:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("13. Monat", selection: $viewModel.salaryInput.uzPayoutMonth) {
                                ForEach(1...12, id: \.self) { m in
                                    Text(SalaryViewModel.monthName(m)).tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 90)
                        }

                        HStack {
                            Text("Auszahlung 14. Gehalt:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("14. Monat", selection: $viewModel.salaryInput.wrPayoutMonth) {
                                ForEach(1...12, id: \.self) { m in
                                    Text(SalaryViewModel.monthName(m)).tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 90)
                        }
                    }

                    Chart {
                        ForEach(items) { item in
                            BarMark(
                                x: .value("Monat", item.monthLabel),
                                y: .value("Netto (€)", item.amount)
                            )
                            .foregroundStyle(by: .value("Bestandteil", item.category))
                            .opacity(hoverState.hoveredMonth == nil || hoverState.hoveredMonth == item.monthLabel ? 1.0 : 0.45)
                        }

                        if let hovered = hoverState.hoveredMonth {
                            let monthItems = items.filter { $0.monthLabel == hovered }
                            let totalNet = monthItems.reduce(0.0) { $0 + $1.amount }
                            let mIndex = monthItems.first?.monthIndex ?? 1
                            let mRes = result.monthlyBreakdown[mIndex - 1]
                            let startingAdjustments = viewModel.salaryInput.gehaltsanpassungen.filter { $0.effectiveMonth == mIndex }

                            RuleMark(x: .value("Auswahl", hovered))
                                .foregroundStyle(Color.secondary.opacity(0.25))
                                .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                                .annotation(
                                    position: .top,
                                    spacing: 6,
                                    overflowResolution: .init(x: .fit(to: .chart), y: .disabled)
                                ) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(hovered)
                                            .font(.caption.weight(.bold))
                                        ForEach(startingAdjustments) { adj in
                                            Text("↗ \(adj.bezeichnung)")
                                                .font(.caption2.weight(.semibold))
                                                .foregroundStyle(Color.accentColor)
                                        }
                                        HStack(spacing: 8) {
                                            Text("Monatsbrutto (lfd.)")
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                            Spacer(minLength: 6)
                                            Text(viewModel.eur(mRes.grossCash))
                                                .font(.caption2.weight(.medium))
                                                .monospacedDigit()
                                        }
                                        ForEach(monthItems) { entry in
                                            HStack(spacing: 8) {
                                                Text(entry.category)
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                Spacer(minLength: 6)
                                                if entry.category == "13. Gehalt (UZ)" {
                                                    Text("\(viewModel.eur(entry.amount)) (Brutto \(viewModel.eur(sz.urlaubszuschuss.gross)))")
                                                        .font(.caption2.weight(.medium))
                                                        .monospacedDigit()
                                                } else if entry.category == "14. Gehalt (WR)" {
                                                    Text("\(viewModel.eur(entry.amount)) (Brutto \(viewModel.eur(sz.weihnachtsremuneration.gross)))")
                                                        .font(.caption2.weight(.medium))
                                                        .monospacedDigit()
                                                } else {
                                                    Text(viewModel.eur(entry.amount))
                                                        .font(.caption2.weight(.medium))
                                                        .monospacedDigit()
                                                }
                                            }
                                        }
                                        Divider()
                                        HStack(spacing: 8) {
                                            Text("Gesamt Netto")
                                                .font(.caption2.weight(.bold))
                                            Spacer(minLength: 6)
                                            Text(viewModel.eur(totalNet))
                                                .font(.caption2.weight(.bold))
                                                .monospacedDigit()
                                                .foregroundStyle(.green)
                                        }
                                    }
                                    .padding(8)
                                    .frame(minWidth: 210)
                                    .background {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(.regularMaterial)
                                            .shadow(color: .black.opacity(0.14), radius: 6, y: 2)
                                    }
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .strokeBorder(Color.primary.opacity(0.12), lineWidth: 1)
                                    }
                                }
                        }
                    }
                    .chartForegroundStyleScale([
                        "Laufendes Netto": Color.green,
                        "13. Gehalt (UZ)": Color.blue,
                        "14. Gehalt (WR)": Color.indigo
                    ])
                    .chartOverlay { proxy in
                        GeometryReader { geo in
                            Rectangle()
                                .fill(.clear)
                                .contentShape(Rectangle())
                                .onContinuousHover { phase in
                                    switch phase {
                                    case .active(let location):
                                        if let plotAnchor = proxy.plotFrame {
                                            let plotFrame = geo[plotAnchor]
                                            if plotFrame.contains(location) {
                                                let relX = location.x - plotFrame.origin.x
                                                hoverState.hoveredMonth = proxy.value(atX: relX, as: String.self)
                                            } else {
                                                hoverState.hoveredMonth = nil
                                            }
                                        }
                                    case .ended:
                                        hoverState.hoveredMonth = nil
                                    }
                                }
                        }
                    }
                    .frame(height: 270)

                    Text("Hinweis: Bewegen Sie den Mauszeiger über einen Balken, um die genauen Netto-Beträge des Monats anzuzeigen.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            SectionCard(
                title: "Österreichischer Einkommensteuertarif 2026 (EStG § 33)",
                subtitle: "Ihre jährliche Steuerbemessungsgrundlage: \(viewModel.eur(monthly.taxBaseAnnual))"
            ) {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(result.params.taxBrackets.enumerated()), id: \.offset) { _, bracket in
                        let isActive: Bool = {
                            let aboveLower = monthly.taxBaseAnnual >= bracket.lowerBound
                            let belowUpper = bracket.upperBound.map { monthly.taxBaseAnnual <= $0 } ?? true
                            return aboveLower && belowUpper
                        }()
                        let rangeLabel: String = {
                            if let upper = bracket.upperBound {
                                return "\(viewModel.eur(bracket.lowerBound)) bis \(viewModel.eur(upper))"
                            } else {
                                return "Über \(viewModel.eur(bracket.lowerBound))"
                            }
                        }()

                        HStack {
                            Image(systemName: isActive ? "arrowtriangle.right.fill" : "circle")
                                .font(.caption2)
                                .foregroundStyle(isActive ? Color.accentColor : Color.secondary.opacity(0.4))
                            Text(rangeLabel)
                                .font(isActive ? .callout.weight(.semibold) : .callout)
                                .monospacedDigit()
                            Spacer()
                            Text(viewModel.pct(bracket.rate))
                                .font(isActive ? .callout.weight(.bold) : .callout.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(isActive ? Color.accentColor : .primary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background {
                            if isActive {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.10))
                            }
                        }
                    }
                }
            }

            SectionCard(
                title: "Sozialversicherung, Freibeträge & Dienstgeber-Kennzahlen 2026",
                subtitle: "ASVG-Grenzwerte, § 68 EStG Limits und Abfertigung Neu (BVK)"
            ) {
                VStack(spacing: 6) {
                    CurrencyRow(label: "Geringfügigkeitsgrenze 2026", value: viewModel.eur(result.params.geringfuegigkeitsgrenze))
                    CurrencyRow(label: "Höchstbeitragsgrundlage laufend (Monat)", value: viewModel.eur(result.params.hbgLaufendMonat))
                    CurrencyRow(label: "Höchstbeitragsgrundlage laufend (Tag)", value: viewModel.eur(result.params.hbgLaufendTag))
                    CurrencyRow(label: "Höchstbeitragsgrundlage Sonderzahlungen (Jahr)", value: viewModel.eur(result.params.hbgSonderzahlungJahr))
                    CurrencyRow(label: "§ 68 Abs. 2 Überstundenzuschlag 2026 (Limit)", value: "max. 15 Std. / \(viewModel.eur(result.params.paragraph68Abs2LimitMonat))/Mo")
                    CurrencyRow(label: "§ 68 Abs. 1 SFN / SEG Freibetrag", value: "\(viewModel.eur(result.params.paragraph68Abs1LimitMonat))/Mo")
                    Divider()
                    CurrencyRow(
                        label: "Abfertigung Neu / MVK (1,53 % Dienstgeberbeitrag)",
                        value: viewModel.eur(result.bvkAnnualEmployer),
                        detail: "Pro Jahr auf Gesamtbrutto inkl. Sonderzahlungen (keine HBG)",
                        isBold: true
                    )
                }
            }

            // ENDBETRAG NETTO GANZ AM SCHLUSS
            SectionCard(
                title: "Jahresendergebnis (Brutto & Netto)",
                subtitle: "Zusammenfassung aller 12 laufenden Bezüge, 13. & 14. Gehalt",
                badge: "Endbetrag Netto"
            ) {
                VStack(spacing: 6) {
                    CurrencyRow(label: "12× Laufendes Gehalt", value: "Brutto: \(viewModel.eur(sumMonthlyGrossCash))  |  Netto: \(viewModel.eur(sumMonthlyNetto))")
                    CurrencyRow(label: "13. Gehalt (Urlaubszuschuss)", value: "Brutto: \(viewModel.eur(sz.urlaubszuschuss.gross))  |  Netto: \(viewModel.eur(sz.urlaubszuschuss.netto))", valueColor: .blue)
                    CurrencyRow(label: "14. Gehalt (Weihnachtsgeld)", value: "Brutto: \(viewModel.eur(sz.weihnachtsremuneration.gross))  |  Netto: \(viewModel.eur(sz.weihnachtsremuneration.netto))", valueColor: .indigo)
                    Divider()
                    CurrencyRow(label: "Jahresbrutto gesamt", value: viewModel.eur(result.annualGrossCash), isBold: true)
                    CurrencyRow(label: "Sozialversicherung Jahr", value: "-\(viewModel.eur(result.annualSV))", valueColor: .orange)
                    CurrencyRow(label: "Lohnsteuer Jahr (einbehalten)", value: "-\(viewModel.eur(result.annualLohnsteuer))", valueColor: .red)
                    if result.estimatedANVRefund > 0 {
                        CurrencyRow(
                            label: "Geschätzte ANV-Steuergutschrift",
                            value: "+\(viewModel.eur(result.estimatedANVRefund))",
                            detail: "Durch monatliche Gehaltsschwankung zu viel einbehaltene LSt",
                            valueColor: .green
                        )
                    }
                    CurrencyRow(
                        label: "Endbetrag Jahresnetto",
                        value: viewModel.eur(result.annualNetto),
                        isBold: true,
                        valueColor: .green
                    )
                    .padding(10)
                    .background {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.green.opacity(0.09))
                    }
                }
            }
        }
    }
}
