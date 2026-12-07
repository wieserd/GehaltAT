import SwiftUI
import GehaltATCore

struct KuendigungView: View {
    @ObservedObject var viewModel: SalaryViewModel

    var body: some View {
        let term = viewModel.terminationResult

        VStack(alignment: .leading, spacing: 18) {
            // 1. EINGABEN
            SectionCard(
                title: "Kündigung zum Stichtag – Rahmenbedingungen",
                subtitle: "Berechnung der Endabrechnung nach österreichischem Arbeits- und Steuerrecht 2026"
            ) {
                VStack(alignment: .leading, spacing: 12) {
                    Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                        GridRow {
                            Text("Eintrittsdatum")
                                .foregroundStyle(.secondary)
                            DatePicker(
                                "Eintrittsdatum",
                                selection: $viewModel.terminationInput.eintrittsdatum,
                                displayedComponents: .date
                            )
                            .labelsHidden()
                        }

                        GridRow {
                            Text("Austrittsdatum (Stichtag)")
                                .foregroundStyle(.secondary)
                            DatePicker(
                                "Stichtag",
                                selection: $viewModel.terminationInput.stichtag,
                                displayedComponents: .date
                            )
                            .labelsHidden()
                        }

                        GridRow {
                            Text("Beendigungsart")
                                .foregroundStyle(.secondary)
                            Picker("Beendigungsart", selection: $viewModel.terminationInput.kuendigungsart) {
                                ForEach(Kuendigungsart.allCases) { art in
                                    Text(art.displayName).tag(art)
                                }
                            }
                            .labelsHidden()
                        }

                        GridRow {
                            Text("Aliquotierungsbasis")
                                .foregroundStyle(.secondary)
                            Picker("Aliquotierung", selection: $viewModel.terminationInput.aliquotierungBasis) {
                                ForEach(AliquotierungBasis.allCases) { basis in
                                    Text(basis.displayName).tag(basis)
                                }
                            }
                            .labelsHidden()
                        }
                    }

                    if viewModel.terminationInput.kuendigungsart == .begruendeteEntlassung {
                        Toggle(
                            "Kollektivvertrag sieht Verlust offener Sonderzahlungen vor",
                            isOn: $viewModel.terminationInput.szVerlustBeiEntlassung
                        )
                    }
                }
            }

            SalaryAdjustmentsCard(viewModel: viewModel)

            if !term.isValidDateRange {
                InfoBanner(
                    text: "Das Austrittsdatum (Stichtag) muss am oder nach dem Eintrittsdatum liegen.",
                    style: .warning
                )
            } else {
                SectionCard(
                    title: "Bereits erhaltene Sonderzahlungen im Austrittsjahr \(String(term.year))",
                    subtitle: "Zur Ermittlung einer Nachzahlung (+) oder Rückverrechnung (-)"
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                            GridRow {
                                Text("Bereits erhaltenes 13. Gehalt (UZ)")
                                    .foregroundStyle(.secondary)
                                HStack {
                                    TextField(
                                        "UZ erhalten",
                                        value: $viewModel.terminationInput.alreadyPaidUZBrutto,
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
                                Text("Bereits erhaltenes 14. Gehalt (WR)")
                                    .foregroundStyle(.secondary)
                                HStack {
                                    TextField(
                                        "WR erhalten",
                                        value: $viewModel.terminationInput.alreadyPaidWRBrutto,
                                        format: .number.precision(.fractionLength(0...2))
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 130)
                                    .monospacedDigit()
                                    Text("€ brutto")
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Text("Schnellauswahl:")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Button("Noch nichts erhalten") { viewModel.setPaidNone() }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                Button("13. (UZ) voll erhalten") { viewModel.setPaidUZFull() }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                Button("13. & 14. voll erhalten") { viewModel.setPaidBothFull() }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                            }
                        }
                    }
                }

                SectionCard(
                    title: "Urlaubsersatzleistung (§ 10 UrlG / § 67 Abs. 8 lit. d EStG)",
                    subtitle: "Offener Urlaub wird inklusive anteiligem 13./14. Gehalt abgegolten",
                    badge: term.uel.map { "\(viewModel.daysFormat($0.gesamtOffeneTage)) Tage offen" }
                ) {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Urlaubsersatzleistung berechnen", isOn: $viewModel.terminationInput.includeUrlaubsersatzleistung)

                        if viewModel.terminationInput.includeUrlaubsersatzleistung {
                            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 10) {
                                GridRow {
                                    Text("Arbeitswoche / Teiler")
                                        .foregroundStyle(.secondary)
                                    Picker("Urlaubsmodell", selection: $viewModel.terminationInput.urlaubsmodell) {
                                        ForEach(Urlaubsmodell.allCases) { mod in
                                            Text(mod.displayName).tag(mod)
                                        }
                                    }
                                    .labelsHidden()
                                }

                                GridRow {
                                    Text("Urlaubsjahr")
                                        .foregroundStyle(.secondary)
                                    Picker("Urlaubsjahr", selection: $viewModel.terminationInput.urlaubsjahrModus) {
                                        ForEach(UrlaubsjahrModus.allCases) { mod in
                                            Text(mod.displayName).tag(mod)
                                        }
                                    }
                                    .labelsHidden()
                                }

                                GridRow {
                                    Text("Bereits verbrauchter Urlaub (lfd. Jahr)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "Konsumiert",
                                            value: $viewModel.terminationInput.konsumierteUrlaubstage,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 90)
                                        .monospacedDigit()
                                        if let uel = term.uel {
                                            Text("Tage (aliquoter Anspruch: \(viewModel.daysFormat(uel.aliquoteTageLaufendesJahr)) Tage)")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }

                                GridRow {
                                    Text("Alturlaub aus Vorjahren (unaliquotiert)")
                                        .foregroundStyle(.secondary)
                                    HStack {
                                        TextField(
                                            "Alturlaub",
                                            value: $viewModel.terminationInput.alturlaubTage,
                                            format: .number.precision(.fractionLength(0...2))
                                        )
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 90)
                                        .monospacedDigit()
                                        Text("Tage")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }

                            if let uel = term.uel, uel.gesamtOffeneTage > 0 {
                                Divider()
                                CurrencyRow(
                                    label: "UEL Brutto gesamt (\(viewModel.daysFormat(uel.gesamtOffeneTage)) Tage)",
                                    value: viewModel.eur(uel.totalBrutto),
                                    detail: "Laufend \(viewModel.eur(uel.laufendBrutto)) + SZ-Anteil \(viewModel.eur(uel.szAnteilBrutto))"
                                )
                                CurrencyRow(
                                    label: "UEL SV & LSt",
                                    value: "SV -\(viewModel.eur(uel.svTotal)) · LSt -\(viewModel.eur(uel.lohnsteuerTotal))",
                                    detail: "SV-Verlängerung: +\(uel.svVerlaengerungKalendertage) Kalendertage bis \(viewModel.shortDate(uel.svEndeDatum))"
                                )
                                CurrencyRow(
                                    label: "UEL Netto",
                                    value: viewModel.eur(uel.nettoTotal),
                                    isBold: true,
                                    valueColor: .green
                                )
                            }
                        }
                    }
                }

                // 2. ALLE BERECHNUNGEN VORHER (Positionen + Lohnzettel-Schema)
                SectionCard(
                    title: "Berechnungsdetails zum Stichtag \(viewModel.shortDate(viewModel.terminationInput.stichtag))",
                    subtitle: "Aliquotierung \(String(term.year)): \(term.daysEmployedInYear) / \(term.daysInYear) Kalendertage = \(viewModel.pct(term.aliquotFactor))"
                ) {
                    VStack(alignment: .leading, spacing: 8) {
                        CurrencyRow(
                            label: "1. Laufendes Gehalt Austrittsmonat (\(term.exitMonthWorkedDays)/\(term.exitMonthTotalDays) Tage)",
                            value: "Brutto \(viewModel.eur(term.exitMonthGross)) · Netto \(viewModel.eur(term.exitMonthNetto))",
                            detail: "SV -\(viewModel.eur(term.exitMonthSV)) · LSt -\(viewModel.eur(term.exitMonthLSt))"
                        )

                        Divider()

                        CurrencyRow(
                            label: "2. 13. Gehalt (UZ) – Anteiliger Anspruch",
                            value: "Brutto \(viewModel.eur(term.uzAnspruchBrutto)) · Netto \(viewModel.eur(term.uzAnspruchNetto))",
                            detail: "Bereits erhalten: \(viewModel.eur(term.uzBereitsErhaltenBrutto)) brutto → Differenz: \(viewModel.signedEur(term.uzDifferenzBrutto)) brutto",
                            valueColor: term.uzDifferenzBrutto < -0.005 ? .red : .blue
                        )

                        CurrencyRow(
                            label: "3. 14. Gehalt (WR) – Anteiliger Anspruch",
                            value: "Brutto \(viewModel.eur(term.wrAnspruchBrutto)) · Netto \(viewModel.eur(term.wrAnspruchNetto))",
                            detail: "Bereits erhalten: \(viewModel.eur(term.wrBereitsErhaltenBrutto)) brutto → Differenz: \(viewModel.signedEur(term.wrDifferenzBrutto)) brutto",
                            valueColor: term.wrDifferenzBrutto < -0.005 ? .red : .indigo
                        )

                        CurrencyRow(
                            label: "   Sonderzahlungs-Differenz (Nachzahlung / Rückverrechnung)",
                            value: "Brutto \(viewModel.signedEur(term.szDifferenzGesamtBrutto)) · Netto \(viewModel.signedEur(term.szDifferenzNetto))",
                            detail: "SV-Diff \(viewModel.signedEur(-term.szDifferenzSV)) · LSt-Diff \(viewModel.signedEur(-term.szDifferenzLSt))",
                            valueColor: term.szDifferenzNetto < -0.005 ? .red : .green
                        )

                        if let uel = term.uel, uel.totalBrutto > 0 {
                            Divider()
                            CurrencyRow(
                                label: "4. Urlaubsersatzleistung (\(viewModel.daysFormat(uel.gesamtOffeneTage)) Tage)",
                                value: "Brutto +\(viewModel.eur(uel.totalBrutto)) · Netto +\(viewModel.eur(uel.nettoTotal))",
                                detail: "SV -\(viewModel.eur(uel.svTotal)) · LSt -\(viewModel.eur(uel.lohnsteuerTotal))",
                                valueColor: .green
                            )
                        }

                        Divider()

                        CurrencyRow(
                            label: "5. Kontrollsechstel-Check (§ 77 Abs. 4a EStG)",
                            value: viewModel.eur(term.kontrollsechstel),
                            detail: "1/6 von \(viewModel.eur(term.ytdLaufendBrutto)) YTD-Laufend · Überhang: \(viewModel.eur(term.kontrollsechstelUeberhang))",
                            valueColor: term.kontrollsechstelUeberhang > 0 ? .orange : .secondary
                        )
                    }
                }

                // Eigene Section: Sonderzahlungs-Differenz – Aufschlüsselung
                SectionCard(
                    title: "Sonderzahlungs-Differenz – Aufschlüsselung",
                    subtitle: "Vergleich anteiliger Anspruch bis Stichtag (Soll) vs. bereits erhalten (Ist)",
                    badge: viewModel.signedEur(term.szDifferenzNetto)
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Anteiliger Anspruch bis Stichtag (Soll)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "13. Gehalt (Urlaubszuschuss) Anspruch",
                            value: "Brutto \(viewModel.eur(term.uzAnspruchBrutto)) · Netto \(viewModel.eur(term.uzAnspruchNetto))",
                            detail: "SV -\(viewModel.eur(term.uzClaimSV)) · LSt -\(viewModel.eur(term.uzClaimLSt))"
                        )
                        CurrencyRow(
                            label: "14. Gehalt (Weihnachtsgeld) Anspruch",
                            value: "Brutto \(viewModel.eur(term.wrAnspruchBrutto)) · Netto \(viewModel.eur(term.wrAnspruchNetto))",
                            detail: "SV -\(viewModel.eur(term.wrClaimSV)) · LSt -\(viewModel.eur(term.wrClaimLSt))"
                        )
                        CurrencyRow(
                            label: "Zwischensumme Anspruch SZ (Soll)",
                            value: "Brutto \(viewModel.eur(term.uzAnspruchBrutto + term.wrAnspruchBrutto)) · Netto \(viewModel.eur(term.szClaimNettoTotal))",
                            detail: "SV -\(viewModel.eur(term.szClaimSVTotal)) · LSt -\(viewModel.eur(term.szClaimLStBeguenstigt + term.szClaimLStUeberhang))",
                            isBold: true
                        )

                        Divider().padding(.vertical, 4)

                        Text("2. Bereits im Austrittsjahr erhalten (Ist)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "13. Gehalt (UZ) bereits erhalten",
                            value: "Brutto \(viewModel.eur(term.uzBereitsErhaltenBrutto)) · Netto \(viewModel.eur(term.uzPaidNetto))"
                        )
                        CurrencyRow(
                            label: "14. Gehalt (WR) bereits erhalten",
                            value: "Brutto \(viewModel.eur(term.wrBereitsErhaltenBrutto)) · Netto \(viewModel.eur(term.wrPaidNetto))"
                        )
                        CurrencyRow(
                            label: "Zwischensumme bereits erhalten (Ist)",
                            value: "Brutto \(viewModel.eur(term.uzBereitsErhaltenBrutto + term.wrBereitsErhaltenBrutto)) · Netto \(viewModel.eur(term.szPaidNettoTotal))",
                            detail: "SV -\(viewModel.eur(term.szPaidSVTotal)) · LSt -\(viewModel.eur(term.szPaidLStTotal))",
                            isBold: true
                        )

                        Divider().padding(.vertical, 4)

                        Text("3. Differenz (Soll − Ist = Nachzahlung / Rückverrechnung)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "Differenz 13. Gehalt (UZ) Brutto",
                            value: viewModel.signedEur(term.uzDifferenzBrutto),
                            valueColor: term.uzDifferenzBrutto < -0.005 ? .red : (term.uzDifferenzBrutto > 0.005 ? .green : .primary)
                        )
                        CurrencyRow(
                            label: "Differenz 14. Gehalt (WR) Brutto",
                            value: viewModel.signedEur(term.wrDifferenzBrutto),
                            valueColor: term.wrDifferenzBrutto < -0.005 ? .red : (term.wrDifferenzBrutto > 0.005 ? .green : .primary)
                        )
                        CurrencyRow(
                            label: "Sonderzahlungs-Differenz Brutto gesamt",
                            value: viewModel.signedEur(term.szDifferenzGesamtBrutto),
                            isBold: true
                        )
                        CurrencyRow(
                            label: "SV-Differenz SZ (Soll − Ist)",
                            value: viewModel.signedEur(-term.szDifferenzSV),
                            valueColor: .orange
                        )
                        CurrencyRow(
                            label: "LSt-Differenz SZ (Soll − Ist)",
                            value: viewModel.signedEur(-term.szDifferenzLSt),
                            valueColor: .red
                        )

                        CurrencyRow(
                            label: "Sonderzahlungs-Differenz Netto",
                            value: viewModel.signedEur(term.szDifferenzNetto),
                            detail: "Anspruch Netto \(viewModel.eur(term.szClaimNettoTotal)) − erhalten Netto \(viewModel.eur(term.szPaidNettoTotal))",
                            isBold: true,
                            valueColor: term.szDifferenzNetto >= 0 ? .green : .red
                        )
                        .padding(10)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill((term.szDifferenzNetto >= 0 ? Color.green : Color.red).opacity(0.09))
                        }
                    }
                }

