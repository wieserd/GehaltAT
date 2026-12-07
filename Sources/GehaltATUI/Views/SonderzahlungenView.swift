import SwiftUI
import GehaltATCore

struct SonderzahlungenView: View {
    @ObservedObject var viewModel: SalaryViewModel

    var body: some View {
        let result = viewModel.annualResult
        let sz = result.sonderzahlungen
        let bezuege67_12 = AustrianPayrollCalculator.roundCents(sz.totalGross - sz.bezuege67Abs3Bis8Brutto - sz.totalSechstelueberhang)

        VStack(alignment: .leading, spacing: 18) {
            // 1. EINGABEN
            SectionCard(
                title: "Sonderzahlungen anpassen & Bonus / § 67 simulieren",
                subtitle: "Urlaubszuschuss (13. Gehalt), Weihnachtsremuneration (14. Gehalt), Prämien & § 67 (3–8) EStG"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                        GridRow {
                            Text("13. Gehalt (Urlaubszuschuss)")
                                .foregroundStyle(.secondary)
                            HStack {
                                TextField(
                                    "13. Brutto",
                                    value: Binding(
                                        get: { viewModel.salaryInput.customUZBrutto ?? viewModel.salaryInput.effectiveUZBrutto },
                                        set: { viewModel.salaryInput.customUZBrutto = $0 }
                                    ),
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 130)
                                .monospacedDigit()
                                Text("€ brutto")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        GridRow {
                            Text("14. Gehalt (Weihnachtsgeld)")
                                .foregroundStyle(.secondary)
                            HStack {
                                TextField(
                                    "14. Brutto",
                                    value: Binding(
                                        get: { viewModel.salaryInput.customWRBrutto ?? viewModel.salaryInput.effectiveWRBrutto },
                                        set: { viewModel.salaryInput.customWRBrutto = $0 }
                                    ),
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 130)
                                .monospacedDigit()
                                Text("€ brutto")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        GridRow {
                            Text("Zusätzliche Prämie / Bonus")
                                .foregroundStyle(.secondary)
                            HStack {
                                TextField(
                                    "Bonus Brutto",
                                    value: $viewModel.salaryInput.extraBonusBrutto,
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 130)
                                .monospacedDigit()
                                Text("€ brutto (prüft Sechstelüberhang)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        GridRow {
                            Text("Bezüge § 67 (3-8) EStG")
                                .foregroundStyle(.secondary)
                            HStack {
                                TextField(
                                    "§ 67 (3-8)",
                                    value: $viewModel.salaryInput.bezuege67Abs3Bis8Jahr,
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 130)
                                .monospacedDigit()
                                Text("€ brutto (z. B. Abfertigung / Nachzahlung, 6 % LSt)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    HStack {
                        Button("Standardwerte zurücksetzen") {
                            viewModel.salaryInput.customUZBrutto = nil
                            viewModel.salaryInput.customWRBrutto = nil
                            viewModel.salaryInput.extraBonusBrutto = 0.0
                            viewModel.salaryInput.bezuege67Abs3Bis8Jahr = 0.0
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }

            // 2. BERECHNUNGEN VORHER: Jahressechstel & alle § 67 Positionen
            SectionCard(
                title: "Berechnung Sonderzahlungen (§ 67 EStG 2026)",
                subtitle: "Einzeln ausgewiesene gesetzliche Positionen vor dem Endbetrag Netto",
                badge: sz.freigrenzeApplied ? "Freigrenze ≤ 2.615 €" : (sz.einschleifregelungApplied ? "Einschleifregelung aktiv" : nil)
            ) {
                VStack(alignment: .leading, spacing: 10) {
                    let ratio = sz.jahressechstel > 0 ? min(1.0, (sz.totalGross - sz.bezuege67Abs3Bis8Brutto) / sz.jahressechstel) : 0.0
                    ProgressView(value: ratio)
                        .tint(sz.totalSechstelueberhang > 0 ? .orange : .accentColor)

                    CurrencyRow(label: "Bezüge § 67 (1, 2) EStG", value: viewModel.eur(bezuege67_12), detail: "Begünstigte Sonderzahlungen innerhalb Jahressechstel")
                    CurrencyRow(label: "Jahressechstel", value: viewModel.eur(sz.jahressechstel), detail: "SZ-HBG 2026: \(viewModel.eur(sz.szHBGUsed)) / \(viewModel.eur(sz.szHBGLimit))")
                    CurrencyRow(label: "Überhang § 67 (1, 2) EStG", value: viewModel.eur(sz.totalSechstelueberhang), detail: "Wird zum laufenden Lohnsteuertarif besteuert", valueColor: sz.totalSechstelueberhang > 0 ? .orange : .primary)
                    CurrencyRow(label: "Bezüge § 67 (3-8) EStG", value: viewModel.eur(sz.bezuege67Abs3Bis8Brutto), detail: "Abfertigung, Vergleichssummen, Nachzahlungen")
                    Divider()
                    CurrencyRow(label: "SV Beitrag SZ", value: "-\(viewModel.eur(sz.totalSV))", valueColor: .orange)
                    CurrencyRow(label: "LSt Beitrag SZ", value: "-\(viewModel.eur(sz.totalLohnsteuer))", valueColor: .red)

                    if sz.freigrenzeApplied {
                        InfoBanner(
                            text: "Freigrenze 2026: Das Jahressechstel liegt bei höchstens 2.615 € – für begünstigte Sonderzahlungen fällt 0 € Lohnsteuer an (§ 67 Abs. 1 EStG).",
                            style: .success
                        )
                    } else if sz.einschleifregelungApplied {
                        InfoBanner(
                            text: "Einschleifregelung (§ 77 Abs. 4 EStG 2026): Die Lohnsteuer auf Sonderzahlungen wird mit maximal 30 % des den Sockelbetrag von 2.490 € übersteigenden Betrags gedeckelt.",
                            style: .info
                        )
                    }

                    if sz.totalSechstelueberhang > 0 {
                        InfoBanner(
                            text: "Sechstelüberhang von \(viewModel.eur(sz.totalSechstelueberhang)): Der über das Jahressechstel hinausgehende Teil wird nicht mit 6 %, sondern nach dem regulären Lohnsteuertarif (Grenzsteuersatz \(viewModel.pct(result.monthly.marginalTaxRate))) versteuert.",
                            style: .warning
                        )
                    }
                }
            }

            // Detailkarten für 13., 14. & Bonus (immer Brutto -> Abzüge -> Netto)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: 14)], spacing: 14) {
                szCard(item: sz.urlaubszuschuss, accent: .blue, note: "Profitiert zuerst vom 620 € Freibetrag → höheres Netto als das 14. Gehalt.")
                szCard(item: sz.weihnachtsremuneration, accent: .indigo, note: "6 % fester Steuersatz nach Abzug SV (bis 25.000 € Bemessungsgrundlage).")
                if let bonus = sz.extraBonus {
                    szCard(item: bonus, accent: .orange, note: bonus.sechstelueberhang > 0 ? "Übersteigt das Jahressechstel → Sechstelüberhang wird zum Tarif versteuert." : "Liegt noch innerhalb des Jahressechstels.")
                }
            }

            // 3. ENDBETRAG NETTO GANZ UNTEN (immer mit Brutto & Netto)
            SectionCard(
                title: "Endergebnis Sonderzahlungen (Brutto & Netto)",
                subtitle: "Gesamtauswertung 13., 14. Gehalt & sonstige Bezüge nach Abzug aller Abgaben",
                badge: "Endbetrag Netto"
            ) {
                VStack(spacing: 8) {
                    CurrencyRow(
                        label: "13. Gehalt (Urlaubszuschuss)",
                        value: "Brutto: \(viewModel.eur(sz.urlaubszuschuss.gross))  |  Netto: \(viewModel.eur(sz.urlaubszuschuss.netto))",
                        valueColor: .blue
                    )
                    CurrencyRow(
                        label: "14. Gehalt (Weihnachtsremuneration)",
                        value: "Brutto: \(viewModel.eur(sz.weihnachtsremuneration.gross))  |  Netto: \(viewModel.eur(sz.weihnachtsremuneration.netto))",
                        valueColor: .indigo
                    )
                    if let bonus = sz.extraBonus {
                        CurrencyRow(
                            label: bonus.label,
                            value: "Brutto: \(viewModel.eur(bonus.gross))  |  Netto: \(viewModel.eur(bonus.netto))",
                            valueColor: .orange
                        )
                    }
                    if sz.bezuege67Abs3Bis8Brutto > 0 {
                        CurrencyRow(
                            label: "Bezüge § 67 (3-8) EStG",
                            value: "Brutto: \(viewModel.eur(sz.bezuege67Abs3Bis8Brutto))  |  Netto: \(viewModel.eur(sz.bezuege67Abs3Bis8Netto))"
                        )
                    }
                    Divider()
                    CurrencyRow(label: "Sonderzahlungen Brutto gesamt", value: viewModel.eur(sz.totalGross), isBold: true)
                    CurrencyRow(label: "SV Beitrag SZ gesamt", value: "-\(viewModel.eur(sz.totalSV))", valueColor: .orange)
                    CurrencyRow(label: "LSt Beitrag SZ gesamt", value: "-\(viewModel.eur(sz.totalLohnsteuer))", valueColor: .red)
                    CurrencyRow(
                        label: "Endbetrag Netto (Sonderzahlungen gesamt)",
                        value: viewModel.eur(sz.totalNetto),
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

    @ViewBuilder
    private func szCard(item: SonderzahlungItemResult, accent: Color, note: String) -> some View {
        SectionCard(
            title: item.label,
            badge: item.sechstelueberhang > 0 ? "Überhang!" : "6 % Begünstigt"
        ) {
            VStack(alignment: .leading, spacing: 6) {
                CurrencyRow(label: "Brutto", value: viewModel.eur(item.gross), isBold: true)
                CurrencyRow(label: "Davon im Jahressechstel", value: viewModel.eur(item.withinJahressechstel))
                if item.sechstelueberhang > 0 {
                    CurrencyRow(label: "Überhang § 67 (1, 2) EStG", value: viewModel.eur(item.sechstelueberhang), valueColor: .orange)
                }
                Divider()
                CurrencyRow(label: "SV Beitrag SZ (17,07 %)", value: "-\(viewModel.eur(item.sv.total))", valueColor: .orange)
                CurrencyRow(label: "LSt Beitrag SZ (§ 67 begünstigt)", value: "-\(viewModel.eur(item.lohnsteuerBeguenstigt))", valueColor: .red)
                if item.lohnsteuerUeberhang > 0 {
                    CurrencyRow(label: "LSt Überhang (Tarif)", value: "-\(viewModel.eur(item.lohnsteuerUeberhang))", valueColor: .red)
                }
                Divider()
                CurrencyRow(label: "Endbetrag Netto", value: viewModel.eur(item.netto), isBold: true, valueColor: accent)

                Text(note)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
        }
    }
}
