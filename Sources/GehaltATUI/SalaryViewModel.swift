import Foundation
import Combine
import GehaltATCore

@MainActor
public final class SalaryViewModel: ObservableObject {
    @Published public var salaryInput: SalaryInput
    @Published public var terminationInput: TerminationInput
    @Published public var payslipMonth: Int = 6
    @Published public var payslipConsiderTermination: Bool = true

    public let calculator: AustrianPayrollCalculator

    public init(calculator: AustrianPayrollCalculator = AustrianPayrollCalculator()) {
        self.calculator = calculator
        self.salaryInput = SalaryInput(
            grossMonthly: 3_500.0,
            bundesland: .wien
        )

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        let defaultEntry = cal.date(from: DateComponents(year: 2025, month: 1, day: 1)) ?? Date()
        let defaultExit = cal.date(from: DateComponents(year: 2026, month: 6, day: 30)) ?? Date()

        self.terminationInput = TerminationInput(
            eintrittsdatum: defaultEntry,
            stichtag: defaultExit,
            kuendigungsart: .dienstnehmerKuendigung,
            aliquotierungBasis: .kalendertage,
            alreadyPaidUZBrutto: 0.0,
            alreadyPaidWRBrutto: 0.0
        )
    }

    public var annualResult: AnnualPayrollResult {
        calculator.calculateAnnualPayroll(input: salaryInput)
    }

    public var terminationResult: TerminationResult {
        calculator.calculateTermination(salaryInput: salaryInput, terminationInput: terminationInput)
    }

    public var payslipYear: Int {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        return cal.component(.year, from: terminationInput.stichtag)
    }

    public var payslipResult: MonthlyPayslipResult {
        calculator.calculateMonthlyPayslip(
            salaryInput: salaryInput,
            terminationInput: terminationInput,
            year: payslipYear,
            month: payslipMonth,
            considerTermination: payslipConsiderTermination
        )
    }

    // MARK: - Termination Quick Actions

    public func setPaidNone() {
        terminationInput.alreadyPaidUZBrutto = 0.0
        terminationInput.alreadyPaidWRBrutto = 0.0
    }

    public func setPaidUZFull() {
        terminationInput.alreadyPaidUZBrutto = salaryInput.inputForMonth(salaryInput.uzPayoutMonth).effectiveUZBrutto
        terminationInput.alreadyPaidWRBrutto = 0.0
    }

    public func setPaidBothFull() {
        terminationInput.alreadyPaidUZBrutto = salaryInput.inputForMonth(salaryInput.uzPayoutMonth).effectiveUZBrutto
        terminationInput.alreadyPaidWRBrutto = salaryInput.inputForMonth(salaryInput.wrPayoutMonth).effectiveWRBrutto
    }

    // MARK: - Mid-Year Salary Adjustments

    public func addSalaryAdjustment(
        effectiveMonth: Int = 7,
        percentIncrease: Double? = 5.0,
        label: String = "Gehaltserhöhung"
    ) {
        let sortedExisting = salaryInput.gehaltsanpassungen.sorted { $0.effectiveMonth < $1.effectiveMonth }
        let baseGross = sortedExisting.last?.newGrossMonthly ?? salaryInput.grossMonthly
        let baseUEP = sortedExisting.last?.newUeberstundenpauschale ?? salaryInput.ueberstundenpauschaleMonat

        let newGross: Double
        if let pct = percentIncrease {
            newGross = (((baseGross * (1.0 + pct / 100.0)) / 10.0).rounded()) * 10.0
        } else {
            newGross = baseGross
        }

        let adjustment = SalaryAdjustment(
            effectiveMonth: effectiveMonth,
            newGrossMonthly: newGross,
            newUeberstundenpauschale: salaryInput.gehaltsmodell == .ueberstundenpauschale ? baseUEP : nil,
            bezeichnung: label
        )
        salaryInput.gehaltsanpassungen.append(adjustment)
        salaryInput.gehaltsanpassungen.sort { $0.effectiveMonth < $1.effectiveMonth }
    }

    public func removeSalaryAdjustment(id: UUID) {
        salaryInput.gehaltsanpassungen.removeAll { $0.id == id }
    }

    // MARK: - Formatting Helpers

    public func eur(_ value: Double) -> String {
        value.formatted(
            .currency(code: "EUR")
            .locale(Locale(identifier: "de_AT"))
        )
    }

    public func signedEur(_ value: Double) -> String {
        let formatted = eur(abs(value))
        if value > 0.005 {
            return "+\(formatted)"
        } else if value < -0.005 {
            return "-\(formatted)"
        }
        return formatted
    }

    public func pct(_ value: Double) -> String {
        (value * 100.0).formatted(
            .number
            .precision(.fractionLength(2))
            .locale(Locale(identifier: "de_AT"))
        ) + " %"
    }

    public func daysFormat(_ value: Double) -> String {
        value.formatted(
            .number
            .precision(.fractionLength(0...2))
            .locale(Locale(identifier: "de_AT"))
        )
    }

    public func shortDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "de_AT")
        formatter.timeZone = TimeZone(identifier: "Europe/Vienna") ?? .current
        formatter.dateStyle = .medium
        return formatter.string(from: date)
    }

    public static func monthName(_ month: Int) -> String {
        let names = ["Jän", "Feb", "Mär", "Apr", "Mai", "Jun", "Jul", "Aug", "Sep", "Okt", "Nov", "Dez"]
        guard month >= 1, month <= 12 else { return "\(month)" }
        return names[month - 1]
    }
}
