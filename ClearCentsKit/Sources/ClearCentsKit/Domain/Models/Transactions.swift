import Foundation

/// The official ledger. Only money the user has confirmed lives here, and it
/// is the only thing spending and income totals are summed from.
///
/// Named `LedgerTransaction` to avoid clashing with SwiftUI's `Transaction`.
public struct LedgerTransaction: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var kind: FlowKind
    /// Always positive; `kind` carries the direction.
    public var amountCents: Cents
    public var description: String
    public var categoryId: String
    /// The exact moment.
    public var occurredAt: Date
    /// The calendar day it counts toward, in the user's time zone.
    public var occurredOn: LocalDate
    /// Fixed (rent, insurance) versus variable (groceries, fuel). Expenses only.
    public var isFixed: Bool
    /// Which income stream a deposit came from. Income only.
    public var incomeSourceId: String?
    public var notes: String?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension LedgerTransaction: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.positiveAmount(amountCents, "amountCents")
        list.name(description, "description")
        list.identifier(categoryId, "categoryId")
        list.optionalText(notes, "notes", maxLength: 2000)
        list.require(kind == .expense || !isFixed, "isFixed", "Fixed/variable applies to expenses only")
        list.require(kind == .income || incomeSourceId == nil, "incomeSourceId", "Income source applies to income only")
        return list.issues
    }
}

/// The capture inbox: raw text the user typed, plus what the local parser
/// made of it. Nothing here counts as money until the user confirms it, which
/// creates a `LedgerTransaction` and links the two.
public struct CapturedEntry: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    /// Exactly what the user typed. Never edited; the database rejects changes.
    public var rawText: String
    public var capturedAt: Date
    public var capturedOn: LocalDate
    public var source: CaptureSource
    public var status: CaptureStatus
    /// Version of the local parser that filled the `parsed…` fields; 0 = not parsed.
    public var parserVersion: Int
    public var parsedKind: FlowKind?
    public var parsedAmountCents: Cents?
    public var parsedDescription: String?
    public var parsedOccurredOn: LocalDate?
    public var suggestedCategoryId: String?
    public var flags: [CaptureFlag]
    public var duplicateOfTransactionId: String?
    public var duplicateOfEntryId: String?
    /// The official transaction created when this entry was confirmed.
    public var transactionId: String?
    /// When the entry was confirmed or discarded.
    public var resolvedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?
}

extension CapturedEntry: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.require(!rawText.isEmpty && rawText.count <= 500, "rawText", "Must be 1 to 500 characters")
        list.require(parserVersion >= 0, "parserVersion", "Must be zero or more")
        list.positiveAmount(parsedAmountCents, "parsedAmountCents")
        list.optionalText(parsedDescription, "parsedDescription", maxLength: 120)
        list.require(
            (status == .confirmed) == (transactionId != nil),
            "transactionId", "A confirmed entry must link to its transaction, and only a confirmed entry may"
        )
        list.require(
            (status == .pending) == (resolvedAt == nil),
            "resolvedAt", "Set exactly when the entry is no longer pending"
        )
        return list.issues
    }
}
