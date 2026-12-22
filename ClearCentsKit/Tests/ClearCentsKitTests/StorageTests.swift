import Foundation
import GRDB
import Testing
@testable import ClearCentsKit

private func sequentialIds(_ prefix: String) -> () -> String {
    var counter = 0
    return {
        counter += 1
        return "\(prefix)-\(String(format: "%04d", counter))"
    }
}

private func makeSeed() -> DevelopmentSeed {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/Edmonton") ?? .current
    let now = calendar.date(from: DateComponents(year: 2026, month: 11, day: 14, hour: 9, minute: 58)) ?? Date()
    return DevelopmentSeed(newId: sequentialIds("seed"), now: now, calendar: calendar)
}

@Suite("Preferences")
struct PreferencesTests {
    @Test("default to CAD on a fresh install")
    func defaults() throws {
        let test = try TestDatabase()
        let loaded = try test.database.loadPreferences()
        #expect(loaded.preferences == UserPreferences())
        #expect(loaded.preferences.currencyCode == "CAD")
        #expect(loaded.preferences.localeIdentifier == "en_CA")
        #expect(loaded.preferences.debtStrategy == .avalanche)
        #expect(loaded.unreadableKeys.isEmpty)
    }

    @Test("save and reload a changed setting")
    func saveAndReload() throws {
        let test = try TestDatabase()
        try test.database.save(.currencyCode("USD"))
        try test.database.save(.extraDebtPaymentCents(10_000))
        try test.database.save(.appLockEnabled(true))
        try test.database.save(.weekStartsOn(.monday))
        try test.database.save(.debtStrategy(.snowball))
        let completed = Date(timeIntervalSince1970: 1_800_000_000)
        try test.database.save(.onboardingCompletedAt(completed))
        try test.database.save(.currencyCode("EUR"))

        let loaded = try test.database.loadPreferences()
        #expect(loaded.unreadableKeys.isEmpty)
        #expect(loaded.preferences.currencyCode == "EUR")
        #expect(loaded.preferences.extraDebtPaymentCents == 10_000)
        #expect(loaded.preferences.appLockEnabled)
        #expect(loaded.preferences.weekStartsOn == .monday)
        #expect(loaded.preferences.debtStrategy == .snowball)
        #expect(loaded.preferences.onboardingCompletedAt == completed)
    }

    @Test("refuse an invalid value")
    func rejectsInvalid() throws {
        let test = try TestDatabase()
        #expect(throws: ValidationError.self) { try test.database.save(.currencyCode("dollars")) }
        #expect(throws: ValidationError.self) { try test.database.save(.currencyCode("JPY")) }
        #expect(throws: ValidationError.self) { try test.database.save(.extraDebtPaymentCents(-1)) }
        #expect(try test.count("SELECT count(*) FROM user_preferences") == 0)
    }

    @Test("report an unreadable stored value, fall back to the default, and keep the stored row")
    func unreadableValue() throws {
        let test = try TestDatabase()
        let now = TestDatabase.now
        try test.execute("""
            INSERT INTO user_preferences (key, value, updated_at)
            VALUES ('debtStrategy', '"fastest"', ?), ('fromTheFuture', '42', ?)
            """, [now, now])
        let loaded = try test.database.loadPreferences()
        #expect(loaded.preferences.debtStrategy == .avalanche)
        #expect(loaded.unreadableKeys == [.debtStrategy])
        #expect(try test.count("SELECT count(*) FROM user_preferences") == 2)
    }
}

@Suite("Storage summary")
struct StorageSummaryTests {
    @Test("reports a fresh install as built-in categories only")
    func freshInstall() throws {
        let test = try TestDatabase()
        let summary = try test.database.storageSummary()
        #expect(summary.schemaVersion == Schema.migrationIdentifiers.count)
        #expect(summary.categoryCount == 22)
        #expect(summary.userRecordCount == 0)
    }

    @Test("counts a custom category as user data")
    func customCategory() throws {
        let test = try TestDatabase()
        try test.execute(
            "INSERT INTO categories (id, kind, name, created_at, updated_at) VALUES ('c1', 'expense', 'Pets', ?, ?)",
            [TestDatabase.now, TestDatabase.now]
        )
        let summary = try test.database.storageSummary()
        #expect(summary.categoryCount == 23)
        #expect(summary.userRecordCount == 1)
    }
}

