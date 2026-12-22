import Foundation

/// An expense or income category. Built-in ones come from the product spec;
/// users can add, rename, archive and set monthly limits.
///
/// Named `LedgerCategory` because `Category` clashes with an Objective-C
/// runtime type that Foundation exports.
public struct LedgerCategory: Identifiable, Hashable, Sendable, Codable {
    public var id: String
    public var kind: FlowKind
    public var name: String
    /// Set on built-in categories only. Never changes, so the local parser can
    /// target "groceries" even after the user renames the category to "Food".
    public var systemKey: String?
    /// SF Symbol name.
    public var icon: String?
    /// Standing monthly limit. A `MonthlyBudget` row overrides it for one month.
    public var defaultMonthlyLimitCents: Cents?
    public var sortOrder: Int
    /// Archived categories keep their history but are hidden from pickers.
    public var archivedAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var deletedAt: Date?

    public var systemCategory: SystemCategory? { systemKey.flatMap { SystemCategory(rawValue: $0) } }
}

extension LedgerCategory: Validatable {
    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        list.identifier(id, "id")
        list.name(name)
        list.amount(defaultMonthlyLimitCents, "defaultMonthlyLimitCents")
        list.require(
            kind == .expense || defaultMonthlyLimitCents == nil,
            "defaultMonthlyLimitCents", "Only expense categories can have a spending limit"
        )
        return list.issues
    }
}

/// The built-in categories, in the order the spec lists them. Their ids are
/// fixed (`cat-expense-groceries`) so every install, and a future sync,
/// agrees on them. Migration 1 inserts exactly these rows.
public enum SystemCategory: String, CaseIterable, Sendable {
    // Expense
    case housing, utilities, groceries, transportation, fuel, restaurants, shopping, entertainment
    case subscriptions, insurance, healthcare
    case personalCare = "personal_care"
    case education, travel
    case debtPayments = "debt_payments"
    case other
    // Income
    case employment, overtime
    case sideIncome = "side_income"
    case freelance, investment
    case otherIncome = "other_income"

    public static let expenseCases: [SystemCategory] = allCases.filter { $0.kind == .expense }
    public static let incomeCases: [SystemCategory] = allCases.filter { $0.kind == .income }

    public var kind: FlowKind {
        switch self {
        case .employment, .overtime, .sideIncome, .freelance, .investment, .otherIncome: return .income
        default: return .expense
        }
    }

    public var id: String {
        "cat-\(kind.rawValue)-\(rawValue.replacingOccurrences(of: "_", with: "-"))"
    }

    public var defaultName: String {
        switch self {
        case .housing: return "Housing"
        case .utilities: return "Utilities"
        case .groceries: return "Groceries"
        case .transportation: return "Transportation"
        case .fuel: return "Fuel"
        case .restaurants: return "Restaurants"
        case .shopping: return "Shopping"
        case .entertainment: return "Entertainment"
        case .subscriptions: return "Subscriptions"
        case .insurance: return "Insurance"
        case .healthcare: return "Healthcare"
        case .personalCare: return "Personal care"
        case .education: return "Education"
        case .travel: return "Travel"
        case .debtPayments: return "Debt payments"
        case .other: return "Other"
        case .employment: return "Employment income"
        case .overtime: return "Overtime"
        case .sideIncome: return "Side income"
        case .freelance: return "Freelance income"
        case .investment: return "Investment income"
        case .otherIncome: return "Other income"
        }
    }

    public var symbolName: String {
        switch self {
        case .housing: return "house.fill"
        case .utilities: return "bolt.fill"
        case .groceries: return "cart.fill"
        case .transportation: return "bus.fill"
        case .fuel: return "fuelpump.fill"
        case .restaurants: return "fork.knife"
        case .shopping: return "bag.fill"
        case .entertainment: return "ticket.fill"
        case .subscriptions: return "arrow.triangle.2.circlepath"
        case .insurance: return "shield.fill"
        case .healthcare: return "cross.case.fill"
        case .personalCare: return "sparkles"
        case .education: return "graduationcap.fill"
        case .travel: return "airplane"
        case .debtPayments: return "creditcard.fill"
        case .other: return "ellipsis.circle.fill"
        case .employment: return "briefcase.fill"
        case .overtime: return "clock.fill"
        case .sideIncome: return "hammer.fill"
        case .freelance: return "laptopcomputer"
        case .investment: return "chart.line.uptrend.xyaxis"
        case .otherIncome: return "ellipsis.circle.fill"
        }
    }
}
