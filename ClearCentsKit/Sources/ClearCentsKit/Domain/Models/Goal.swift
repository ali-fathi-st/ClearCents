import Foundation

public struct Goal: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var type: GoalType
    public var targetAmountCents: Cents
    public var currentAmountCents: Cents
    public var baselineAmountCents: Cents?
    public var deadline: LocalDate?
    public var monthlyContributionCents: Cents
    /// For `.payOffDebt`.
    public var debtId: String?
    /// For `.reduceSpending` scoped to one category; nil means all spending.
    public var categoryId: String?
    /// `.suggested` goals were generated from the user's numbers and then accepted.
    public var origin: GoalOrigin
    public var status: GoalStatus
    public var achievedOn: LocalDate?
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    /// Progress from 0 to 1, for progress indicators.
    public var progress: Double {
        guard targetAmountCents > 0 else { return 0 }
        return min(max(Double(currentAmountCents) / Double(targetAmountCents), 0), 1)
    }
}

extension Goal: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.positiveAmount(targetAmountCents, "targetAmountCents")
        list.amount(currentAmountCents, "currentAmountCents")
        list.amount(baselineAmountCents, "baselineAmountCents")
        list.amount(monthlyContributionCents, "monthlyContributionCents")
        list.optionalText(notes, "notes", maxLength: 2000)
        list.require(debtId == nil || type == .payOffDebt, "debtId", "Only a pay-off-debt goal links to a debt")
        return list.issues
    }
}