                LohnzettelCard(
                    title: "Endabrechnung im Lohnzettel-Schema",
                    subtitle: "Alle 12 gesetzlichen Positionen für Austrittsmonat, Sonderzahlungen & UEL",
                    breakdown: term.lohnzettelEndabrechnung,
                    viewModel: viewModel
                )

                // Eigene Section: Sozialversicherung gesamt – Aufschlüsselung
                SectionCard(
                    title: "Sozialversicherung gesamt – Aufschlüsselung",
                    subtitle: "Dienstnehmeranteile für Austrittsmonat, Sonderzahlungen & Urlaubsersatzleistung",
                    badge: "-\(viewModel.eur(term.endabrechnungSV))"
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        let svLfd = term.exitMonthSVBreakdown
                        Text("1. Laufender Bezug (Austrittsmonat: \(term.exitMonthWorkedDays)/\(term.exitMonthTotalDays) Tage)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "Beitragsgrundlage laufend",
                            value: viewModel.eur(svLfd.beitragsgrundlage),
                            detail: svLfd.isGeringfuegig ? "Geringfügig (0 % DN-SV)" : (svLfd.isCappedAtHBG ? "Gedeckelt durch HBG" : nil)
                        )
                        CurrencyRow(label: "Krankenversicherung (3,87 %)", value: "-\(viewModel.eur(svLfd.kv))", valueColor: .orange)
                        CurrencyRow(label: "Pensionsversicherung (10,25 %)", value: "-\(viewModel.eur(svLfd.pv))", valueColor: .orange)
                        CurrencyRow(label: "Arbeitslosenversicherung (\(viewModel.pct(svLfd.avRate)))", value: "-\(viewModel.eur(svLfd.av))", valueColor: .orange)
                        CurrencyRow(label: "Arbeiterkammerumlage (0,50 %)", value: "-\(viewModel.eur(svLfd.ak))", valueColor: .orange)
                        CurrencyRow(
                            label: "Wohnbauförderung (\(viewModel.salaryInput.bundesland.isWien ? "0,75 % Wien" : "0,50 %"))",
                            value: "-\(viewModel.eur(svLfd.wf))",
                            valueColor: .orange
                        )
                        CurrencyRow(
                            label: "Zwischensumme SV-Beitrag laufend",
                            value: "-\(viewModel.eur(term.exitMonthSV))",
                            isBold: true,
                            valueColor: .orange
                        )

                        Divider().padding(.vertical, 4)

                        Text("2. Sonderzahlungen (13. & 14. Gehalt – Differenz; ohne AK & WF)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(label: "KV-Anteil SZ (3,87 %, Differenz)", value: viewModel.signedEur(-term.szDiffKV), valueColor: .orange)
                        CurrencyRow(label: "PV-Anteil SZ (10,25 %, Differenz)", value: viewModel.signedEur(-term.szDiffPV), valueColor: .orange)
                        CurrencyRow(label: "AV-Anteil SZ (Differenz)", value: viewModel.signedEur(-term.szDiffAV), valueColor: .orange)
                        CurrencyRow(
                            label: "Zwischensumme SV-Beitrag SZ (Differenz)",
                            value: viewModel.signedEur(-term.szDifferenzSV),
                            detail: "Anspruch-SV \(viewModel.eur(term.szClaimSVTotal)) − bereits einbehalten \(viewModel.eur(term.szPaidSVTotal))",
                            isBold: true,
                            valueColor: .orange
                        )

                        if let uel = term.uel, uel.totalBrutto > 0 {
                            Divider().padding(.vertical, 4)
                            Text("3. Urlaubsersatzleistung (UEL)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            CurrencyRow(label: "SV UEL laufender Anteil", value: "-\(viewModel.eur(uel.svLaufend))", valueColor: .orange)
                            CurrencyRow(label: "SV UEL Sonderzahlungsanteil", value: "-\(viewModel.eur(uel.svSZ))", valueColor: .orange)
                            CurrencyRow(
                                label: "Zwischensumme SV-Beitrag UEL",
                                value: "-\(viewModel.eur(uel.svTotal))",
                                detail: "SV-Verlängerung +\(uel.svVerlaengerungKalendertage) Tage bis \(viewModel.shortDate(uel.svEndeDatum))",
                                isBold: true,
                                valueColor: .orange
                            )
                        }

                        Divider().padding(.vertical, 4)

                        CurrencyRow(
                            label: "Sozialversicherung gesamt",
                            value: "-\(viewModel.eur(term.endabrechnungSV))",
                            isBold: true,
                            valueColor: .orange
                        )
                        .padding(10)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.orange.opacity(0.09))
                        }
                    }
                }

                // Eigene Section: Lohnsteuer gesamt – Aufschlüsselung
                SectionCard(
                    title: "Lohnsteuer gesamt – Aufschlüsselung",
                    subtitle: "Tarifsteuer laufend, § 67 Begünstigung, Kontrollsechstel & Urlaubsersatzleistung",
                    badge: "-\(viewModel.eur(term.endabrechnungLSt))"
                ) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("1. Laufender Bezug (Austrittsmonat)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "LSt-Beitrag laufend (Austrittsmonat)",
                            value: "-\(viewModel.eur(term.exitMonthLSt))",
                            detail: "\(term.exitMonthWorkedDays)/\(term.exitMonthTotalDays) Tage · Grenzsteuersatz \(viewModel.pct(term.exitMonthMarginalTaxRate))",
                            isBold: true,
                            valueColor: .red
                        )

                        Divider().padding(.vertical, 4)

                        Text("2. Sonderzahlungen (13. & 14. Gehalt – Differenz)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        CurrencyRow(
                            label: "LSt § 67 Abs. 1 begünstigt (Differenz)",
                            value: viewModel.signedEur(-term.szDiffLStBeguenstigt),
                            detail: "6 % fester Steuersatz nach 620 € Freibetrag / Freigrenze / Einschleifregelung",
                            valueColor: .red
                        )
                        CurrencyRow(
                            label: "LSt Kontrollsechstel-Überhang § 67 Abs. 2 (Differenz)",
                            value: viewModel.signedEur(-term.szDiffLStUeberhang),
                            detail: term.kontrollsechstelUeberhang > 0
                                ? "Überhang \(viewModel.eur(term.kontrollsechstelUeberhang)) zum Tarif besteuert"
                                : "Kein Kontrollsechstel-Überhang",
                            valueColor: .red
                        )
                        CurrencyRow(
                            label: "Zwischensumme LSt-Beitrag SZ (Differenz)",
                            value: viewModel.signedEur(-term.szDifferenzLSt),
                            detail: "Anspruch-LSt \(viewModel.eur(term.szClaimLStBeguenstigt + term.szClaimLStUeberhang)) − bereits einbehalten \(viewModel.eur(term.szPaidLStTotal))",
                            isBold: true,
                            valueColor: .red
                        )

                        if let uel = term.uel, uel.totalBrutto > 0 {
                            Divider().padding(.vertical, 4)
                            Text("3. Urlaubsersatzleistung (§ 67 Abs. 8 lit. d EStG)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            CurrencyRow(label: "LSt UEL laufender Anteil (Tarif)", value: "-\(viewModel.eur(uel.lstLaufend))", valueColor: .red)
                            CurrencyRow(label: "LSt UEL SZ-Anteil (6 % begünstigt)", value: "-\(viewModel.eur(uel.lstSZBeguenstigt))", valueColor: .red)
                            if uel.lstSZUeberhang > 0 {
                                CurrencyRow(label: "LSt UEL SZ-Überhang (Tarif)", value: "-\(viewModel.eur(uel.lstSZUeberhang))", valueColor: .red)
                            }
                            CurrencyRow(
                                label: "Zwischensumme LSt-Beitrag UEL",
                                value: "-\(viewModel.eur(uel.lohnsteuerTotal))",
                                isBold: true,
                                valueColor: .red
                            )
                        }

                        Divider().padding(.vertical, 4)

                        CurrencyRow(
                            label: "Lohnsteuer gesamt",
                            value: "-\(viewModel.eur(term.endabrechnungLSt))",
                            isBold: true,
                            valueColor: .red
                        )
                        .padding(10)
                        .background {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.red.opacity(0.09))
                        }
                    }
                }

                // Rechtliche Hinweise
                ForEach(Array(term.hinweise.enumerated()), id: \.offset) { idx, hinweis in
                    let style: BannerStyle = idx == 0 ? .info : (hinweis.contains("Achtung") || hinweis.contains("Überhang") ? .warning : .info)
                    InfoBanner(text: hinweis, style: style)
                }

                // 3. ENDBETRAG NETTO GANZ AM SCHLUSS
                SectionCard(
                    title: "Endergebnis – Endabrechnung zum Stichtag",
                    subtitle: "Gesamtauszahlung inklusive Austrittsmonat, anteiligem 13./14. Gehalt & UEL",
                    badge: "Endbetrag Netto"
                ) {
                    VStack(spacing: 6) {
                        CurrencyRow(label: "Endabrechnung Brutto gesamt", value: viewModel.eur(term.endabrechnungBrutto), isBold: true)
                        CurrencyRow(label: "Sozialversicherung gesamt (lfd. + SZ)", value: "-\(viewModel.eur(term.endabrechnungSV))", valueColor: .orange)
                        CurrencyRow(label: "Lohnsteuer gesamt (lfd. + SZ)", value: "-\(viewModel.eur(term.endabrechnungLSt))", valueColor: .red)
                        Divider()
                        CurrencyRow(
                            label: "Endbetrag Netto (Endabrechnung)",
                            value: viewModel.eur(term.endabrechnungNetto),
                            isBold: true,
                            valueColor: term.endabrechnungNetto >= 0 ? .green : .red
                        )
                        .padding(12)
                        .background {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.green.opacity(0.09))
                        }
                    }
                }
            }
        }
    }
}
