import SwiftUI
import GehaltATCore

struct KPICard: View {
    let title: String
    let value: String
    let subtitle: String?
    let systemImage: String
    let accentColor: Color

    init(
        title: String,
        value: String,
        subtitle: String? = nil,
        systemImage: String,
        accentColor: Color = .accentColor
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.accentColor = accentColor
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(accentColor)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Text(value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.75)
                .lineLimit(1)

            if let subtitle, !subtitle.isEmpty {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(.background.secondary)
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(accentColor.opacity(0.20), lineWidth: 1)
                }
        }
    }
}

struct SectionCard<Content: View>: View {
    let title: String
    let subtitle: String?
    let badge: String?
    @ViewBuilder let content: () -> Content

    init(
        title: String,
        subtitle: String? = nil,
        badge: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.subtitle = subtitle
        self.badge = badge
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if let badge, !badge.isEmpty {
                    Text(badge)
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                        .foregroundStyle(Color.accentColor)
                }
            }

            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(.background.secondary)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                }
        }
    }
}

struct CurrencyRow: View {
    let label: String
    let value: String
    var detail: String? = nil
    var isBold: Bool = false
    var valueColor: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(label)
                    .font(isBold ? .body.weight(.semibold) : .body)
                    .foregroundStyle(isBold ? .primary : .secondary)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
            Text(value)
                .font(isBold ? .body.weight(.bold) : .body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(valueColor)
        }
        .padding(.vertical, 2)
    }
}

enum BannerStyle {
    case info
    case warning
    case success

    var color: Color {
        switch self {
        case .info: return .blue
        case .warning: return .orange
        case .success: return .green
        }
    }

    var icon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .success: return "checkmark.circle.fill"
        }
    }
}

struct InfoBanner: View {
    let text: String
    var style: BannerStyle = .info

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: style.icon)
                .foregroundStyle(style.color)
                .font(.body)
                .padding(.top, 1)
            Text(text)
                .font(.callout)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(style.color.opacity(0.10))
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(style.color.opacity(0.25), lineWidth: 1)
                }
        }
    }
}

struct LohnzettelCard: View {
    let title: String
    let subtitle: String?
    let breakdown: LohnzettelBreakdown
    @ObservedObject var viewModel: SalaryViewModel

    init(
        title: String,
        subtitle: String? = nil,
        breakdown: LohnzettelBreakdown,
        viewModel: SalaryViewModel
    ) {
        self.title = title
        self.subtitle = subtitle
        self.breakdown = breakdown
        self.viewModel = viewModel
    }

