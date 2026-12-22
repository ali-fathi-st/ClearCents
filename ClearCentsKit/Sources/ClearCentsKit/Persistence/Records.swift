import Foundation
import GRDB

/// A model stored in one table.
///
/// Columns are the snake_case form of the model's camelCase properties
/// (`amountCents` ↔ `amount_cents`). Instants are stored as ISO 8601 text.
/// Enums and local dates use the explicit conversions in DatabaseValues.swift.
public protocol ClearCentsRecord: Codable, FetchableRecord, PersistableRecord, Validatable {}

extension ClearCentsRecord {
    public static var databaseColumnDecodingStrategy: DatabaseColumnDecodingStrategy { .convertFromSnakeCase }
    public static var databaseColumnEncodingStrategy: DatabaseColumnEncodingStrategy { .convertToSnakeCase }

    // Dates are ISO 8601 text. GRDB has exposed this hook both as a static
    // property and as a per-column function across versions; both are
    // provided so the format is the same whichever one GRDB consults.
    public static var databaseDateDecodingStrategy: DatabaseDateDecodingStrategy { .iso8601 }
    public static var databaseDateEncodingStrategy: DatabaseDateEncodingStrategy { .iso8601 }

    public static func databaseDateDecodingStrategy(for column: String) -> DatabaseDateDecodingStrategy { .iso8601 }
    public static func databaseDateEncodingStrategy(for column: String) -> DatabaseDateEncodingStrategy { .iso8601 }
}

extension LedgerCategory: ClearCentsRecord { public static let databaseTableName = "categories" }
extension IncomeSource: ClearCentsRecord { public static let databaseTableName = "income_sources" }
extension LedgerTransaction: ClearCentsRecord { public static let databaseTableName = "transactions" }
extension CapturedEntry: ClearCentsRecord { public static let databaseTableName = "captured_entries" }
extension PlannedExpense: ClearCentsRecord { public static let databaseTableName = "planned_expenses" }
extension PlannedOccurrence: ClearCentsRecord { public static let databaseTableName = "planned_occurrences" }
extension RecurringExpense: ClearCentsRecord { public static let databaseTableName = "recurring_expenses" }
extension MonthlyBudget: ClearCentsRecord { public static let databaseTableName = "monthly_budgets" }
extension TrackingPeriod: ClearCentsRecord { public static let databaseTableName = "tracking_periods" }
extension TrackingPlanItem: ClearCentsRecord { public static let databaseTableName = "tracking_plan_items" }
extension Debt: ClearCentsRecord { public static let databaseTableName = "debts" }
extension DebtPayment: ClearCentsRecord { public static let databaseTableName = "debt_payments" }
extension DebtBalanceSnapshot: ClearCentsRecord { public static let databaseTableName = "debt_balance_snapshots" }
extension Goal: ClearCentsRecord { public static let databaseTableName = "goals" }

/// User-data tables, ordered so each appears after every table it references.
/// Inserting in this order (or deleting in reverse) never trips a foreign key.
/// `user_preferences` is key/value and handled separately.
enum StoredTables {
    static let all: [String] = [
        LedgerCategory.databaseTableName,
        IncomeSource.databaseTableName,
        LedgerTransaction.databaseTableName,
        CapturedEntry.databaseTableName,
        PlannedExpense.databaseTableName,
        PlannedOccurrence.databaseTableName,
        RecurringExpense.databaseTableName,
        MonthlyBudget.databaseTableName,
        TrackingPeriod.databaseTableName,
        TrackingPlanItem.databaseTableName,
        Debt.databaseTableName,
        DebtPayment.databaseTableName,
        DebtBalanceSnapshot.databaseTableName,
        Goal.databaseTableName,
    ]
}

extension ClearCentsRecord {
    /// Validates, then inserts. Invalid data never reaches the database.
    func insertValidated(_ db: Database) throws {
        try validate()
        try insert(db)
    }

    /// Decodes and validates one stored row. A row that fails is reported as a
    /// `DataIntegrityError`; it is never skipped or "fixed" silently.
    static func decodeValidated(_ row: Row) throws -> Self {
        let recordId: String? = row["id"]
        let record: Self
        do {
            record = try Self(row: row)
        } catch {
            throw DataIntegrityError(table: databaseTableName, recordId: recordId, detail: String(describing: error))
        }
        let issues = record.validationIssues
        if !issues.isEmpty {
            let detail = issues.map(\.description).joined(separator: "; ")
            throw DataIntegrityError(table: databaseTableName, recordId: recordId, detail: detail)
        }
        return record
    }

    static func fetchAllValidated(
        _ db: Database,
        sql: String,
        arguments: StatementArguments = StatementArguments()
    ) throws -> [Self] {
        let rows = try Row.fetchAll(db, sql: sql, arguments: arguments)
        return try rows.map { try decodeValidated($0) }
    }

    /// Every live (not soft-deleted) row of the table, validated.
    static func fetchAllLiveValidated(_ db: Database) throws -> [Self] {
        try fetchAllValidated(db, sql: "SELECT * FROM \(databaseTableName) WHERE deleted_at IS NULL ORDER BY created_at, id")
    }
}
