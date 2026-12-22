import Foundation
import GRDB
import Testing
@testable import ClearCentsKit

@Suite("Migrations")
struct MigrationTests {
    @Test("builds the full schema on a fresh database")
    func freshSchema() throws {
        let test = try TestDatabase()
        let tables = try test.database.dbWriter.read { db -> [String] in
            try String.fetchAll(db, sql: """
                SELECT name FROM sqlite_schema
                WHERE type = 'table' AND name NOT LIKE 'sqlite_%' AND name <> 'grdb_migrations'
                ORDER BY name
                """)
        }
        #expect(tables == (StoredTables.all + ["user_preferences"]).sorted())
        #expect(try test.database.schemaVersion() == Schema.migrationIdentifiers.count)
    }

    @Test("reopening an up-to-date database changes nothing")
    func reopen() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        _ = try AppDatabase(queue)
        let reopened = try AppDatabase(queue)
        #expect(try reopened.schemaVersion() == Schema.migrationIdentifiers.count)
        #expect(try reopened.categories().count == 22)
    }

    @Test("rolls a failed migration back completely and keeps earlier data")
    func failedMigrationRollsBack() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        _ = try AppDatabase(queue)

        var migrator = AppDatabase.makeMigrator()
        migrator.registerMigration("v2_broken") { db in
            try db.execute(sql: "CREATE TABLE half_done (id TEXT)")
            try db.execute(sql: "INSERT INTO table_that_does_not_exist VALUES (1)")
        }
        #expect(throws: DatabaseMigrationError.self) {
            _ = try AppDatabase(queue, migrator: migrator, knownMigrations: Schema.migrationIdentifiers + ["v2_broken"])
        }

        let reopened = try AppDatabase(queue)
        let leftover = try queue.read { db in try db.tableExists("half_done") }
        #expect(!leftover)
        #expect(try reopened.schemaVersion() == Schema.migrationIdentifiers.count)
        #expect(try reopened.categories().count == 22)
    }

    @Test("refuses to open data written by a newer app version")
    func refusesNewerDatabase() throws {
        let queue = try DatabaseQueue(configuration: AppDatabase.makeConfiguration())
        _ = try AppDatabase(queue)
        try queue.write { db in
            try db.execute(sql: "INSERT INTO grdb_migrations (identifier) VALUES ('v99_from_the_future')")
        }
        #expect(throws: DatabaseTooNewError.self) { _ = try AppDatabase(queue) }
        #expect(DatabaseProblem(DatabaseTooNewError(unknownMigrations: ["v99"])).canRetry == false)
    }

    @Test("every enum value is allowed by the schema")
    func enumsMatchSchema() {
        let schema = Schema.v1Initial
        let raws: [String] =
            FlowKind.allCases.map(\.rawValue) + Frequency.allCases.map(\.rawValue) + Cadence.allCases.map(\.rawValue)
            + IncomeSchedule.allCases.map(\.rawValue) + CaptureStatus.allCases.map(\.rawValue)
            + CaptureSource.allCases.map(\.rawValue) + OccurrenceStatus.allCases.map(\.rawValue)
            + RecurringOrigin.allCases.map(\.rawValue) + RecurringStatus.allCases.map(\.rawValue)
            + TrackingStatus.allCases.map(\.rawValue) + DebtType.allCases.map(\.rawValue)
            + DebtStatus.allCases.map(\.rawValue) + BalanceSnapshotSource.allCases.map(\.rawValue)
            + GoalType.allCases.map(\.rawValue) + GoalOrigin.allCases.map(\.rawValue) + GoalStatus.allCases.map(\.rawValue)
        for raw in raws {
            #expect(schema.contains("'\(raw)'"), "Schema has no CHECK value '\(raw)'")
        }
    }
}

