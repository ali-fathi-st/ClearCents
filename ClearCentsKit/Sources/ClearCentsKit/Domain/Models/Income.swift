import Foundation

/// An expected income stream (a job, a side gig): what should arrive and when.
/// Money that actually arrived is a `LedgerTransaction` of kind `.income`
/// pointing back here.
public struct IncomeSource: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var categoryId: String
    /// Expected take-home amount per pay period.
    public var expectedAmountCents: Cents
    public var schedule: IncomeSchedule
    /// Any real pay date. Weekly, biweekly and monthly schedules repeat from it.
    public var anchorDate: LocalDate?
    /// Semimonthly only: the two pay days, e.g. 15 and 31 (31 means month end).
    public var semimonthlyFirstDay: Int?
    public var semimonthlySecondDay: Int?
    public var isActive: Bool
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension IncomeSource: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.positiveAmount(expectedAmountCents, "expectedAmountCents")
        list.dayOfMonth(semimonthlyFirstDay, "semimonthlyFirstDay")
        list.dayOfMonth(semimonthlySecondDay, "semimonthlySecondDay")
        list.optionalText(notes, "notes", maxLength: 2000)
        if schedule == .semimonthly {
            var ordered = false
            if let first = semimonthlyFirstDay, let second = semimonthlySecondDay { ordered = first < second }
            list.require(ordered, "semimonthlyFirstDay", "Semimonthly pay needs two different days of the month, earliest first")
        } else {
            list.require(
                semimonthlyFirstDay == nil && semimonthlySecondDay == nil,
                "semimonthlyFirstDay", "Pay days of the month apply to semimonthly schedules only"
            )
        }
        if schedule == .weekly || schedule == .biweekly || schedule == .monthly {
            list.require(anchorDate != nil, "anchorDate", "Enter one pay date to anchor the schedule")
        }
        return list.issues
    }
}
