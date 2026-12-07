import SwiftUI
import Charts
import GehaltATCore

@MainActor
private final class BruttoDisclosureState: ObservableObject {
    @Published var showAllowances = false
    @Published var showExtras = false
    @Published var showSVDetails = false
    @Published var showAnnualLohnzettel = true
}

struct BruttoNettoView: View {
    @ObservedObject var viewModel: SalaryViewModel
    @StateObject private var uiState = BruttoDisclosureState()

    private let presets: [Double] = [2_000, 3_000, 3_500, 4_500, 6_000, 8_000]

    var body: some View {
        let result = viewModel.annualResult
        let monthly = result.monthly
        let sz = result.sonderzahlungen

        VStack(alignment: .leading, spacing: 18) {
            // 1. EINGABEN
            SectionCard(
                title: "Eingaben (Gehaltsmodell, Überstundenpauschale / All-In & Bundesland)",
                subtitle: "Berechnung nach österreichischem Recht 2026",
                badge: monthly.sv.isGeringfuegig ? "Geringfügig" : (monthly.sv.isCappedAtHBG ? "Über HBG" : viewModel.salaryInput.gehaltsmodell.displayName)
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Gehaltsmodell")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Picker("Gehaltsmodell", selection: $viewModel.salaryInput.gehaltsmodell) {
                            ForEach(Gehaltsmodell.allCases) { modell in
                                Text(modell.displayName).tag(modell)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(viewModel.salaryInput.gehaltsmodell == .allIn ? "All-In Gesamtbrutto (€/Monat)" : "Grundgehalt brutto (€/Monat)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            HStack(spacing: 6) {
                                TextField(
                                    "Brutto",
                                    value: $viewModel.salaryInput.grossMonthly,
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 130)
                                .monospacedDigit()
                                Text("€ / Monat")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Überstundenpauschale (€/Monat)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    TextField(
                                        "ÜP",
                                        value: $viewModel.salaryInput.ueberstundenpauschaleMonat,
                                        format: .number.precision(.fractionLength(0...2))
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 115)
                                    .monospacedDigit()
                                    Text("€")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        } else if viewModel.salaryInput.gehaltsmodell == .allIn {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("KV- / Grundgehalt laut Dienstzettel (€)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 6) {
                                    TextField(
                                        "Grundgehalt",
                                        value: $viewModel.salaryInput.allInGrundgehaltMonat,
                                        format: .number.precision(.fractionLength(0...2))
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 115)
                                    .monospacedDigit()
                                    Text("€")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        Spacer(minLength: 12)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("Bundesland (Wohnbauförderung)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Picker("Bundesland", selection: $viewModel.salaryInput.bundesland) {
                                ForEach(Bundesland.allCases) { bl in
                                    Text(bl.displayName).tag(bl)
                                }
                            }
                            .labelsHidden()
                            .frame(minWidth: 165)
                        }
                    }

                    Slider(
                        value: Binding(
                            get: { min(max(viewModel.salaryInput.grossMonthly, 500), 12_000) },
                            set: { viewModel.salaryInput.grossMonthly = $0.rounded() }
                        ),
                        in: 500...12_000,
                        step: 50
                    )

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text("Schnellwahl:")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(presets, id: \.self) { amount in
                                Button(viewModel.eur(amount)) {
                                    viewModel.salaryInput.grossMonthly = amount
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                            }
                        }
                    }

                    if viewModel.salaryInput.gehaltsmodell != .normal {
                        VStack(alignment: .leading, spacing: 10) {
                            Divider()
                            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 8) {
                                GridRow {
                                    Text(viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale
                                         ? "Pauschalierte Überstunden / Monat"
                                         : "Geleistete Überstunden / Monat (für § 68)")
                                        .foregroundStyle(.secondary)
                                    HStack(spacing: 8) {
                                        TextField(
                                            "Std",
                                            value: $viewModel.salaryInput.pauschalierteUeberstunden,
                                            format: .number.precision(.fractionLength(0...1))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 75)
                                        .monospacedDigit()
                                        Text("Std. · Teiler:")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        TextField(
                                            "Teiler",
                                            value: $viewModel.salaryInput.ueberstundenTeiler,
                                            format: .number.precision(.fractionLength(0...1))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 65)
                                        .monospacedDigit()
                                    }
                                }
                            }

                            Toggle(
                                "Steuerfreie Überstundenzuschläge § 68 Abs. 2 automatisch herausrechnen (2026: max. 15 Std. / 170 €)",
                                isOn: $viewModel.salaryInput.autoExtractParagraph68Abs2
                            )

                            if viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                                Toggle(
                                    "Überstundenpauschale auch in 13. & 14. Gehalt einrechnen",
                                    isOn: $viewModel.salaryInput.uepInSonderzahlungen
                                )
                            }

                            VStack(spacing: 4) {
                                CurrencyRow(
                                    label: viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale
                                        ? "Grundgehalt"
                                        : "KV-/Grundgehalt (Dienstzettel)",
                                    value: viewModel.eur(monthly.grundgehaltBrutto)
                                )
                                CurrencyRow(
                                    label: viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale
                                        ? "Überstundenpauschale"
                                        : "All-In-Überzahlung / Mehrleistungsanteil",
                                    value: viewModel.eur(monthly.uepOderAllInAnteil)
                                )
                                if monthly.zulagen68AutoAusUEP > 0 {
                                    CurrencyRow(
                                        label: "Davon steuerfrei § 68 Abs. 2 (50%-Zuschlag)",
                                        value: viewModel.eur(monthly.zulagen68AutoAusUEP),
                                        valueColor: .blue
                                    )
                                }
                                Divider()
                                CurrencyRow(
                                    label: "Resultierender Endbetrag Brutto (laufend)",
                                    value: viewModel.eur(monthly.resultierenderEndbetragBrutto),
                                    isBold: true,
                                    valueColor: .accentColor
                                )
                            }
                            .padding(10)
                            .background {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.08))
                            }
                        }
                    }

                    if viewModel.salaryInput.bundesland.isWien {
                        InfoBanner(
                            text: "Wien 2026: Der Dienstnehmer-Wohnbauförderungsbeitrag beträgt in Wien 0,75 % (statt 0,50 % in den übrigen Bundesländern) → 18,32 % SV laufend. Auf Sonderzahlungen bleibt der SV-Satz österreichweit 17,07 %.",
                            style: .info
                        )
                    }

                    DisclosureGroup("Zulagen & steuerfreie Bezüge (§ 68, § 26, § 3/§ 124, § 67 Abs. 3–8)", isExpanded: $uiState.showAllowances) {
                        VStack(alignment: .leading, spacing: 10) {
                            Divider()
                            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                                GridRow {
                                    Text("Zulagen, Zuschläge § 68 EStG (€/Mo)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "§ 68",
                                            value: $viewModel.salaryInput.zulagenZuschlaege68ManuellMonat,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 110)
                                        .monospacedDigit()
                                        Text("SFN / SEG (bis 400 € LSt-frei, SV-pflichtig)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                GridRow {
                                    Text("Steuerfrei § 26 EStG (€/Mo)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "§ 26",
                                            value: $viewModel.salaryInput.steuerfrei26Monat,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 110)
                                        .monospacedDigit()
                                        Text("Diäten, km-Geld, Telearbeit (SV- & LSt-frei)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }

                                GridRow {
                                    Text("Steuerfrei § 3 und § 124 EStG (€/Mo)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "§ 3 / § 124",
                                            value: $viewModel.salaryInput.steuerfrei3Und124Monat,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 110)
                                        .monospacedDigit()
                                        Toggle("SV-pflichtig (z. B. Mitarbeiterprämie 2026)", isOn: $viewModel.salaryInput.steuerfrei3Und124SVPflichtig)
                                            .font(.caption)
                                    }
                                }

                                GridRow {
                                    Text("Bezüge § 67 (3-8) EStG (€/Jahr)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "§ 67 (3-8)",
                                            value: $viewModel.salaryInput.bezuege67Abs3Bis8Jahr,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 110)
                                        .monospacedDigit()
                                        Text("Abfertigung, Nachzahlungen (6 % LSt, SV-frei)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        .padding(.top, 6)
                    }

                    DisclosureGroup("Absetzbeträge & Extras (Pendler, Kinder, Sachbezug)", isExpanded: $uiState.showExtras) {
                        VStack(alignment: .leading, spacing: 12) {
                            Divider()
                            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                                GridRow {
                                    Text("Pendlerpauschale")
                                        .foregroundStyle(.secondary)
                                    Picker("Pendlerpauschale", selection: $viewModel.salaryInput.pendlerpauschale) {
                                        ForEach(PendlerpauschaleTyp.allCases) { typ in
                                            Text(typ.displayName).tag(typ)
                                        }
                                    }
                                    .labelsHidden()
                                }

                                GridRow {
                                    Text("Einfache Fahrtstrecke (km)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        Stepper(
                                            "\(viewModel.salaryInput.pendlerKm) km",
                                            value: $viewModel.salaryInput.pendlerKm,
                                            in: 0...300
                                        )
                                        if viewModel.salaryInput.pendlerpauschale != .keine && viewModel.salaryInput.pendlerKm > 0 {
                                            Text("Pendlereuro 2026: \(viewModel.eur(Double(viewModel.salaryInput.pendlerKm) * 6.0))/Jahr")
                                                .font(.caption)
                                                .foregroundStyle(.green)
                                        }
                                    }
                                }

                                GridRow {
                                    Text("Kinder unter 18 (Familienbonus)")
                                        .foregroundStyle(.secondary)
                                    Stepper(
                                        "\(viewModel.salaryInput.kinderUnter18) Kind(er) (2.000,16 €/J)",
                                        value: $viewModel.salaryInput.kinderUnter18,
                                        in: 0...10
                                    )
                                }

                                GridRow {
                                    Text("Kinder ab 18 (Familienbonus)")
                                        .foregroundStyle(.secondary)
                                    Stepper(
                                        "\(viewModel.salaryInput.kinderAb18) Kind(er) (700,08 €/J)",
                                        value: $viewModel.salaryInput.kinderAb18,
                                        in: 0...10
                                    )
                                }

                                GridRow {
                                    Text("Aufteilung / Absetzbetrag")
                                        .foregroundStyle(.secondary)
                                    VStack(alignment: .leading, spacing: 6) {
                                        Toggle("Halber Familienbonus (50 %)", isOn: $viewModel.salaryInput.familienbonusHalb)
                                        Toggle("Alleinverdiener-/Alleinerzieherabsetzbetrag (AVAB/AEAB)", isOn: $viewModel.salaryInput.alleinverdienerOderErzieher)
                                    }
                                }

                                GridRow {
                                    Text("Sachbezug (€/Monat, z. B. Dienstauto)")
                                        .foregroundStyle(.secondary)
                                    TextField(
                                        "Sachbezug",
                                        value: $viewModel.salaryInput.sachbezugMonthly,
                                        format: .number.precision(.fractionLength(0...2))
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 120)
                                    .monospacedDigit()
                                }
                            }
                        }
                        .padding(.top, 6)
                    }
                }
            }

            SalaryAdjustmentsCard(viewModel: viewModel)

            // 2. ALLE BERECHNUNGEN VORHER (Lohnzettel-Positionen + Detailabrechnung + Grafik)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Lohnzettel-Darstellung:")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Picker("Zeitraum", selection: $uiState.showAnnualLohnzettel) {
                        Text("Gesamtjahr (14×)").tag(true)
                        Text("Monat (laufend)").tag(false)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 260)
                }

                LohnzettelCard(
                    title: uiState.showAnnualLohnzettel
                        ? "Lohnzettel-Aufschlüsselung (Gesamtjahr)"
                        : "Lohnzettel-Aufschlüsselung (Monat laufend)",
                    subtitle: "Alle gesetzlichen Kennzahlen gemäß L16 / EStG einzeln ausgewiesen",
                    breakdown: uiState.showAnnualLohnzettel ? result.lohnzettelJahr : monthly.lohnzettel,
                    viewModel: viewModel
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 16) {
                    donutCard(result: result)
                        .frame(width: 300)
                    breakdownCard(result: result)
                }
                VStack(spacing: 16) {
                    donutCard(result: result)
                    breakdownCard(result: result)
                }
            }

            // 3. ENDBETRAG NETTO GANZ AM SCHLUSS (immer mit Brutto & Netto)
            SectionCard(
                title: "Endergebnis – Auszahlung Netto",
                subtitle: "Alle Beträge nach Abzug von Sozialversicherung und Lohnsteuer (inkl. Brutto-Vergleich)",
                badge: "Endbetrag Netto"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                        if result.hasMidYearAdjustments,
                           let jan = result.monthlyBreakdown.first,
                           let dec = result.monthlyBreakdown.last {
                            KPICard(
                                title: "Monatsnetto (Jän → Dez)",
                                value: "\(viewModel.eur(jan.netto)) → \(viewModel.eur(dec.netto))",
                                subtitle: "Brutto: \(viewModel.eur(jan.grossCash)) → \(viewModel.eur(dec.grossCash))",
                                systemImage: "banknote.fill",
                                accentColor: .green
                            )
                        } else {
                            KPICard(
                                title: "Monatsnetto (laufend)",
                                value: viewModel.eur(monthly.netto),
                                subtitle: "Brutto: \(viewModel.eur(monthly.grossCash))",
                                systemImage: "banknote.fill",
                                accentColor: .green
                            )
                        }
                        KPICard(
                            title: "13. Gehalt (UZ)",
                            value: viewModel.eur(sz.urlaubszuschuss.netto),
                            subtitle: "Brutto: \(viewModel.eur(sz.urlaubszuschuss.gross)) · Netto: \(viewModel.eur(sz.urlaubszuschuss.netto))",
                            systemImage: "sun.max.fill",
                            accentColor: .blue
                        )
                        KPICard(
                            title: "14. Gehalt (WR)",
                            value: viewModel.eur(sz.weihnachtsremuneration.netto),
                            subtitle: "Brutto: \(viewModel.eur(sz.weihnachtsremuneration.gross)) · Netto: \(viewModel.eur(sz.weihnachtsremuneration.netto))",
                            systemImage: "snowflake",
                            accentColor: .indigo
                        )
                        KPICard(
                            title: "Endbetrag Jahresnetto (14×)",
                            value: viewModel.eur(result.annualNetto),
                            subtitle: "Jahresbrutto: \(viewModel.eur(result.annualGrossCash)) · Ø \(viewModel.eur(result.averageMonthlyNetto12))/Mo",
                            systemImage: "sum",
                            accentColor: .teal
                        )
                    }

                    if result.estimatedANVRefund > 0 {
                        CurrencyRow(
                            label: "Geschätzte ANV-Steuergutschrift (Lohnsteuerausgleich)",
                            value: "+\(viewModel.eur(result.estimatedANVRefund))",
                            detail: "Monatlich einbehaltene LSt \(viewModel.eur(result.annualLStWithheldMonthly)) − tatsächliche Jahres-Tarif-LSt \(viewModel.eur(result.annualLStActualTariff))",
                            isBold: true,
                            valueColor: .green
                        )
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func donutCard(result: AnnualPayrollResult) -> some View {
        let slices: [(name: String, amount: Double, color: Color)] = [
            ("Netto", result.annualNetto, .green),
            ("Sozialversicherung", result.annualSV, .orange),
            ("Lohnsteuer", result.annualLohnsteuer, .red)
        ]
        let total = max(1.0, result.annualGrossCash)

        SectionCard(
            title: "Jahresverteilung",
            subtitle: "Anteil am Jahresbrutto (\(viewModel.eur(result.annualGrossCash)))"
        ) {
            VStack(spacing: 14) {
                Chart(slices, id: \.name) { slice in
                    SectorMark(
                        angle: .value("Betrag", max(0.0, slice.amount)),
                        innerRadius: .ratio(0.58),
                        angularInset: 2
                    )
                    .foregroundStyle(slice.color)
                    .cornerRadius(4)
                }
                .frame(height: 190)
                .chartOverlay { _ in
                    VStack(spacing: 2) {
                        Text("Nettoquote")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text(viewModel.pct(result.annualNetto / total))
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                    }
                }

                VStack(spacing: 6) {
                    ForEach(slices, id: \.name) { slice in
                        HStack {
                            Circle()
                                .fill(slice.color)
                                .frame(width: 9, height: 9)
                            Text(slice.name)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(viewModel.eur(slice.amount))
                                .font(.caption.weight(.semibold))
                                .monospacedDigit()
                            Text("(\(viewModel.pct(slice.amount / total)))")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func breakdownCard(result: AnnualPayrollResult) -> some View {
        let m = result.monthly
        let uz = result.sonderzahlungen.urlaubszuschuss
        let wr = result.sonderzahlungen.weihnachtsremuneration

        SectionCard(
            title: "Detailabrechnung (Brutto → Abzüge → Netto)",
            subtitle: "Grenzsteuersatz: \(viewModel.pct(m.marginalTaxRate)) · Absetzbeträge: \(viewModel.eur(m.annualCreditsTotal))/Jahr"
        ) {
            VStack(alignment: .leading, spacing: 10) {
                Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("Position")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Monat (lfd.)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("13. (UZ)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("14. (WR)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text("Jahr (ges.)").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    Divider()

                    GridRow {
                        Text("Brutto (Geldbezug)")
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(viewModel.eur(m.grossCash)).monospacedDigit()
                        Text(viewModel.eur(uz.gross)).monospacedDigit()
                        Text(viewModel.eur(wr.gross)).monospacedDigit()
                        Text(viewModel.eur(result.annualGrossCash)).monospacedDigit().fontWeight(.semibold)
                    }

                    if m.sachbezug > 0 {
                        GridRow {
                            Text("Sachbezug (unbar)")
                                .foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(viewModel.eur(m.sachbezug)).monospacedDigit().foregroundStyle(.secondary)
                            Text("–").foregroundStyle(.tertiary)
                            Text("–").foregroundStyle(.tertiary)
                            Text(viewModel.eur(m.sachbezug * 12.0)).monospacedDigit().foregroundStyle(.secondary)
                        }
                    }

                    GridRow {
                        Text("Sozialversicherung (DN)")
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("-\(viewModel.eur(m.sv.total))").monospacedDigit().foregroundStyle(.orange)
                        Text("-\(viewModel.eur(uz.sv.total))").monospacedDigit().foregroundStyle(.orange)
                        Text("-\(viewModel.eur(wr.sv.total))").monospacedDigit().foregroundStyle(.orange)
                        Text("-\(viewModel.eur(result.annualSV))").monospacedDigit().foregroundStyle(.orange)
                    }

                    GridRow {
                        Text("Lohnsteuer")
                            .foregroundStyle(.red)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text("-\(viewModel.eur(m.lohnsteuer))").monospacedDigit().foregroundStyle(.red)
                        Text("-\(viewModel.eur(uz.lohnsteuerTotal))").monospacedDigit().foregroundStyle(.red)
                        Text("-\(viewModel.eur(wr.lohnsteuerTotal))").monospacedDigit().foregroundStyle(.red)
                        Text("-\(viewModel.eur(result.annualLohnsteuer))").monospacedDigit().foregroundStyle(.red)
                    }

                    Divider()

                    GridRow {
                        Text("Endbetrag Netto")
                            .fontWeight(.bold)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(viewModel.eur(m.netto)).monospacedDigit().fontWeight(.bold).foregroundStyle(.green)
                        Text(viewModel.eur(uz.netto)).monospacedDigit().fontWeight(.bold).foregroundStyle(.green)
                        Text(viewModel.eur(wr.netto)).monospacedDigit().fontWeight(.bold).foregroundStyle(.green)
                        Text(viewModel.eur(result.annualNetto)).monospacedDigit().fontWeight(.bold).foregroundStyle(.green)
                    }
                }
                .font(.callout)

                DisclosureGroup("Sozialversicherung im Detail (Monat laufend vs. SZ)", isExpanded: $uiState.showSVDetails) {
                    VStack(spacing: 4) {
                        Divider().padding(.vertical, 4)
                        CurrencyRow(label: "Beitragsgrundlage laufend", value: viewModel.eur(m.sv.beitragsgrundlage), detail: m.sv.isCappedAtHBG ? "Gedeckelt mit HBG 6.930 €" : nil)
                        CurrencyRow(label: "Krankenversicherung (3,87 %)", value: viewModel.eur(m.sv.kv))
                        CurrencyRow(label: "Pensionsversicherung (10,25 %)", value: viewModel.eur(m.sv.pv))
                        CurrencyRow(label: "Arbeitslosenversicherung (\(viewModel.pct(m.sv.avRate)))", value: viewModel.eur(m.sv.av), detail: "Staffel § 2a AMPFG: 0 % / 1 % / 2 % / 2,95 %")
                        CurrencyRow(label: "Arbeiterkammerumlage (0,50 %)", value: viewModel.eur(m.sv.ak), detail: "Entfällt bei 13./14. Gehalt")
                        CurrencyRow(label: "Wohnbauförderung (\(viewModel.salaryInput.bundesland.isWien ? "0,75 % Wien" : "0,50 %"))", value: viewModel.eur(m.sv.wf), detail: "Entfällt bei 13./14. Gehalt")
                        Divider()
                        CurrencyRow(label: "Gesamt-SV laufend", value: viewModel.eur(m.sv.total), isBold: true)
                    }
                    .padding(.top, 4)
                }
            }
        }
    }
}
