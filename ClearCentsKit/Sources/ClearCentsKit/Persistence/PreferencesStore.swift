import Foundation
import GRDB

public struct LoadedPreferences: Hashable, Sendable {
    public var preferences: UserPreferences
    /// Keys whose stored value could not be read. The default is used for this
    /// session and the stored value is left in place, so nothing is lost and
    /// the UI can tell the user which setting needs attention.
    public var unreadableKeys: [PreferenceKey]
}

extension AppDatabase {
    public func loadPreferences() throws -> LoadedPreferences {
        let stored: [String: String] = try dbWriter.read { db -> [String: String] in
            var result: [String: String] = [:]
            for row in try Row.fetchAll(db, sql: "SELECT key, value FROM user_preferences") {
                let key: String? = row["key"]
                let value: String? = row["value"]
                if let key, let value { result[key] = value }
            }
            return result
        }

        var preferences = UserPreferences()
        var unreadable: [PreferenceKey] = []
        for key in PreferenceKey.allCases {
            guard let json = stored[key.rawValue] else { continue }
            if let change = PreferenceCoding.decode(key, json: json), change.validationIssues.isEmpty {
                change.apply(to: &preferences)
            } else {
                unreadable.append(key)
            }
        }
        return LoadedPreferences(preferences: preferences, unreadableKeys: unreadable)
    }

    /// Validates and saves one setting. Throws `ValidationError` for an invalid value.
    public func save(_ change: PreferenceChange, at now: Date = Date()) throws {
        let issues = change.validationIssues
        if !issues.isEmpty { throw ValidationError(issues: issues) }
        let key = change.key.rawValue
        let json = PreferenceCoding.encode(change)
        let timestamp = ISO8601DateFormatter().string(from: now)
        try dbWriter.write { db in
            try db.execute(
                sql: """
                INSERT INTO user_preferences (key, value, updated_at) VALUES (?, ?, ?)
                ON CONFLICT (key) DO UPDATE SET value = excluded.value, updated_at = excluded.updated_at
                """,
                arguments: [key, json, timestamp]
            )
        }
    }
}

extension PreferenceChange {
    func apply(to preferences: inout UserPreferences) {
        switch self {
        case .currencyCode(let value): preferences.currencyCode = value
        case .localeIdentifier(let value): preferences.localeIdentifier = value
        case .appLockEnabled(let value): preferences.appLockEnabled = value
        case .weekStartsOn(let value): preferences.weekStartsOn = value
        case .debtStrategy(let value): preferences.debtStrategy = value
        case .extraDebtPaymentCents(let value): preferences.extraDebtPaymentCents = value
        case .onboardingCompletedAt(let value): preferences.onboardingCompletedAt = value
        }
    }
}

/// JSON text for each setting value. Kept explicit so the stored format is
/// obvious and stable across app versions.
enum PreferenceCoding {
    static func encode(_ change: PreferenceChange) -> String {
        switch change {
        case .currencyCode(let value): return jsonString(value)
        case .localeIdentifier(let value): return jsonString(value)
        case .appLockEnabled(let value): return value ? "true" : "false"
        case .weekStartsOn(let value): return String(value.rawValue)
        case .debtStrategy(let value): return jsonString(value.rawValue)
        case .extraDebtPaymentCents(let value): return String(value)
        case .onboardingCompletedAt(let value):
            guard let value else { return "null" }
            return jsonString(ISO8601DateFormatter().string(from: value))
        }
    }

    static func decode(_ key: PreferenceKey, json: String) -> PreferenceChange? {
        guard let data = json.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        else { return nil }

        switch key {
        case .currencyCode:
            guard let text = value as? String else { return nil }
            return .currencyCode(text)
        case .localeIdentifier:
            guard let text = value as? String else { return nil }
            return .localeIdentifier(text)
        case .appLockEnabled:
            guard json == "true" || json == "false" else { return nil }
            return .appLockEnabled(json == "true")
        case .weekStartsOn:
            guard let number = value as? Int, let weekStart = WeekStart(rawValue: number) else { return nil }
            return .weekStartsOn(weekStart)
        case .debtStrategy:
            guard let text = value as? String, let strategy = DebtStrategy(rawValue: text) else { return nil }
            return .debtStrategy(strategy)
        case .extraDebtPaymentCents:
            guard json.allSatisfy(AmountParser.isDigit), let cents = Int(json) else { return nil }
            return .extraDebtPaymentCents(cents)
        case .onboardingCompletedAt:
            if value is NSNull { return .onboardingCompletedAt(nil) }
            guard let text = value as? String, let date = ISO8601DateFormatter().date(from: text) else { return nil }
            return .onboardingCompletedAt(date)
        }
    }

    private static func jsonString(_ text: String) -> String {
        guard let data = try? JSONEncoder().encode(text), let json = String(data: data, encoding: .utf8) else {
            return "\"\""
        }
        return json
    }
}