@Suite("Development sample data")
struct DevelopmentSeedTests {
    @Test("loads into every table, and every stored row decodes and validates")
    func loadsEverywhere() throws {
        let test = try TestDatabase()
        try makeSeed().load(into: test.database)

        try test.database.dbWriter.read { db in
            #expect(try !LedgerCategory.fetchAllLiveValidated(db).isEmpty)
            #expect(try !IncomeSource.fetchAllLiveValidated(db).isEmpty)
            #expect(try !LedgerTransaction.fetchAllLiveValidated(db).isEmpty)
            #expect(try !CapturedEntry.fetchAllLiveValidated(db).isEmpty)
            #expect(try !PlannedExpense.fetchAllLiveValidated(db).isEmpty)
            #expect(try !PlannedOccurrence.fetchAllLiveValidated(db).isEmpty)
            #expect(try !RecurringExpense.fetchAllLiveValidated(db).isEmpty)
            #expect(try !MonthlyBudget.fetchAllLiveValidated(db).isEmpty)
            #expect(try !TrackingPeriod.fetchAllLiveValidated(db).isEmpty)
            #expect(try !TrackingPlanItem.fetchAllLiveValidated(db).isEmpty)
            #expect(try !Debt.fetchAllLiveValidated(db).isEmpty)
            #expect(try !DebtPayment.fetchAllLiveValidated(db).isEmpty)
            #expect(try !DebtBalanceSnapshot.fetchAllLiveValidated(db).isEmpty)
            #expect(try !Goal.fetchAllLiveValidated(db).isEmpty)
            #expect(try Row.fetchAll(db, sql: "PRAGMA foreign_key_check").isEmpty)
        }
        #expect(try test.database.storageSummary().userRecordCount > 30)
    }

    @Test("round-trips records exactly")
    func roundTrip() throws {
        let test = try TestDatabase()
        try makeSeed().load(into: test.database)
        try test.database.dbWriter.read { db in
            let captures = try CapturedEntry.fetchAllLiveValidated(db)
            let flagged = try #require(captures.first { $0.rawText == "Dinner and a movie" })
            #expect(flagged.flags == [.missingAmount, .uncertainCategory])
            #expect(flagged.source == .quickAdd)
            let debts = try Debt.fetchAllLiveValidated(db)
            let line = try #require(debts.first { $0.name == "Line of credit" })
            #expect(line.aprPpm == 94_500)
            #expect(line.promoAprPpm == 39_900)
            #expect(line.promoExpiresOn != nil)
            #expect(line.type == .lineOfCredit)
        }
    }

    @Test("keeps unconfirmed captures out of the official ledger")
    func capturesStayOutOfLedger() throws {
        let test = try TestDatabase()
        try makeSeed().load(into: test.database)
        try test.database.dbWriter.read { db in
            let captures = try CapturedEntry.fetchAllLiveValidated(db)
            let ledger = try LedgerTransaction.fetchAllLiveValidated(db)
            let transactionIds = Set(ledger.map(\.id))
            let pending = captures.filter { $0.status == .pending }
            let confirmed = captures.filter { $0.status == .confirmed }

            #expect(!pending.isEmpty)
            #expect(pending.allSatisfy { $0.transactionId == nil })
            #expect(confirmed.allSatisfy { entry in
                guard let id = entry.transactionId else { return false }
                return transactionIds.contains(id)
            })
            // The raw text is kept exactly as typed, even where the parsed description differs.
            #expect(confirmed.map(\.rawText).contains("Walmart groceries 125.40"))
        }
    }

    @Test("refuses to run when user data exists, and writes nothing")
    func refusesSecondRun() throws {
        let test = try TestDatabase()
        try makeSeed().load(into: test.database)
        let before = try test.count("SELECT count(*) FROM transactions")
        #expect(throws: DevelopmentSeed.Refused.self) { try makeSeed().load(into: test.database) }
        #expect(try test.count("SELECT count(*) FROM transactions") == before)
    }
}
