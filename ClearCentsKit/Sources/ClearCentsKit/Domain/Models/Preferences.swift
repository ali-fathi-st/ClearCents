import Foundation

public enum WeekStart: Int, Codable, CaseIterable, Sendable {
    case sunday = 0
    case monday = 1
}

/// App settings. Stored one key per row in `user_preferences`, so every field
/// has a default and a key added in a later version needs no migration.
///
/// Changing `currencyCode` relabels amounts; it does not convert them.
public struct UserPreferences: Hashable, Sendable {
    public var currencyCode: String = Money.defaultCurrencyCode
    public var localeIdentifier: String = Money.defaultLocaleIdentifier
    /// Require Face ID / passcode when the app opens.
    public var appLockEnabled = false
    /// Drives weekly spending summaries.
    public var weekStartsOn: WeekStart = .sunday
    /// The payoff strategy the user chose to follow.
    public var debtStrategy: DebtStrategy = .avalanche
    /// Extra monthly amount above minimum payments that the user is testing or committing.
    public var extraDebtPaymentCents: Cents = 0
    public var onboardingCompletedAt: Date?

    public init() {}

    public var locale: Locale { Locale(identifier: localeIdentifier) }
}

/// The stored keys. Raw values are the `user_preferences.key` column values.
public enum PreferenceKey: String, CaseIterable, Sendable {
    case currencyCode
    case localeIdentifier = "locale"
    case appLockEnabled
    case weekStartsOn
    case debtStrategy
    case extraDebtPaymentCents
    case onboardingCompletedAt
}

/// A single settings change, validated before it is saved.
public enum PreferenceChange: Sendable, Hashable {
    case currencyCode(String)
    case localeIdentifier(String)
    case appLockEnabled(Bool)
    case weekStartsOn(WeekStart)
    case debtStrategy(DebtStrategy)
    case extraDebtPaymentCents(Cents)
    case onboardingCompletedAt(Date?)

    public var key: PreferenceKey {
        switch self {
        case .currencyCode: return .currencyCode
        case .localeIdentifier: return .localeIdentifier
        case .appLockEnabled: return .appLockEnabled
        case .weekStartsOn: return .weekStartsOn
        case .debtStrategy: return .debtStrategy
        case .extraDebtPaymentCents: return .extraDebtPaymentCents
        case .onboardingCompletedAt: return .onboardingCompletedAt
        }
    }

    public var validationIssues: [ValidationIssue] {
        var list = IssueList()
        switch self {
        case .currencyCode(let code):
            list.require(Money.isSupportedCurrency(code), "currencyCode", "Not a supported two-decimal currency code")
        case .localeIdentifier(let identifier):
            list.require(identifier.count >= 2, "locale", "Invalid locale")
        case .extraDebtPaymentCents(let cents):
            list.amount(cents, "extraDebtPaymentCents")
        case .appLockEnabled, .weekStartsOn, .debtStrategy, .onboardingCompletedAt:
            break
        }
        return list.issues
    }
}
