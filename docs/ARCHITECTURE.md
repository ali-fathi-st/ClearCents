# ClearCents — Architecture

Native iOS personal budget and debt-management app. Local-first and offline, with no backend and no external AI.

This document is the Phase 1 deliverable. It covers the project structure, database schema, data models, navigation, and the rules every later phase builds on.

---

## 1. Principles

1. **The phone is the source of truth.** All financial data lives in one SQLite file in the app sandbox. Nothing is sent anywhere, and there are no analytics SDKs.
2. **Nothing counts until the user confirms it.** Typed text goes to a capture inbox. Only a confirmed entry becomes an official transaction. A planned bill is never treated as paid just because it is in the budget.
3. **Money is integers.** Amounts are integer cents (`Cents = Int`) and rates are integer parts per million. `Double` never touches a stored amount.
4. **The database defends itself.** `STRICT` tables, `CHECK` constraints, foreign keys and triggers reject bad data even if Swift code has a bug. Models also validate themselves before writing and after reading.
5. **Never silently discard data.** A stored row that fails validation raises `DataIntegrityError` and is reported, never dropped. A failed migration rolls back completely, and the database is never erased to "recover". Deletes are tombstones.
6. **Logic is separate from UI and storage.** Parsing, budgeting, reconciliation and payoff maths live in `ClearCentsKit` as plain Swift with unit tests. SwiftUI views contain no SQL and no money maths.

---

## 2. Stack

