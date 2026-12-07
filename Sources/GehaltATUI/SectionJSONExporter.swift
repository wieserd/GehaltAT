import Foundation
import GehaltATCore
#if os(macOS)
import AppKit
#elseif canImport(UIKit)
import UIKit
#endif

@MainActor
public enum SectionJSONExporter {
    private struct UebersichtPayload: Encodable {
        let section: String
        let sectionTitle: String
        let exportedAt: Date
        let salaryInput: SalaryInput
        let annualResult: AnnualPayrollResult
    }

    private struct SonderzahlungenPayload: Encodable {
        let section: String
        let sectionTitle: String
        let exportedAt: Date
        let salaryInput: SalaryInput
        let sonderzahlungen: SonderzahlungenSummary
        let annualGrossCash: Double
        let annualNetto: Double
        let estimatedANVRefund: Double
    }

    private struct KuendigungPayload: Encodable {
        let section: String
        let sectionTitle: String
        let exportedAt: Date
        let salaryInput: SalaryInput
        let terminationInput: TerminationInput
        let terminationResult: TerminationResult
    }

    private struct GehaltszettelPayload: Encodable {
        let section: String
        let sectionTitle: String
        let exportedAt: Date
        let salaryInput: SalaryInput
        let terminationInput: TerminationInput
        let payslipYear: Int
        let payslipMonth: Int
        let payslipConsiderTermination: Bool
        let payslipResult: MonthlyPayslipResult
    }

    private struct JahresverlaufPayload: Encodable {
        let section: String
        let sectionTitle: String
        let exportedAt: Date
        let salaryInput: SalaryInput
        let annualResult: AnnualPayrollResult
    }

    /// Serializes the active section's inputs and calculated results into formatted ISO-8601 JSON.
    public static func jsonString(for section: GehaltSection, viewModel: SalaryViewModel) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        let now = Date()
        do {
            let data: Data
            switch section {
            case .uebersicht:
                data = try encoder.encode(
                    UebersichtPayload(
                        section: section.rawValue,
                        sectionTitle: section.title,
                        exportedAt: now,
                        salaryInput: viewModel.salaryInput,
                        annualResult: viewModel.annualResult
                    )
                )
            case .sonderzahlungen:
                let annual = viewModel.annualResult
                data = try encoder.encode(
                    SonderzahlungenPayload(
                        section: section.rawValue,
                        sectionTitle: section.title,
                        exportedAt: now,
                        salaryInput: viewModel.salaryInput,
                        sonderzahlungen: annual.sonderzahlungen,
                        annualGrossCash: annual.annualGrossCash,
                        annualNetto: annual.annualNetto,
                        estimatedANVRefund: annual.estimatedANVRefund
                    )
                )
            case .kuendigung:
                data = try encoder.encode(
                    KuendigungPayload(
                        section: section.rawValue,
                        sectionTitle: section.title,
                        exportedAt: now,
                        salaryInput: viewModel.salaryInput,
                        terminationInput: viewModel.terminationInput,
                        terminationResult: viewModel.terminationResult
                    )
                )
            case .gehaltszettel:
                data = try encoder.encode(
                    GehaltszettelPayload(
                        section: section.rawValue,
                        sectionTitle: section.title,
                        exportedAt: now,
                        salaryInput: viewModel.salaryInput,
                        terminationInput: viewModel.terminationInput,
                        payslipYear: viewModel.payslipYear,
                        payslipMonth: viewModel.payslipMonth,
                        payslipConsiderTermination: viewModel.payslipConsiderTermination,
                        payslipResult: viewModel.payslipResult
                    )
                )
            case .jahresverlauf:
                data = try encoder.encode(
                    JahresverlaufPayload(
                        section: section.rawValue,
                        sectionTitle: section.title,
                        exportedAt: now,
                        salaryInput: viewModel.salaryInput,
                        annualResult: viewModel.annualResult
                    )
                )
            }
            return String(data: data, encoding: .utf8) ?? "{}"
        } catch {
            return "{\"error\": \"\(error.localizedDescription)\"}"
        }
    }

    /// Copies the serialized JSON of the specified section to the system clipboard.
    @discardableResult
    public static func copyToClipboard(section: GehaltSection, viewModel: SalaryViewModel) -> Bool {
        let json = jsonString(for: section, viewModel: viewModel)
        #if os(macOS)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        return pasteboard.setString(json, forType: .string)
        #elseif canImport(UIKit)
        UIPasteboard.general.string = json
        return true
        #else
        return false
        #endif
    }
}
