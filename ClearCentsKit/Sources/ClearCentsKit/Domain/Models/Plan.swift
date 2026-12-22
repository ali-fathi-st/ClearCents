import Foundation

/// What the user EXPECTS to spend. A plan line is a statement of intent and
/// never counts as money spent.
public struct PlannedExpense: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var categoryId: String
    /// Expected amount each time it comes due (not a monthly total).
    public var expectedAmountCents: Cents
    public var frequency: Frequency
    /// First due date; later ones repeat from it. Required for fixed bills and
    /// one-off expenses. A variable line ("Groceries, monthly") may leave it
    /// empty and is then compared by category total per period.
    public var firstDueOn: LocalDate?
    /// Semimonthly only: the second due day of each month.
    public var semimonthlySecondDay: Int?
    /// Fixed: same amount on a known date (rent). Variable: an estimate (groceries).
    public var isFixed: Bool
    public var isActive: Bool
    /// Last day this plan line applies, e.g. the final loan instalment.
    public var endsOn: LocalDate?
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension PlannedExpense: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.positiveAmount(expectedAmountCents, "expectedAmountCents")
        list.dayOfMonth(semimonthlySecondDay, "semimonthlySecondDay")
        list.optionalText(notes, "notes", maxLength: 2000)
        if isFixed || frequency == .once {
            list.require(firstDueOn != nil, "firstDueOn", "A due date is required")
        }
        list.require(
            (frequency == .semimonthly) == (semimonthlySecondDay != nil),
            "semimonthlySecondDay", "A second due day is required for, and only for, twice-monthly expenses"
        )
        if let endsOn, let firstDueOn {
            list.require(endsOn >= firstDueOn, "endsOn", "End date is before the first due date")
        }
        return list.issues
    }
}

/// One dated instance of a fixed planned expense: the "expected bill"
/// ("Rent, due 1 Dec"). Settled by linking to at most one confirmed
/// transaction, which is how a bill and its payment are never counted twice.
public struct PlannedOccurrence: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var plannedExpenseId: String
    public var dueOn: LocalDate
    /// Copied from the plan when generated, so later plan edits do not rewrite history.
    public var expectedAmountCents: Cents
    public var status: OccurrenceStatus
    /// The confirmed transaction that paid this bill.
    public var transactionId: String?
    public var resolvedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension PlannedOccurrence: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.positiveAmount(expectedAmountCents, "expectedAmountCents")
        list.require(
            (status == .paid) == (transactionId != nil),
            "transactionId", "A paid bill must link to its transaction, and only a paid one may"
        )
        list.require(
            (status == .expected) == (resolvedAt == nil),
            "resolvedAt", "Set exactly when the bill is no longer expected"
        )
        return list.issues
    }
}

/// A repeating pattern found in ACTUAL confirmed spending, or declared by the
/// user. One with no linked plan line is spending nobody planned for: the kind
/// of leak the app exists to surface.
public struct RecurringExpense: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    /// Normalised description used to match future transactions, e.g. `netflix`.
    public var matchKey: String
    public var categoryId: String
    public var typicalAmountCents: Cents
    public var cadence: Cadence
    public var isFixed: Bool
    public var origin: RecurringOrigin
    public var status: RecurringStatus
    public var firstSeenOn: LocalDate?
    public var lastSeenOn: LocalDate?
    public var nextExpectedOn: LocalDate?
    public var occurrenceCount: Int
    /// The plan line that covers this pattern, once the user links or creates one.
    public var plannedExpenseId: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension RecurringExpense: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.require(!matchKey.isEmpty && matchKey.count <= 120, "matchKey", "Must be 1 to 120 characters")
        list.positiveAmount(typicalAmountCents, "typicalAmountCents")
        list.require(occurrenceCount >= 0, "occurrenceCount", "Must be zero or more")
        return list.issues
    }
}

/// A spending limit for one category in one month. Overrides the category's
/// standing default for that month only.
public struct MonthlyBudget: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var month: YearMonth
    public var categoryId: String
    public var limitCents: Cents
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension MonthlyBudget: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.amount(limitCents, "limitCents")
        return list.issues
    }
}
