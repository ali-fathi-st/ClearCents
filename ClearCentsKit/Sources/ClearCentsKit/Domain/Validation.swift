import Foundation

/// One reason a value is not acceptable, tied to the field it concerns.
public struct ValidationIssue: Hashable, Sendable, CustomStringConvertible {
    public let field: String
    public let message: String

    public init(field: String, message: String) {
        self.field = field
        self.message = message
    }

    public var description: String { "\(field): \(message)" }
}

/// Thrown when a record fails validation. Carries every issue, not just the first.
public struct ValidationError: Error, Hashable, Sendable, LocalizedError {
    public let issues: [ValidationIssue]

    public var errorDescription: String? {
        issues.map(\.description).joined(separator: "; ")
    }
}

/// A model that can check its own invariants. The database enforces the same
/// rules with constraints; checking here gives the user a readable message
/// before anything is written.
public protocol Validatable {
    var validationIssues: [ValidationIssue] { get }
}

extension Validatable {
    public var isValid: Bool { validationIssues.isEmpty }

    public func validate() throws {
        let issues = validationIssues
        if !issues.isEmpty { throw ValidationError(issues: issues) }
    }
}

/// Collects issues while a model checks its fields.
struct IssueList {
    private(set) var issues: [ValidationIssue] = []

    mutating func require(_ condition: Bool, _ field: String, _ message: String) {
        if !condition { issues.append(ValidationIssue(field: field, message: message)) }
    }

    mutating func name(_ value: String, _ field: String = "name") {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        require(!trimmed.isEmpty, field, "Required")
        require(trimmed.count <= 120, field, "Must be 120 characters or fewer")
    }

    mutating func optionalText(_ value: String?, _ field: String, maxLength: Int) {
        guard let value else { return }
        require(value.count <= maxLength, field, "Must be \(maxLength) characters or fewer")
    }

    /// Zero or more, within the supported range.
    mutating func amount(_ cents: Cents?, _ field: String) {
        guard let cents else { return }
        require(cents >= 0 && cents <= Money.maxAmountCents, field, "Must be between 0 and \(Money.maxAmountCents) cents")
    }

    /// Strictly positive: a transaction or payment is never zero.
    mutating func positiveAmount(_ cents: Cents?, _ field: String) {
        guard let cents else { return }
        require(cents > 0 && cents <= Money.maxAmountCents, field, "Must be more than zero")
    }

    mutating func rate(_ ppm: RatePPM?, _ field: String) {
        guard let ppm else { return }
        require(Rates.isValid(ppm), field, "Must be between 0% and 1000%")
    }

    mutating func dayOfMonth(_ day: Int?, _ field: String) {
        guard let day else { return }
        require((1...31).contains(day), field, "Must be a day from 1 to 31")
    }

    mutating func identifier(_ id: String?, _ field: String) {
        guard let id else { return }
        require(!id.isEmpty && id.count <= 64, field, "Invalid identifier")
    }
}