| Concern | Choice | Notes |
|---|---|---|
| UI | SwiftUI, iOS 17+ | `ContentUnavailableView`, `NavigationStack`, `Observation` |
| Language | Swift (Swift 5 language mode for now) | Moving to Swift 6 strict concurrency is a planned clean-up once the code has been compiled and tested in Xcode |
| Storage | SQLite via [GRDB](https://github.com/groue/GRDB.swift) 7 | WAL (`DatabasePool`), foreign keys on, `synchronous = FULL` |
| Validation | `Validatable` protocol on every model | Mirrors the SQL constraints with readable messages |
| Charts | Swift Charts (Phase 6) | Built into iOS; no dependency |
| App lock | LocalAuthentication / Face ID (Phase 7) | |
| Tests | Swift Testing (`import Testing`) | Run against a real in-memory SQLite database |
| Dependencies | GRDB only | |

**Why GRDB and not SwiftData:** the spec asks for SQLite, migrations, integer cents and hard guarantees against double-counting. SwiftData can't express `CHECK` constraints, partial unique indexes or triggers, and its CloudKit mode forbids unique constraints entirely. GRDB keeps all of those guarantees in the database itself, and iCloud sync can still be added later (§9).

---

## 3. Project structure

```
ClearCents.xcodeproj           App project (folders sync automatically; no file list to maintain)
ClearCents/                    App target: SwiftUI only
├── App/                       Entry point, launch/database gate, tab bar, environment
├── DesignSystem/              Tokens (spacing, radius, semantic colours) and shared views
├── Features/<Feature>/        One folder per tab or flow: Home, Activity, Budget, Debts, Insights, Settings
└── Assets.xcassets            AccentColor, AppIcon

ClearCentsKit/                 Swift package: everything that isn't a screen
├── Package.swift
├── Sources/ClearCentsKit/
│   ├── Domain/                Pure Swift. Never imports GRDB or SwiftUI.
│   │   ├── Money.swift        Cents, formatting, supported currencies
│   │   ├── AmountParser.swift Text → cents with no floating point
│   │   ├── Rates.swift        APR in ppm, monthly-interest estimate, promo rates
│   │   ├── LocalDate.swift    Calendar days vs instants, DST-safe date maths
│   │   ├── Validation.swift
│   │   └── Models/            One struct per table + enums + preferences
│   │   (Phase 3+: Parser/, Budget/, Reconciliation/, Payoff/, Goals/)
│   └── Persistence/           GRDB lives only here
│       ├── Schema.swift       Migration SQL (immutable once shipped)
│       ├── AppDatabase.swift  Open, configure, migrate, refuse newer schemas
│       ├── Records.swift      Model ↔ table mapping, validated insert/fetch
│       ├── DatabaseValues.swift  Enum/date ↔ column conversions
│       ├── PreferencesStore.swift, StorageSummary.swift
│       └── DevelopmentSeed.swift Debug-only sample household
└── Tests/ClearCentsKitTests/  Swift Testing suites
```

**Dependency direction.** An arrow means "may import":

```
ClearCents (SwiftUI) ──► ClearCentsKit
                          Persistence ──► Domain
                          Persistence ──► GRDB
```

Domain imports only Foundation. The app target never imports GRDB: it calls typed methods on `AppDatabase`.

---

## 4. Storage conventions

| Kind of value | Column | Example | Why |
|---|---|---|---|
| Money | `INTEGER` cents, `> 0` for transactions | `12540` = $125.40 | Exact; `STRICT` rejects `125.4` |
| Rate | `INTEGER` ppm of APR | `209900` = 20.99% | Three decimals of a percent, exact |
| Instant (`Date`) | `TEXT` ISO 8601 UTC | `2026-11-14T17:02:11Z` | "Exactly when" |
| Local date (`LocalDate`) | `TEXT` `YYYY-MM-DD`, `x IS date(x)` | `2026-11-14` | "Which day it counts toward"; rejects `2026-02-30` |
| Month (`YearMonth`) | `TEXT` `YYYY-MM` | `2026-11` | Budget months |
| Boolean | `INTEGER` 0/1 with `CHECK` | | |
| Enum | `TEXT` with `CHECK (x IN (…))` | `'credit_card'` | Same string as the Swift raw value; a test checks they match |
| List | `TEXT` JSON, `json_valid()` | `["possible_duplicate"]` | Capture flags only |

Every table except `user_preferences` has `id` (UUID text), `created_at`, `updated_at` and `deleted_at`. `deleted_at` is a tombstone: normal queries filter `deleted_at IS NULL`, and a future sync can propagate deletions. Built-in categories use stable readable ids (`cat-expense-groceries`) so every install agrees on them.

A transaction stores both `occurred_at` (instant) and `occurred_on` (local date). A coffee bought at 11 pm in Edmonton counts toward that day even though in UTC it is already the next day. `LocalDate` maths runs on integer epoch days, so daylight-saving changes can never add or drop a day.

**Currency.** CAD is the default and can be changed in preferences. Changing it relabels amounts; it does not convert them. Only two-decimal currencies are accepted: JPY, KWD and similar are refused rather than mis-scaled.

---

## 5. Data model

### 5.1 Tables

| Table (Swift type) | Purpose |
|---|---|
| `categories` (`LedgerCategory`) | 16 expense and 6 income built-ins from the spec, plus custom ones. A stable `system_key` lets the parser target "groceries" even after a rename. Has an optional standing monthly limit. A category's kind can never change. |
| `income_sources` (`IncomeSource`) | Expected income streams: weekly, biweekly, semimonthly (two pay days), monthly or irregular. |
| `transactions` (`LedgerTransaction`) | **The official ledger.** Confirmed money only. The amount is always positive; `kind` gives the direction. A trigger makes the category's kind match. |
| `captured_entries` (`CapturedEntry`) | **The capture inbox.** Raw text exactly as typed (a trigger blocks edits), the parser's reading, flags (`missing_amount`, `ambiguous_kind`, `possible_duplicate`, …), and a status of `pending`, `confirmed` or `discarded`. |
| `planned_expenses` (`PlannedExpense`) | What the user *expects* to spend: amount, frequency, due date, fixed or variable. |
| `planned_occurrences` (`PlannedOccurrence`) | One dated *expected bill* ("Rent, due 1 Dec"), settled by linking to exactly one transaction. |
| `recurring_expenses` (`RecurringExpense`) | Patterns in *actual* spending. One with no linked plan line is a recurring cost nobody planned for. |
| `monthly_budgets` (`MonthlyBudget`) | A per-category limit for one month. |
| `tracking_periods` (`TrackingPeriod`) | A 30-day run. Only one can be active or awaiting review at a time. |
| `tracking_plan_items` (`TrackingPlanItem`) | The plan frozen when a period starts, so mid-period edits can't change what "planned" meant. |
| `debts` (`Debt`) | Balance, starting balance, APR, minimum, due day, optional promo APR + expiry (both or neither), creditor, notes, status. |
| `debt_payments` (`DebtPayment`) | Payments, each optionally linked to the expense transaction that recorded the cash leaving. |
| `debt_balance_snapshots` (`DebtBalanceSnapshot`) | Balance history; drives the debt-reduction trend. |
| `goals` (`Goal`) | Pay off a debt, become debt-free, build an emergency fund, save, reduce spending, or custom. |
| `user_preferences` (`UserPreferences`) | Key → JSON. Every key has a default. Unreadable values fall back to the default *and are kept*, and the UI is told which keys. |

### 5.2 Relationships

```mermaid
erDiagram
  categories ||--o{ transactions : classifies
  categories ||--o{ planned_expenses : classifies
  categories ||--o{ monthly_budgets : limits
  categories ||--o{ income_sources : classifies
  categories ||--o{ recurring_expenses : classifies
  income_sources ||--o{ transactions : "paid as"
  captured_entries |o--o| transactions : "confirmed into (1:1)"
  captured_entries }o--o| transactions : "possible duplicate of"
  planned_expenses ||--o{ planned_occurrences : "falls due as"
  planned_occurrences |o--o| transactions : "paid by (1:1)"
  planned_expenses |o--o{ recurring_expenses : covers
  tracking_periods ||--o{ tracking_plan_items : freezes
  planned_expenses |o--o{ tracking_plan_items : "snapshot of"
  debts ||--o{ debt_payments : "paid by"
  debt_payments |o--o| transactions : "recorded as (1:1)"
  debts ||--o{ debt_balance_snapshots : history
  debts |o--o{ goals : "target of"
```

### 5.3 The four kinds of spending, and why nothing is double-counted

| Term | Where it lives | Counted as money spent? |
|---|---|---|
| **Planned** | `planned_expenses` | No. A statement of intent. |
| **Captured** | `captured_entries`, status `pending` | No. Inbox and tracking-day counts only. |
| **Confirmed** | `transactions` | **Yes. The only thing spending is summed from.** |
| **Outstanding expected bill** | `planned_occurrences`, status `expected` | No. Shown as upcoming; only reduces *projected* cash flow. |

The database itself enforces each of these, and each is covered by a test:

- A capture is `confirmed` **if and only if** it links to a transaction, and each transaction backs at most one capture (unique index). Confirming twice cannot create two expenses.
- A bill is `paid` **if and only if** it links to a transaction, and each transaction settles at most one bill. Rent paid once cannot settle two months.
- A debt payment links to at most one transaction. Paying the Visa counts once in cash flow (category "Debt payments") and once against the Visa balance, never twice in either.
- Projected spending for a month = confirmed transactions + `expected` bills not yet paid. A paid bill is excluded because its transaction is already counted.

### 5.4 Thirty-day tracking and reconciliation

A tracking period owns no rows. Membership is "dated within `starts_on … ends_on`". When a period starts, the plan is copied into `tracking_plan_items`. At the end, Phase 4 compares confirmed transactions with those frozen items and reports:

- planned items that occurred and planned items that did not (**never** assumed to have happened)
- unplanned spending
- recurring costs, possible duplicates and uncertain categories
- categories that went over budget

Every suggested change in the report goes through the same confirm step as the inbox.

---

## 6. Navigation

A native `TabView` with five tabs. Each tab is its own `NavigationStack` (large titles, push within the tab). Editors open as sheets.

```
TabView
├── Home       dashboard + quick-add field          (gear → Settings sheet)
├── Activity   transactions (income | expenses), capture inbox
├── Budget     planned expenses, category limits, 30-day tracking
├── Debts      debts, totals, payoff planner
└── Insights   goals, trends, planned vs actual
```

**Built in Phase 1:** the tab bar, the five tab stacks with honest empty states, the startup database gate with its error screen, and the Settings sheet, which reads real values from the database. In Debug builds, Settings also has a "Load Sample Data" button.

**Planned screens**, each added in its phase:

| Screen | Presentation | Phase |
|---|---|---|
| Dashboard cards + quick-add field | Home | 2 |
| Review/confirm a captured entry | sheet | 3 |
| Capture inbox | push (Activity) | 3 |
| Transaction detail / new transaction | push / sheet | 3 |
| Category management | push (Settings) | 3 |
| Planned expense editor | push / sheet (Budget) | 3 |
| Tracking period + reconciliation report | push (Budget) | 4 |
| Debt detail, add debt, record payment, payoff plan & scenarios | push / sheet (Debts) | 5 |
| Goal detail / new goal | push / sheet (Insights) | 6 |
| Face ID lock, CSV export, delete all data | Settings | 7 |

---

## 7. Calculation conventions

- **Parsing amounts:** `AmountParser` reads digits directly into cents. It rejects `6.505`, `1,25,0` and negatives rather than guessing. A single comma followed by three digits is a thousands separator (`1,250`); followed by one or two digits it is a decimal comma (`85,40`).
- **Monthly interest on a debt card:** `balance × APR ÷ 12`, rounded half-up to the cent, using the promo rate through its expiry date. Always labelled an estimate.
- **Payoff projections (Phase 5).** These assumptions will be stated in the app:
  - Interest accrues monthly at the effective APR ÷ 12 on the balance carried into the month. Creditors that compound daily will differ slightly.
  - Payments are made once a month on the due day; interest is applied first.
  - The promo rate switches to the regular APR the month after it expires.
  - Balances do not grow from new purchases.
  - A minimum payment that doesn't cover the month's interest is flagged as "never pays off", not projected forever.
  - Results are labelled "estimate", never "payoff amount".
- **Safety rule (Phase 5):** extra payments are suggested only from cash flow left *after* fixed essentials and every minimum payment. If nothing is left, no extra payment is recommended.

---

## 8. Privacy and security

| Requirement | Approach | Phase |
|---|---|---|
| Local-first | One SQLite file in Application Support, under iOS Data Protection | 1 ✅ |
| No external transmission | No networking code, no analytics, no AI APIs; parsing is deterministic and on-device | 1 ✅ |
| Face ID lock (optional) | LocalAuthentication behind `appLockEnabled`; content hidden in the app switcher | 7 |
| CSV export | Generated on device and handed to the share sheet; the user chooses where it goes | 7 |
| Delete all data | Confirmed twice; the database file is closed and deleted, then recreated | 7 |
| Secure backups | Encrypted export file first, then iCloud (§9) | later |

---

## 9. Ready for iCloud sync later

- UUIDs generated on the device, so records created offline on two devices never collide.
- `updated_at` on every row, for last-writer-wins per record.
- `deleted_at` tombstones, so deletions propagate instead of coming back.
- Built-in categories share fixed ids across every install.
- Totals and projections are computed, never stored, so there is nothing to reconcile.

Likely path: an encrypted whole-database backup in iCloud Drive first, then record-level CloudKit sync if multi-device use is wanted.

---

## 10. Testing

`ClearCentsKit/Tests` (Swift Testing). Run them with ⌘U in Xcode or `swift test` in `ClearCentsKit/`:

- **Amount parsing:** 40+ accepted and rejected inputs, plus exact-cent cases where floating point would fail.
- **Money, rates and dates:** formatting, supported currencies, APR parsing, interest rounding, promo expiry, leap years, month clamping, DST, local day vs UTC day.
- **Migrations:** fresh schema, a reopen that changes nothing, full rollback of a failed migration, and refusal to open a newer schema.
- **Constraints:** every protective constraint is attacked with raw SQL. These expectations were also checked against SQLite outside Xcode while writing the schema.
- **Preferences, storage summary,** and the development seed loaded through the real schema, with every row read back and validated.

---

## 11. Phase status

| Phase | Scope | Status |
|---|---|---|
| 1 | Architecture, schema, models, migrations, navigation shell | ✅ Done (first compile happens in Xcode) |
| 2 | Design system, dashboard, reusable components | Next |
| 3 | Quick text entry, local parser, confirmation flow, lists, categories | |
| 4 | Capture inbox, 30-day tracking, reconciliation | |
| 5 | Debts, APR, avalanche and snowball, projections | |
| 6 | Goals, insights, Swift Charts, monthly summaries | |
| 7 | QA, edge cases, Face ID, export, delete-all, device testing | |