@Suite("Built-in categories")
struct BuiltInCategoryTests {
    @Test("match the product spec exactly, in order")
    func names() throws {
        let test = try TestDatabase()
        let expense = try test.database.categories(kind: .expense).map(\.name)
        let income = try test.database.categories(kind: .income).map(\.name)
        #expect(expense == [
            "Housing", "Utilities", "Groceries", "Transportation", "Fuel", "Restaurants", "Shopping",
            "Entertainment", "Subscriptions", "Insurance", "Healthcare", "Personal care", "Education",
            "Travel", "Debt payments", "Other",
        ])
        #expect(income == [
            "Employment income", "Overtime", "Side income", "Freelance income", "Investment income", "Other income",
        ])
    }

    @Test("use the stable keys, ids, names and icons the code refers to")
    func matchSystemCategory() throws {
        let test = try TestDatabase()
        let stored = try test.database.categories()
        #expect(stored.count == SystemCategory.allCases.count)
        for category in stored {
            let system = try #require(category.systemCategory, "Unknown system key \(category.systemKey ?? "nil")")
            #expect(category.id == system.id)
            #expect(category.kind == system.kind)
            #expect(category.name == system.defaultName)
            #expect(category.icon == system.symbolName)
        }
    }
}

@Suite("Constraints that protect financial data")
struct ConstraintTests {
    @Test("accepts a valid transaction")
    func validTransaction() throws {
        let test = try TestDatabase()
        try test.insert(into: "transactions", test.transactionRow())
        #expect(try test.count("SELECT count(*) FROM transactions") == 1)
    }

    @Test("stores money as whole cents only")
    func wholeCents() throws {
        let test = try TestDatabase()
        let badAmounts: [any DatabaseValueConvertible] = [6.5, "six fifty", 0, -650]
        for bad in badAmounts {
            #expect(test.failure { try test.insert(into: "transactions", test.transactionRow(["amount_cents": bad])) } != nil)
        }
    }

    @Test("rejects impossible or malformed dates")
    func dates() throws {
        let test = try TestDatabase()
        for bad in ["2026-02-30", "2026-2-3", "14/11/2026"] {
            #expect(test.failure { try test.insert(into: "transactions", test.transactionRow(["occurred_on": bad])) } != nil)
        }
    }

    @Test("keeps expenses in expense categories and income in income categories")
    func categoryKinds() throws {
        let test = try TestDatabase()
        let wrongKind = test.failure {
            try test.insert(into: "transactions", test.transactionRow(["category_id": "cat-income-employment"]))
        }
        #expect(wrongKind?.contains("both be expense") == true)
        #expect(test.failure { try test.insert(into: "transactions", test.transactionRow(["category_id": "missing"])) } != nil)

        try test.insert(into: "transactions", test.transactionRow())
        let update = test.failure {
            try test.execute("UPDATE transactions SET category_id = 'cat-income-employment' WHERE id = 'txn-1'")
        }
        #expect(update?.contains("both be expense") == true)
        let kindChange = test.failure {
            try test.execute("UPDATE categories SET kind = 'income' WHERE id = 'cat-expense-restaurants'")
        }
        #expect(kindChange?.contains("cannot change") == true)
    }

    @Test("never lets the original captured text be rewritten")
    func rawTextIsPermanent() throws {
        let test = try TestDatabase()
        try test.insert(into: "captured_entries", test.captureRow())
        let rewrite = test.failure {
            try test.execute("UPDATE captured_entries SET raw_text = 'Coffee 65.00' WHERE id = 'cap-1'")
        }
        #expect(rewrite?.contains("cannot be changed") == true)
        try test.execute("UPDATE captured_entries SET parsed_description = 'Coffee' WHERE id = 'cap-1'")
    }

