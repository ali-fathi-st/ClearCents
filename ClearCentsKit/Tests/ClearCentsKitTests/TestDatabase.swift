import Foundation
import GRDB
@testable import ClearCentsKit

/// A fresh, migrated in-memory database with helpers for raw-SQL constraint tests.
struct TestDatabase {
    static let now = "2026-11-14T17:00:00Z"

    let database: AppDatabase

    init() throws {
        database = try AppDatabase.inMemory()
    }

    func execute(_ sql: String, _ arguments: StatementArguments = StatementArguments()) throws {
        try database.dbWriter.write { db in
            try db.execute(sql: sql, arguments: arguments)
        }
    }

    func count(_ sql: String) throws -> Int {
        try database.dbWriter.read { db -> Int in
            try Int.fetchOne(db, sql: sql) ?? 0
        }
    }

    func insert(into table: String, _ values: [String: any DatabaseValueConvertible]) throws {
        let columns = values.keys.sorted()
        let placeholders = columns.map { _ in "?" }.joined(separator: ", ")
        let arguments = StatementArguments(columns.map { values[$0] })
        try execute("INSERT INTO \(table) (\(columns.joined(separator: ", "))) VALUES (\(placeholders))", arguments)
    }

    /// The error message an operation fails with, or nil if it succeeded.
    func failure(_ body: () throws -> Void) -> String? {
        do {
            try body()
            return nil
        } catch {
            return String(describing: error)
        }
    }

    // MARK: Row builders

    func transactionRow(_ overrides: [String: any DatabaseValueConvertible] = [:]) -> [String: any DatabaseValueConvertible] {
        var row: [String: any DatabaseValueConvertible] = [
            "id": "txn-1",
            "kind": "expense",
            "amount_cents": 650,
            "description": "Coffee",
            "category_id": "cat-expense-restaurants",
            "occurred_at": TestDatabase.now,
            "occurred_on": "2026-11-14",
            "created_at": TestDatabase.now,
            "updated_at": TestDatabase.now,
        ]
        row.merge(overrides) { _, new in new }
        return row
    }

    func captureRow(_ overrides: [String: any DatabaseValueConvertible] = [:]) -> [String: any DatabaseValueConvertible] {
        var row: [String: any DatabaseValueConvertible] = [
            "id": "cap-1",
            "raw_text": "Coffee 6.50",
            "captured_at": TestDatabase.now,
            "captured_on": "2026-11-14",
            "created_at": TestDatabase.now,
            "updated_at": TestDatabase.now,
        ]
        row.merge(overrides) { _, new in new }
        return row
    }
}
