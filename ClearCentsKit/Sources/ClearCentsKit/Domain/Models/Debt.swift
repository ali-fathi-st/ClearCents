import Foundation

public struct Debt: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var name: String
    public var type: DebtType
    public var creditorName: String?
    /// What is owed today.
    public var balanceCents: Cents
    /// Balance when the debt was added; the baseline for payoff progress.
    public var startingBalanceCents: Cents
    /// Regular annual interest rate, parts per million.
    public var aprPpm: RatePPM
    public var minimumPaymentCents: Cents
    /// Day of the month the payment is due; 29–31 fall back to the month's last day.
    public var dueDay: Int
    /// Promotional rate, in force up to and including `promoExpiresOn`.
    public var promoAprPpm: RatePPM?
    public var promoExpiresOn: LocalDate?
    public var notes: String?
    public var status: DebtStatus
    public var paidOffOn: LocalDate?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public func effectiveAPR(on day: LocalDate) -> RatePPM {
        Rates.effectiveAPR(regular: aprPpm, promotional: promoAprPpm, promotionExpiresOn: promoExpiresOn, on: day)
    }

    /// Estimated interest for the coming month at the rate in force on `day`.
    public func estimatedMonthlyInterest(on day: LocalDate) -> Cents {
        Rates.estimatedMonthlyInterest(balance: balanceCents, apr: effectiveAPR(on: day))
    }
}

extension Debt: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.optionalText(creditorName, "creditorName", maxLength: 120)
        list.amount(balanceCents, "balanceCents")
        list.amount(startingBalanceCents, "startingBalanceCents")
        list.rate(aprPpm, "aprPpm")
        list.amount(minimumPaymentCents, "minimumPaymentCents")
        list.dayOfMonth(dueDay, "dueDay")
        list.rate(promoAprPpm, "promoAprPpm")
        list.optionalText(notes, "notes", maxLength: 2000)
        list.require(
            (promoAprPpm == nil) == (promoExpiresOn == nil),
            "promoExpiresOn", "A promotional rate needs an expiry date, and an expiry date needs a rate"
        )
        list.require(status != .paidOff || balanceCents == 0, "status", "A paid-off debt has a zero balance")
        return list.issues
    }
}

/// A payment made toward a debt. When the payment is also recorded as
/// spending, it links to that expense transaction (category "Debt payments"),
/// so the money counts once in cash flow and once against the balance, never
/// twice in either.
public struct DebtPayment: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var debtId: String
    public var amountCents: Cents
    public var paidOn: LocalDate
    public var transactionId: String?
    public var note: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension DebtPayment: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.positiveAmount(amountCents, "amountCents")
        list.optionalText(note, "note", maxLength: 500)
        return list.issues
    }
}

/// The balance of a debt on a given day: written when the debt is added, on
/// every payment, and when the user corrects the balance to match a statement.
/// This history drives the debt-reduction trend.
public struct DebtBalanceSnapshot: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var debtId: String
    public var balanceCents: Cents
    public var recordedOn: LocalDate
    public var source: BalanceSnapshotSource
    public var debtPaymentId: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension DebtBalanceSnapshot: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.amount(balanceCents, "balanceCents")
        return list.issues
    }
}