    @Test("only treats a capture as confirmed when it points at a real transaction")
    func confirmedCaptures() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        #expect(test.failure {
            try test.insert(into: "captured_entries", test.captureRow(["status": "confirmed", "resolved_at": now]))
        } != nil)
        #expect(test.failure {
            try test.insert(into: "captured_entries", test.captureRow(["status": "confirmed", "resolved_at": now, "transaction_id": "missing"]))
        } != nil)
        #expect(test.failure {
            try test.insert(into: "captured_entries", test.captureRow(["status": "pending", "transaction_id": "txn-1"]))
        } != nil)

        try test.insert(into: "transactions", test.transactionRow())
        try test.insert(into: "captured_entries", test.captureRow(["status": "confirmed", "resolved_at": now, "transaction_id": "txn-1"]))
    }

    @Test("cannot confirm two captures into the same transaction")
    func oneCapturePerTransaction() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        try test.insert(into: "transactions", test.transactionRow())
        try test.insert(into: "captured_entries", test.captureRow(["status": "confirmed", "resolved_at": now, "transaction_id": "txn-1"]))
        let second = test.failure {
            try test.insert(into: "captured_entries", test.captureRow([
                "id": "cap-2", "status": "confirmed", "resolved_at": now, "transaction_id": "txn-1",
            ]))
        }
        #expect(second?.contains("UNIQUE") == true)
    }

    @Test("cannot settle two expected bills with the same payment")
    func oneBillPerPayment() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        try test.insert(into: "transactions", test.transactionRow([
            "category_id": "cat-expense-housing", "description": "Rent", "amount_cents": 145_000,
        ]))
        try test.execute("""
            INSERT INTO planned_expenses (id, name, category_id, expected_amount_cents, frequency, first_due_on, is_fixed, created_at, updated_at)
            VALUES ('plan-1', 'Rent', 'cat-expense-housing', 145000, 'monthly', '2026-11-01', 1, ?, ?)
            """, [now, now])
        func settle(_ id: String, _ dueOn: String) throws {
            try test.execute("""
                INSERT INTO planned_occurrences (id, planned_expense_id, due_on, expected_amount_cents, status, transaction_id, resolved_at, created_at, updated_at)
                VALUES (?, 'plan-1', ?, 145000, 'paid', 'txn-1', ?, ?, ?)
                """, [id, dueOn, now, now, now])
        }
        try settle("occ-1", "2026-11-01")
        #expect(test.failure { try settle("occ-2", "2026-12-01") }?.contains("UNIQUE") == true)
    }

    @Test("allows only one open tracking period")
    func oneOpenTrackingPeriod() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        func start(_ id: String, _ status: String) throws {
            try test.execute("""
                INSERT INTO tracking_periods (id, starts_on, ends_on, status, created_at, updated_at)
                VALUES (?, '2026-11-01', '2026-11-30', ?, ?, ?)
                """, [id, status, now, now])
        }
        try start("period-1", "active")
        #expect(test.failure { try start("period-2", "active") }?.contains("UNIQUE") == true)
        #expect(test.failure { try start("period-3", "awaiting_reconciliation") }?.contains("UNIQUE") == true)
        try start("period-4", "cancelled")
    }

    @Test("requires a promotional rate and its expiry date together")
    func promotionalPair() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        func addDebt(_ id: String, _ promoAPR: (any DatabaseValueConvertible)?, _ promoExpires: (any DatabaseValueConvertible)?) throws {
            try test.execute("""
                INSERT INTO debts (id, name, type, balance_cents, starting_balance_cents, apr_ppm, minimum_payment_cents, due_day, promo_apr_ppm, promo_expires_on, created_at, updated_at)
                VALUES (?, 'Visa', 'credit_card', 420000, 420000, 209900, 12600, 21, ?, ?, ?, ?)
                """, [id, promoAPR, promoExpires, now, now])
        }
        #expect(test.failure { try addDebt("debt-1", 39_900, nil) } != nil)
        #expect(test.failure { try addDebt("debt-2", nil, "2027-03-31") } != nil)
        try addDebt("debt-3", 39_900, "2027-03-31")
        try addDebt("debt-4", nil, nil)
    }
}

@Suite("Model validation")
struct ModelValidationTests {
    @Test("a transaction rejects zero amounts and blank descriptions before reaching the database")
    func transactionValidation() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let transaction = LedgerTransaction(
            id: "t", kind: .income, amountCents: 0, description: "  ", categoryId: "cat-income-employment",
            occurredAt: now, occurredOn: LocalDate(year: 2026, month: 11, day: 14)!, isFixed: true,
            incomeSourceId: nil, notes: nil, createdAt: now, updatedAt: now, deletedAt: nil
        )
        let fields = Set(transaction.validationIssues.map(\.field))
        #expect(fields == ["amountCents", "description", "isFixed"])
        #expect(throws: ValidationError.self) { try transaction.validate() }
    }
}
