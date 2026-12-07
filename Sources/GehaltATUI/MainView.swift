import SwiftUI
import GehaltATCore

public enum GehaltSection: String, CaseIterable, Identifiable {
    case uebersicht
    case sonderzahlungen
    case kuendigung
    case gehaltszettel
    case jahresverlauf

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .uebersicht: return "Übersicht (Brutto-Netto)"
        case .sonderzahlungen: return "13. & 14. Gehalt"
        case .kuendigung: return "Kündigung & Stichtag"
        case .gehaltszettel: return "Gehaltszettel (PDF)"
        case .jahresverlauf: return "Jahresverlauf & Tarif 2026"
        }
    }

    var icon: String {
        switch self {
        case .uebersicht: return "eurosign.circle.fill"
        case .sonderzahlungen: return "gift.fill"
        case .kuendigung: return "calendar.badge.clock"
        case .gehaltszettel: return "doc.text.fill"
        case .jahresverlauf: return "chart.bar.xaxis"
        }
    }
}

@MainActor
private final class MainNavState: ObservableObject {
    @Published var selectedSection: GehaltSection? = .uebersicht
}

@MainActor
private final class CopyJSONState: ObservableObject {
    @Published var copiedSection: GehaltSection? = nil
    private var resetTask: Task<Void, Never>? = nil

    func markCopied(_ section: GehaltSection) {
        resetTask?.cancel()
        copiedSection = section
        resetTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            if self?.copiedSection == section {
                self?.copiedSection = nil
            }
        }
    }
}

public struct MainView: View {
    @StateObject private var viewModel = SalaryViewModel()
    @StateObject private var navState = MainNavState()
    @StateObject private var copyState = CopyJSONState()

    public init() {}

    public var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                List(GehaltSection.allCases, selection: $navState.selectedSection) { section in
                    Label(section.title, systemImage: section.icon)
                        .tag(section)
                }
                .listStyle(.sidebar)

                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    let annual = viewModel.annualResult
                    Text("Resultierendes Brutto (lfd.)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if annual.hasMidYearAdjustments,
                       let jan = annual.monthlyBreakdown.first,
                       let dec = annual.monthlyBreakdown.last {
                        Text("\(viewModel.eur(jan.resultierenderEndbetragBrutto)) → \(viewModel.eur(dec.resultierenderEndbetragBrutto))")
                            .font(.subheadline.weight(.bold))
                            .monospacedDigit()
                        Text("\(viewModel.salaryInput.gehaltsmodell.displayName) · \(viewModel.salaryInput.bundesland.displayName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("Netto Jän→Dez: \(viewModel.eur(jan.netto)) → \(viewModel.eur(dec.netto))")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    } else {
                        Text(viewModel.eur(viewModel.salaryInput.resultierenderLaufendBruttoMonat))
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                        Text("\(viewModel.salaryInput.gehaltsmodell.displayName) · \(viewModel.salaryInput.bundesland.displayName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Text("Monatsnetto: \(viewModel.eur(annual.monthly.netto))")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.green)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.background.secondary)
            }
            .navigationTitle("GehaltAT 2026")
            .navigationSplitViewColumnWidth(min: 220, ideal: 245, max: 280)
        } detail: {
            let activeSection = navState.selectedSection ?? .uebersicht
            let isCopied = copyState.copiedSection == activeSection

            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Label(activeSection.title, systemImage: activeSection.icon)
                        .font(.headline)
                    Spacer()
                    Button {
                        if SectionJSONExporter.copyToClipboard(section: activeSection, viewModel: viewModel) {
                            copyState.markCopied(activeSection)
                        }
                    } label: {
                        Label(
                            isCopied ? "JSON kopiert ✓" : "Copy JSON",
                            systemImage: isCopied ? "checkmark.circle.fill" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .tint(isCopied ? .green : .accentColor)
                    .help("Alle Eingaben und berechneten Ergebnisse der aktuellen Sektion als JSON in die Zwischenablage kopieren")
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(.background.secondary)

                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        switch activeSection {
                        case .uebersicht:
                            BruttoNettoView(viewModel: viewModel)
                        case .sonderzahlungen:
                            SonderzahlungenView(viewModel: viewModel)
                        case .kuendigung:
                            KuendigungView(viewModel: viewModel)
                        case .gehaltszettel:
                            GehaltszettelView(viewModel: viewModel)
                        case .jahresverlauf:
                            JahresuebersichtView(viewModel: viewModel)
                        }
                    }
                    .padding(20)
                }

                Divider()

                HStack {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.secondary)
                        .font(.caption)
                    Text("Stand: Österreichisches Steuer- & SV-Recht 2026 (EStG § 33, § 67, ASVG). Alle Angaben sind Richtwerte – maßgeblich ist der jeweilige Kollektivvertrag.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(.background.secondary)
            }
            .navigationTitle((navState.selectedSection ?? .uebersicht).title)
        }
    }
}
