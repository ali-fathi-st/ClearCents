import Foundation

// Every enum is stored as its raw string, so the database CHECK constraints
// and these cases must always list exactly the same values. The schema tests
// verify this.

/// Direction of money.
public enum FlowKind: String, Codable, CaseIterable, Sendable {
    case expense
    case income
}

/// How often a planned expense repeats.
public enum Frequency: String, Codable, CaseIterable, Sendable {
    case once, weekly, biweekly, semimonthly, monthly, quarterly, yearly
}

/// A repeating cadence: every frequency except "once".
public enum Cadence: String, Codable, CaseIterable, Sendable {
    case weekly, biweekly, semimonthly, monthly, quarterly, yearly
}

public enum IncomeSchedule: String, Codable, CaseIterable, Sendable {
    case weekly, biweekly, semimonthly, monthly, irregular
}

public enum CaptureStatus: String, Codable, CaseIterable, Sendable {
    case pending, confirmed, discarded
}

public enum CaptureSource: String, Codable, CaseIterable, Sendable {
    case quickAdd = "quick_add"
    case inbox
    case fileImport = "import"
}

/// Reasons a captured entry needs the user's attention before it can be confirmed.
public enum CaptureFlag: String, Codable, CaseIterable, Sendable {
    case missingAmount = "missing_amount"
    case multipleAmounts = "multiple_amounts"
    case unreadableAmount = "unreadable_amount"
    case ambiguousKind = "ambiguous_kind"
    case uncertainCategory = "uncertain_category"
    case possibleDuplicate = "possible_duplicate"
}

public enum OccurrenceStatus: String, Codable, CaseIterable, Sendable {
    case expected, paid, skipped, missed
}

public enum RecurringOrigin: String, Codable, CaseIterable, Sendable {
    case detected, user
}

public enum RecurringStatus: String, Codable, CaseIterable, Sendable {
    case suggested, confirmed, dismissed, ended
}

/// - active: the 30 days are running.
/// - awaitingReconciliation: the 30 days ended; the report is ready for review.
/// - reconciled: the user finished the review.
/// - cancelled: the user stopped early. Captures are kept.
public enum TrackingStatus: String, Codable, CaseIterable, Sendable {
    case active
    case awaitingReconciliation = "awaiting_reconciliation"
    case reconciled
    case cancelled
}

public enum DebtType: String, Codable, CaseIterable, Sendable {
    case creditCard = "credit_card"
    case personalLoan = "personal_loan"
    case studentLoan = "student_loan"
    case lineOfCredit = "line_of_credit"
    case vehicleLoan = "vehicle_loan"
    case mortgage
    case other
}

public enum DebtStatus: String, Codable, CaseIterable, Sendable {
    case active
    case paidOff = "paid_off"
    case closed
}

public enum BalanceSnapshotSource: String, Codable, CaseIterable, Sendable {
    case initial, manual, payment
}

/// How `targetAmountCents` / `currentAmountCents` are read per type:
///
/// - payOffDebt: target = balance to eliminate, current = amount paid down (linked debt)
/// - debtFree: target = total debt when set, current = total paid down
/// - emergencyFund, savings: target = amount to save, current = saved so far
/// - reduceSpending: target = monthly cap, current = latest month's spending,
///   baseline = monthly spending when the goal was set
/// - custom: user-defined
public enum GoalType: String, Codable, CaseIterable, Sendable {
    case payOffDebt = "pay_off_debt"
    case debtFree = "debt_free"
    case emergencyFund = "emergency_fund"
    case savings
    case reduceSpending = "reduce_spending"
    case custom
}

public enum GoalOrigin: String, Codable, CaseIterable, Sendable {
    case user, suggested
}

public enum GoalStatus: String, Codable, CaseIterable, Sendable {
    case active, achieved, paused, archived
}

public enum DebtStrategy: String, Codable, CaseIterable, Sendable {
    case avalanche, snowball
}
