import Foundation
import GRDB

// Explicit database conversions. Each type is written to SQLite as plain
// text (or an integer), never as JSON, so the CHECK constraints in the schema
// apply to it. Implementations are spelled out per type, rather than relying
// on GRDB's protocol defaults, so there is exactly one unambiguous conversion.
// Generated: keep this list in sync with Domain/Models/Enums.swift.

extension LocalDate: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { description.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> LocalDate? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return LocalDate(text)
    }
}

extension YearMonth: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { description.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> YearMonth? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return YearMonth(text)
    }
}

extension FlowKind: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> FlowKind? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return FlowKind(rawValue: text)
    }
}

extension Frequency: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> Frequency? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return Frequency(rawValue: text)
    }
}

extension Cadence: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> Cadence? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return Cadence(rawValue: text)
    }
}

extension IncomeSchedule: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> IncomeSchedule? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return IncomeSchedule(rawValue: text)
    }
}

extension CaptureStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> CaptureStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return CaptureStatus(rawValue: text)
    }
}

extension CaptureSource: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> CaptureSource? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return CaptureSource(rawValue: text)
    }
}

extension CaptureFlag: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> CaptureFlag? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return CaptureFlag(rawValue: text)
    }
}

extension OccurrenceStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> OccurrenceStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return OccurrenceStatus(rawValue: text)
    }
}

extension RecurringOrigin: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> RecurringOrigin? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return RecurringOrigin(rawValue: text)
    }
}

extension RecurringStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> RecurringStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return RecurringStatus(rawValue: text)
    }
}

extension TrackingStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> TrackingStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return TrackingStatus(rawValue: text)
    }
}

extension DebtType: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> DebtType? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return DebtType(rawValue: text)
    }
}

extension DebtStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> DebtStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return DebtStatus(rawValue: text)
    }
}

extension BalanceSnapshotSource: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> BalanceSnapshotSource? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return BalanceSnapshotSource(rawValue: text)
    }
}

extension GoalType: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> GoalType? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return GoalType(rawValue: text)
    }
}

extension GoalOrigin: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> GoalOrigin? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return GoalOrigin(rawValue: text)
    }
}

extension GoalStatus: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> GoalStatus? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return GoalStatus(rawValue: text)
    }
}

extension DebtStrategy: DatabaseValueConvertible {
    public var databaseValue: DatabaseValue { rawValue.databaseValue }

    public static func fromDatabaseValue(_ dbValue: DatabaseValue) -> DebtStrategy? {
        guard let text = String.fromDatabaseValue(dbValue) else { return nil }
        return DebtStrategy(rawValue: text)
    }
}
