#if DEBUG
import Foundation
import GRDB

/// DEVELOPMENT SAMPLE DATA. Debug builds only; never compiled into a release.
///
/// Fills an empty database with a small, believable household so screens can
/// be built and reviewed against realistic numbers. It refuses to run unless
/// the database holds no user records, so sample rows can never mix with real
/// ones. Every row goes through the same validation and SQL constraints as
/// real data, which makes it an end-to-end test of the schema too.
public struct DevelopmentSeed {
    public struct Refused: Error, Hashable, Sendable, LocalizedError {
        public let table: String
        public var errorDescription: String? {
            "Sample data was not loaded: the database already contains \(table) records."
        }
    }

    var newId: () -> String
    var now: Date
    var calendar: Calendar

    public init(newId: @escaping () -> String = { UUID().uuidString.lowercased() }, now: Date = Date(), calendar: Calendar = .current) {
        self.newId = newId
        // Whole seconds, so stored instants compare equal after a round trip.
        self.now = Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down))
        self.calendar = calendar
    }

    public func load(into database: AppDatabase) throws {
        try database.dbWriter.write { db in
            for table in StoredTables.all where table != LedgerCategory.databaseTableName {
                let count = try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)") ?? 0
                if count > 0 { throw Refused(table: table) }
            }
            try self.insertAll(db)
        }
    }

    // swiftlint:disable:next function_body_length
    private func insertAll(_ db: Database) throws {
        let today = LocalDate(now, calendar: calendar)
        func day(_ offset: Int) -> LocalDate { today.adding(days: offset) }
        let monthStart = today.yearMonth.firstDay
        /// Noon local time on the given day.
        func at(_ date: LocalDate) -> Date {
            calendar.date(byAdding: .hour, value: 12, to: date.startOfDay(in: calendar)) ?? now
        }
        func cat(_ system: SystemCategory) -> String { system.id }

        // ── Income ────────────────────────────────────────────────────────
        let paycheque = IncomeSource(
            id: newId(), name: "Paycheque", categoryId: cat(.employment), expectedAmountCents: 240_000,
            schedule: .biweekly, anchorDate: day(-10), semimonthlyFirstDay: nil, semimonthlySecondDay: nil,
            isActive: true, notes: nil, createdAt: now, updatedAt: now, deletedAt: nil
        )

        // ── Confirmed transactions (the official ledger) ─────────────────
        func expense(_ text: String, _ cents: Cents, _ category: SystemCategory, _ on: LocalDate, fixed: Bool = false) -> LedgerTransaction {
            LedgerTransaction(
                id: newId(), kind: .expense, amountCents: cents, description: text, categoryId: cat(category),
                occurredAt: at(on), occurredOn: on, isFixed: fixed, incomeSourceId: nil, notes: nil,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        let pay = LedgerTransaction(
            id: newId(), kind: .income, amountCents: 240_000, description: "Paycheque", categoryId: cat(.employment),
            occurredAt: at(day(-10)), occurredOn: day(-10), isFixed: false, incomeSourceId: paycheque.id, notes: nil,
            createdAt: now, updatedAt: now, deletedAt: nil
        )
        let rent = expense("Rent", 145_000, .housing, monthStart, fixed: true)
        let groceries = expense("Walmart groceries", 12_540, .groceries, day(-6))
        let gas = expense("Gas", 6_500, .fuel, day(-5))
        let netflix = expense("Netflix", 1_899, .subscriptions, day(-4), fixed: true)
        let visaPaymentTransaction = expense("Visa payment", 12_600, .debtPayments, day(-3))
        let coffee = expense("Coffee", 650, .restaurants, day(-2))
        let gymLastMonth = expense("Gym membership", 4_999, .personalCare, day(-33), fixed: true)
        let gymThisMonth = expense("Gym membership", 4_999, .personalCare, day(-3), fixed: true)
        let transactions = [pay, rent, groceries, gas, netflix, visaPaymentTransaction, coffee, gymLastMonth, gymThisMonth]

        // ── Capture inbox ────────────────────────────────────────────────
        func capture(
            _ rawText: String, _ on: LocalDate,
            status: CaptureStatus = .pending, kind: FlowKind? = nil, cents: Cents? = nil, text: String? = nil,
            category: String? = nil, flags: [CaptureFlag] = [], duplicateOf: String? = nil,
            transactionId: String? = nil, resolvedAt: Date? = nil
        ) -> CapturedEntry {
            CapturedEntry(
                id: newId(), rawText: rawText, capturedAt: at(on), capturedOn: on, source: .quickAdd, status: status,
                parserVersion: 1, parsedKind: kind, parsedAmountCents: cents, parsedDescription: text,
                parsedOccurredOn: on, suggestedCategoryId: category, flags: flags,
                duplicateOfTransactionId: duplicateOf, duplicateOfEntryId: nil, transactionId: transactionId,
                resolvedAt: resolvedAt, createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        func confirmed(_ rawText: String, _ transaction: LedgerTransaction) -> CapturedEntry {
            capture(
                rawText, transaction.occurredOn, status: .confirmed, kind: transaction.kind,
                cents: transaction.amountCents, text: transaction.description, category: transaction.categoryId,
                transactionId: transaction.id, resolvedAt: transaction.occurredAt
            )
        }
        let captures: [CapturedEntry] = [
            confirmed("Walmart groceries 125.40", groceries),
            confirmed("Gas 65", gas),
            confirmed("Coffee 6.50", coffee),
            capture("Lunch 18.75", day(-1), kind: .expense, cents: 1_875, text: "Lunch", category: cat(.restaurants)),
            capture("Dinner and a movie", day(-1), text: "Dinner and a movie", flags: [.missingAmount, .uncertainCategory]),
            capture(
                "Coffee 6.50", day(-2), kind: .expense, cents: 650, text: "Coffee", category: cat(.restaurants),
                flags: [.possibleDuplicate], duplicateOf: coffee.id
            ),
            capture("Refund 20", today, cents: 2_000, text: "Refund", flags: [.ambiguousKind, .uncertainCategory]),
            capture("asdf", day(-7), status: .discarded, flags: [.missingAmount], resolvedAt: at(day(-7))),
        ]

        // ── The plan ─────────────────────────────────────────────────────
        func plan(_ name: String, _ cents: Cents, _ category: SystemCategory, _ firstDue: LocalDate?, fixed: Bool) -> PlannedExpense {
            PlannedExpense(
                id: newId(), name: name, categoryId: cat(category), expectedAmountCents: cents, frequency: .monthly,
                firstDueOn: firstDue, semimonthlySecondDay: nil, isFixed: fixed, isActive: true, endsOn: nil, notes: nil,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        let planRent = plan("Rent", 145_000, .housing, monthStart, fixed: true)
        let planInternet = plan("Internet", 8_999, .utilities, day(5), fixed: true)
        let planNetflix = plan("Netflix", 1_899, .subscriptions, day(-4), fixed: true)
        let planInsurance = plan("Car insurance", 14_200, .insurance, day(12), fixed: true)
        let planGroceries = plan("Groceries", 60_000, .groceries, nil, fixed: false)
        let planFuel = plan("Fuel", 18_000, .fuel, nil, fixed: false)
        let plans = [planRent, planInternet, planNetflix, planInsurance, planGroceries, planFuel]

        func occurrence(_ planned: PlannedExpense, paidBy transaction: LedgerTransaction?) -> PlannedOccurrence {
            PlannedOccurrence(
                id: newId(), plannedExpenseId: planned.id, dueOn: planned.firstDueOn ?? today,
                expectedAmountCents: planned.expectedAmountCents, status: transaction == nil ? .expected : .paid,
                transactionId: transaction?.id, resolvedAt: transaction?.occurredAt,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        let occurrences = [
            occurrence(planRent, paidBy: rent),
            occurrence(planNetflix, paidBy: netflix),
            occurrence(planInternet, paidBy: nil),
            occurrence(planInsurance, paidBy: nil),
        ]

        let recurring = [
            RecurringExpense(
                id: newId(), name: "Netflix", matchKey: "netflix", categoryId: cat(.subscriptions),
                typicalAmountCents: 1_899, cadence: .monthly, isFixed: true, origin: .user, status: .confirmed,
                firstSeenOn: day(-4), lastSeenOn: day(-4), nextExpectedOn: nil, occurrenceCount: 1,
                plannedExpenseId: planNetflix.id, createdAt: now, updatedAt: now, deletedAt: nil
            ),
            // Seen twice, a month apart, and not in the plan: the kind of leak the app should surface.
            RecurringExpense(
                id: newId(), name: "Gym membership", matchKey: "gym membership", categoryId: cat(.personalCare),
                typicalAmountCents: 4_999, cadence: .monthly, isFixed: true, origin: .detected, status: .suggested,
                firstSeenOn: day(-33), lastSeenOn: day(-3), nextExpectedOn: day(27), occurrenceCount: 2,
                plannedExpenseId: nil, createdAt: now, updatedAt: now, deletedAt: nil
            ),
        ]

        func budget(_ category: SystemCategory, _ cents: Cents) -> MonthlyBudget {
            MonthlyBudget(
                id: newId(), month: today.yearMonth, categoryId: cat(category), limitCents: cents,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        let budgets = [budget(.groceries, 60_000), budget(.restaurants, 15_000), budget(.fuel, 18_000)]

        // ── 30-day tracking, nine days in ────────────────────────────────
        let tracking = TrackingPeriod(
            id: newId(), startsOn: day(-9), endsOn: day(-9 + TrackingPeriod.standardLengthInDays - 1),
            status: .active, reconciledAt: nil, createdAt: now, updatedAt: now, deletedAt: nil
        )
        let planItems = plans.map { planned in
            TrackingPlanItem(
                id: newId(), trackingPeriodId: tracking.id, plannedExpenseId: planned.id, name: planned.name,
                categoryId: planned.categoryId, expectedTotalCents: planned.expectedAmountCents,
                expectedOccurrences: planned.isFixed ? 1 : 0, isFixed: planned.isFixed,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }

        // ── Debts ────────────────────────────────────────────────────────
        func debt(
            _ name: String, _ type: DebtType, creditor: String, balance: Cents, starting: Cents, apr: RatePPM,
            minimum: Cents, dueDay: Int, promoAPR: RatePPM? = nil, promoExpires: LocalDate? = nil
        ) -> Debt {
            Debt(
                id: newId(), name: name, type: type, creditorName: creditor, balanceCents: balance,
                startingBalanceCents: starting, aprPpm: apr, minimumPaymentCents: minimum, dueDay: dueDay,
                promoAprPpm: promoAPR, promoExpiresOn: promoExpires, notes: nil, status: .active, paidOffOn: nil,
                createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        let visa = debt("Visa", .creditCard, creditor: "Sample Bank", balance: 420_000, starting: 432_600,
                        apr: 209_900, minimum: 12_600, dueDay: 21)
        let studentLoan = debt("Student loan", .studentLoan, creditor: "Sample Student Aid", balance: 1_180_000,
                               starting: 1_180_000, apr: 62_000, minimum: 14_500, dueDay: 28)
        let lineOfCredit = debt("Line of credit", .lineOfCredit, creditor: "Sample Credit Union", balance: 250_000,
                                starting: 250_000, apr: 94_500, minimum: 7_500, dueDay: 5,
                                promoAPR: 39_900, promoExpires: day(120))
        let debts = [visa, studentLoan, lineOfCredit]

        let visaPayment = DebtPayment(
            id: newId(), debtId: visa.id, amountCents: 12_600, paidOn: day(-3),
            transactionId: visaPaymentTransaction.id, note: nil, createdAt: now, updatedAt: now, deletedAt: nil
        )
        var snapshots = debts.map { owed in
            DebtBalanceSnapshot(
                id: newId(), debtId: owed.id, balanceCents: owed.startingBalanceCents, recordedOn: day(-40),
                source: .initial, debtPaymentId: nil, createdAt: now, updatedAt: now, deletedAt: nil
            )
        }
        snapshots.append(DebtBalanceSnapshot(
            id: newId(), debtId: visa.id, balanceCents: visa.balanceCents, recordedOn: day(-3),
            source: .payment, debtPaymentId: visaPayment.id, createdAt: now, updatedAt: now, deletedAt: nil
        ))

        // ── Goals ────────────────────────────────────────────────────────
        let goals = [
            Goal(
                id: newId(), name: "Emergency fund", type: .emergencyFund, targetAmountCents: 300_000,
                currentAmountCents: 45_000, baselineAmountCents: nil, deadline: day(365),
                monthlyContributionCents: 15_000, debtId: nil, categoryId: nil, origin: .user, status: .active,
                achievedOn: nil, notes: nil, createdAt: now, updatedAt: now, deletedAt: nil
            ),
            Goal(
                id: newId(), name: "Pay off Visa", type: .payOffDebt, targetAmountCents: 432_600,
                currentAmountCents: 12_600, baselineAmountCents: nil, deadline: nil,
                monthlyContributionCents: 25_000, debtId: visa.id, categoryId: nil, origin: .suggested,
                status: .active, achievedOn: nil, notes: nil, createdAt: now, updatedAt: now, deletedAt: nil
            ),
        ]

        // ── Write everything (the caller's write block is one transaction) ─
        try paycheque.insertValidated(db)
        for record in transactions { try record.insertValidated(db) }
        for record in captures { try record.insertValidated(db) }
        for record in plans { try record.insertValidated(db) }
        for record in occurrences { try record.insertValidated(db) }
        for record in recurring { try record.insertValidated(db) }
        for record in budgets { try record.insertValidated(db) }
        try tracking.insertValidated(db)
        for record in planItems { try record.insertValidated(db) }
        for record in debts { try record.insertValidated(db) }
        try visaPayment.insertValidated(db)
        for record in snapshots { try record.insertValidated(db) }
        for record in goals { try record.insertValidated(db) }
    }
}
#endif
