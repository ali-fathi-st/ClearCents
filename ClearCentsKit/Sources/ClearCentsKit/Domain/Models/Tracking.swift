import Foundation

/// A 30-day tracking run. Captures and transactions are not stamped with a
/// period id: membership is "dated within startsOn...endsOn", so an entry
/// edited to another day moves in or out of the period on its own.
public struct TrackingPeriod: Identifiable, Hashable, Sendable, Codable {
    public static let standardLengthInDays = 30

    public var id: String
    public var startsOn: LocalDate
    /// Inclusive. `startsOn + 29 days` for a standard period.
    public var endsOn: LocalDate
    public var status: TrackingStatus
    public var reconciledAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    /// Days elapsed, counting the first day as day 1, capped at the period length.
    public func dayNumber(on today: LocalDate) -> Int {
        let length = startsOn.days(until: endsOn) + 1
        return min(max(startsOn.days(until: today) + 1, 0), length)
    }
}

extension TrackingPeriod: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.require(endsOn > startsOn, "endsOn", "Period must end after it starts")
        list.require(
            (status == .reconciled) == (reconciledAt != nil),
            "reconciledAt", "Set exactly when the period is reconciled"
        )
        return list.issues
    }
}

/// One plan line as it stood when a tracking period started. The
/// reconciliation report compares actual spending against this frozen copy,
/// so editing the plan mid-period cannot change what "planned" meant.
public struct TrackingPlanItem: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var trackingPeriodId: String
    /// Nil if the plan line was later deleted; the snapshot still stands.
    public var plannedExpenseId: String?
    public var name: String
    public var categoryId: String
    /// Total expected across the whole period (amount × times due).
    public var expectedTotalCents: Cents
    /// Times it falls due in the period; 0 for variable lines compared by category total.
    public var expectedOccurrences: Int
    public var isFixed: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension TrackingPlanItem: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.amount(expectedTotalCents, "expectedTotalCents")
        list.require(expectedOccurrences >= 0, "expectedOccurrences", "Must be zero or more")
        return list.issues
    }
}