    var body: some View {
        SectionCard(title: title, subtitle: subtitle, badge: "L16-Schema") {
            VStack(alignment: .leading, spacing: 6) {
                Text("Laufende Bezüge & Abzüge")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                CurrencyRow(
                    label: "Bezüge ohne § 26 EStG / Entgelt",
                    value: viewModel.eur(breakdown.bezuegeOhne26Entgelt),
                    detail: "Steuer- & SV-Ausgangsbasis (inkl. Sachbezug, ohne § 26)"
                )
                CurrencyRow(
                    label: "Zulagen, Zuschläge § 68 EStG",
                    value: viewModel.eur(breakdown.zulagenZuschlaege68),
                    detail: "Steuerfreier Anteil (SFN / SEG / ÜSt-Zuschläge)"
                )
                CurrencyRow(
                    label: "Steuerfrei § 26 EStG",
                    value: viewModel.eur(breakdown.steuerfrei26),
                    detail: "SV- & LSt-frei (Diäten, km-Geld, Telearbeit)"
                )
                CurrencyRow(
                    label: "Steuerfrei § 3 und § 124 EStG",
                    value: viewModel.eur(breakdown.steuerfrei3Und124),
                    detail: "Z. B. Essensbons, Jobticket, Mitarbeiterprämie"
                )
                CurrencyRow(
                    label: "SV-Beitrag lfd.",
                    value: "-\(viewModel.eur(breakdown.svBeitragLaufend))",
                    valueColor: .orange
                )
                CurrencyRow(
                    label: "LSt-Beitrag lfd.",
                    value: "-\(viewModel.eur(breakdown.lstBeitragLaufend))",
                    valueColor: .red
                )

                Divider().padding(.vertical, 4)

                Text("Sonderzahlungen & sonstige Bezüge (§ 67 EStG)")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                CurrencyRow(
                    label: "Bezüge § 67 (1, 2) EStG",
                    value: viewModel.signedEur(breakdown.bezuege67Abs1Und2),
                    detail: "13./14. Gehalt & Boni innerhalb Jahressechstel"
                )
                CurrencyRow(
                    label: "Jahressechstel",
                    value: viewModel.eur(breakdown.jahressechstel),
                    detail: "Begünstigter Rahmen (1/6 laufender Jahresbezüge)"
                )
                CurrencyRow(
                    label: "Überhang § 67 (1, 2) EStG",
                    value: viewModel.eur(breakdown.ueberhang67Abs1Und2),
                    detail: "Über Jahressechstel → Besteuerung zum Tarif",
                    valueColor: breakdown.ueberhang67Abs1Und2 > 0 ? .orange : .primary
                )
                CurrencyRow(
                    label: "Bezüge § 67 (3-8) EStG",
                    value: viewModel.eur(breakdown.bezuege67Abs3Bis8),
                    detail: "Z. B. Abfertigung, Urlaubsersatzleistung, Nachzahlungen"
                )
                CurrencyRow(
                    label: "SV Beitrag SZ",
                    value: viewModel.signedEur(-breakdown.svBeitragSZ),
                    valueColor: .orange
                )
                CurrencyRow(
                    label: "LSt Beitrag SZ",
                    value: viewModel.signedEur(-breakdown.lstBeitragSZ),
                    valueColor: .red
                )

                Divider().padding(.vertical, 4)

                CurrencyRow(
                    label: "Endbetrag Netto",
                    value: viewModel.eur(breakdown.endbetragNetto),
                    isBold: true,
                    valueColor: breakdown.endbetragNetto >= 0 ? .green : .red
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

struct SalaryAdjustmentsContent: View {
    @ObservedObject var viewModel: SalaryViewModel

    private func adjustmentIndex(id: UUID) -> Int? {
        viewModel.salaryInput.gehaltsanpassungen.firstIndex { $0.id == id }
    }

    var body: some View {
        let annual = viewModel.annualResult
        let adjustments = viewModel.salaryInput.gehaltsanpassungen

        VStack(alignment: .leading, spacing: 12) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Text("Hinzufügen:")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("+3 % KV (ab Mai)") {
                        viewModel.addSalaryAdjustment(effectiveMonth: 5, percentIncrease: 3.0, label: "KV-Erhöhung (+3 %)")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("+5 % (ab Jul)") {
                        viewModel.addSalaryAdjustment(effectiveMonth: 7, percentIncrease: 5.0, label: "Gehaltserhöhung (+5 %)")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("+10 % (ab Jul)") {
                        viewModel.addSalaryAdjustment(effectiveMonth: 7, percentIncrease: 10.0, label: "Beförderung (+10 %)")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button("Eigene Anpassung") {
                        viewModel.addSalaryAdjustment(effectiveMonth: 7, percentIncrease: nil, label: "Anpassung")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            if adjustments.isEmpty {
                Text("Keine unterjährigen Gehaltsanpassungen hinterlegt. Fügen Sie oben eine KV-Erhöhung, Beförderung oder Teilzeitänderung hinzu.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 10) {
                    ForEach(adjustments) { adj in
                        let rowID = adj.id
                        HStack(alignment: .center, spacing: 10) {
                            TextField(
                                "Bezeichnung",
                                text: Binding(
                                    get: {
                                        guard let idx = adjustmentIndex(id: rowID) else { return adj.bezeichnung }
                                        return viewModel.salaryInput.gehaltsanpassungen[idx].bezeichnung
                                    },
                                    set: { newVal in
                                        guard let idx = adjustmentIndex(id: rowID) else { return }
                                        viewModel.salaryInput.gehaltsanpassungen[idx].bezeichnung = newVal
                                    }
                                )
                            )
                            .textFieldStyle(.roundedBorder)
                            .frame(minWidth: 130)

                            Picker(
                                "Ab Monat",
                                selection: Binding(
                                    get: {
                                        guard let idx = adjustmentIndex(id: rowID) else { return adj.effectiveMonth }
                                        return viewModel.salaryInput.gehaltsanpassungen[idx].effectiveMonth
                                    },
                                    set: { newMonth in
                                        guard let idx = adjustmentIndex(id: rowID) else { return }
                                        viewModel.salaryInput.gehaltsanpassungen[idx].effectiveMonth = newMonth
                                        viewModel.salaryInput.gehaltsanpassungen.sort { $0.effectiveMonth < $1.effectiveMonth }
                                    }
                                )
                            ) {
                                ForEach(2...12, id: \.self) { m in
                                    Text("ab \(SalaryViewModel.monthName(m))").tag(m)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 100)

                            HStack(spacing: 4) {
                                TextField(
                                    "Neues Brutto",
                                    value: Binding(
                                        get: {
                                            guard let idx = adjustmentIndex(id: rowID) else { return adj.newGrossMonthly }
                                            return viewModel.salaryInput.gehaltsanpassungen[idx].newGrossMonthly
                                        },
                                        set: { newGross in
                                            guard let idx = adjustmentIndex(id: rowID) else { return }
                                            viewModel.salaryInput.gehaltsanpassungen[idx].newGrossMonthly = max(0.0, newGross)
                                        }
                                    ),
                                    format: .number.precision(.fractionLength(0...2))
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 105)
                                .monospacedDigit()
                                Text("€")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            if viewModel.salaryInput.gehaltsmodell == .ueberstundenpauschale {
                                HStack(spacing: 4) {
                                    Text("ÜP:")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    TextField(
                                        "Neue ÜP",
                                        value: Binding(
                                            get: {
                                                guard let idx = adjustmentIndex(id: rowID) else { return adj.newUeberstundenpauschale ?? viewModel.salaryInput.ueberstundenpauschaleMonat }
                                                return viewModel.salaryInput.gehaltsanpassungen[idx].newUeberstundenpauschale ?? viewModel.salaryInput.ueberstundenpauschaleMonat
                                            },
                                            set: { newUEP in
                                                guard let idx = adjustmentIndex(id: rowID) else { return }
                                                viewModel.salaryInput.gehaltsanpassungen[idx].newUeberstundenpauschale = max(0.0, newUEP)
                                            }
                                        ),
                                        format: .number.precision(.fractionLength(0...2))
                                    )
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 85)
                                    .monospacedDigit()
                                    Text("€")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Button(role: .destructive) {
                                viewModel.removeSalaryAdjustment(id: rowID)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Bemessung 13. & 14. Gehalt bei unterjähriger Änderung")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Picker("SZ-Bemessung", selection: $viewModel.salaryInput.szBemessungsModus) {
                        ForEach(SZBemessungsModus.allCases) { modus in
                            Text(modus.displayName).tag(modus)
                        }
                    }
                    .labelsHidden()
                }

                if annual.sonderzahlungen.totalSechstelueberhang > 0 {
                    InfoBanner(
                        text: "Kontrollsechstel-Überhang (\(viewModel.eur(annual.sonderzahlungen.totalSechstelueberhang))): Durch die unterjährige Erhöhung übersteigen 13./14. Gehalt 1/6 der tatsächlichen Jahresbezüge (§ 77 Abs. 4a EStG) – der Überhang wird zum Tarif nachversteuert.",
                        style: .warning
                    )
                }

                if annual.estimatedANVRefund > 0 {
                    InfoBanner(
                        text: "Geschätzte Arbeitnehmerveranlagung (ANV): Durch die schwankenden Monatsbezüge wurden monatlich ca. \(viewModel.eur(annual.estimatedANVRefund)) mehr LSt einbehalten als nach Jahrestarif fällig (mögliche Steuergutschrift im Lohnsteuerausgleich).",
                        style: .success
                    )
                }
            }
        }
    }
}

struct SalaryAdjustmentsCard: View {
    @ObservedObject var viewModel: SalaryViewModel

    var body: some View {
        let count = viewModel.salaryInput.gehaltsanpassungen.count
        SectionCard(
            title: "Gehaltsanpassungen während des Jahres",
            subtitle: "KV-Erhöhung, Beförderung oder Teilzeitwechsel ab einem bestimmten Monat",
            badge: count > 0 ? "\(count) Anpassung(en)" : nil
        ) {
            SalaryAdjustmentsContent(viewModel: viewModel)
        }
    }
}
