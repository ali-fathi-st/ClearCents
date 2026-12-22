import Foundation

/// The database schema, one entry per migration.
///
/// Conventions (docs/ARCHITECTURE.md §4):
/// - STRICT tables: an INTEGER column can never hold 12.5 or '12'.
/// - Money is INTEGER cents. Rates are INTEGER parts per million.
/// - `*_at` columns are ISO 8601 UTC instants (`2026-11-14T17:02:11Z`);
///   `*_on` columns are `YYYY-MM-DD` local dates checked with `x IS date(x)`,
///   which rejects 2026-02-30 and 2026-2-3.
/// - Every table has id / created_at / updated_at / deleted_at. `deleted_at`
///   is a tombstone, so a future sync can propagate deletions.
/// - Booleans are INTEGER 0/1.
///
/// A shipped migration is immutable. Change the schema by adding a new
/// migration; never edit one that has shipped.
enum Schema {
    /// Migration identifiers, oldest first. GRDB records applied ones in `grdb_migrations`.
    static let migrationIdentifiers = ["v1_initial"]

    static let v1Initial = """
    -- ───────────────────────────── categories ─────────────────────────────
    CREATE TABLE categories (
      id                          TEXT PRIMARY KEY NOT NULL,
      kind                        TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
      name                        TEXT NOT NULL CHECK (length(trim(name)) > 0),
      system_key                  TEXT,
      icon                        TEXT,
      default_monthly_limit_cents INTEGER CHECK (
        default_monthly_limit_cents IS NULL
        OR (default_monthly_limit_cents >= 0 AND kind = 'expense')
      ),
      sort_order                  INTEGER NOT NULL DEFAULT 0,
      archived_at                 TEXT,
      created_at                  TEXT NOT NULL,
      updated_at                  TEXT NOT NULL,
      deleted_at                  TEXT
    ) STRICT;

    CREATE UNIQUE INDEX categories_system_key_unique
      ON categories (system_key) WHERE system_key IS NOT NULL;
    CREATE UNIQUE INDEX categories_name_unique
      ON categories (kind, lower(name)) WHERE deleted_at IS NULL;

    CREATE TRIGGER categories_kind_is_permanent
    BEFORE UPDATE OF kind ON categories
    WHEN NEW.kind IS NOT OLD.kind
    BEGIN
      SELECT RAISE(ABORT, 'A category cannot change between expense and income');
    END;

    -- ─────────────────────────── income_sources ───────────────────────────
    CREATE TABLE income_sources (
      id                     TEXT PRIMARY KEY NOT NULL,
      name                   TEXT NOT NULL CHECK (length(trim(name)) > 0),
      category_id            TEXT NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
      expected_amount_cents  INTEGER NOT NULL CHECK (expected_amount_cents > 0),
      schedule               TEXT NOT NULL CHECK (
        schedule IN ('weekly', 'biweekly', 'semimonthly', 'monthly', 'irregular')
      ),
      anchor_date            TEXT CHECK (anchor_date IS NULL OR anchor_date IS date(anchor_date)),
      semimonthly_first_day  INTEGER CHECK (semimonthly_first_day BETWEEN 1 AND 31),
      semimonthly_second_day INTEGER CHECK (semimonthly_second_day BETWEEN 1 AND 31),
      is_active              INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
      notes                  TEXT,
      created_at             TEXT NOT NULL,
      updated_at             TEXT NOT NULL,
      deleted_at             TEXT,
      CHECK ((semimonthly_first_day IS NULL) = (semimonthly_second_day IS NULL)),
      CHECK ((schedule = 'semimonthly') = (semimonthly_first_day IS NOT NULL)),
      CHECK (semimonthly_first_day IS NULL OR semimonthly_first_day < semimonthly_second_day),
      CHECK (schedule IN ('semimonthly', 'irregular') OR anchor_date IS NOT NULL)
    ) STRICT;

    CREATE TRIGGER income_sources_category_kind_insert
    BEFORE INSERT ON income_sources
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'income'
    BEGIN
      SELECT RAISE(ABORT, 'An income source needs an income category');
    END;

    CREATE TRIGGER income_sources_category_kind_update
    BEFORE UPDATE OF category_id ON income_sources
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'income'
    BEGIN
      SELECT RAISE(ABORT, 'An income source needs an income category');
    END;

    -- ──────────────────────────── transactions ────────────────────────────
    -- The official ledger. Rows exist only for money the user has confirmed.
    CREATE TABLE transactions (
      id               TEXT PRIMARY KEY NOT NULL,
      kind             TEXT NOT NULL CHECK (kind IN ('expense', 'income')),
      amount_cents     INTEGER NOT NULL CHECK (amount_cents > 0),
      description      TEXT NOT NULL CHECK (length(trim(description)) > 0),
      category_id      TEXT NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
      occurred_at      TEXT NOT NULL,
      occurred_on      TEXT NOT NULL CHECK (occurred_on IS date(occurred_on)),
      is_fixed         INTEGER NOT NULL DEFAULT 0 CHECK (is_fixed IN (0, 1)),
      income_source_id TEXT REFERENCES income_sources (id) ON DELETE SET NULL,
      notes            TEXT,
      created_at       TEXT NOT NULL,
      updated_at       TEXT NOT NULL,
      deleted_at       TEXT,
      CHECK (kind = 'income' OR income_source_id IS NULL),
      CHECK (kind = 'expense' OR is_fixed = 0)
    ) STRICT;

    CREATE INDEX transactions_by_day ON transactions (occurred_on) WHERE deleted_at IS NULL;
    CREATE INDEX transactions_by_kind_day ON transactions (kind, occurred_on) WHERE deleted_at IS NULL;
    CREATE INDEX transactions_by_category_day
      ON transactions (category_id, occurred_on) WHERE deleted_at IS NULL;

    CREATE TRIGGER transactions_category_kind_insert
    BEFORE INSERT ON transactions
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT NEW.kind
    BEGIN
      SELECT RAISE(ABORT, 'A transaction and its category must both be expense or both be income');
    END;

    CREATE TRIGGER transactions_category_kind_update
    BEFORE UPDATE OF kind, category_id ON transactions
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT NEW.kind
    BEGIN
      SELECT RAISE(ABORT, 'A transaction and its category must both be expense or both be income');
    END;

    -- ────────────────────────── captured_entries ──────────────────────────
    -- The capture inbox. Raw text plus the local parser's reading of it.
    -- Nothing here is spending until the user confirms it.
    CREATE TABLE captured_entries (
      id                          TEXT PRIMARY KEY NOT NULL,
      raw_text                    TEXT NOT NULL CHECK (length(raw_text) > 0),
      captured_at                 TEXT NOT NULL,
      captured_on                 TEXT NOT NULL CHECK (captured_on IS date(captured_on)),
      source                      TEXT NOT NULL DEFAULT 'quick_add' CHECK (
        source IN ('quick_add', 'inbox', 'import')
      ),
      status                      TEXT NOT NULL DEFAULT 'pending' CHECK (
        status IN ('pending', 'confirmed', 'discarded')
      ),
      parser_version              INTEGER NOT NULL DEFAULT 0 CHECK (parser_version >= 0),
      parsed_kind                 TEXT CHECK (parsed_kind IN ('expense', 'income')),
      parsed_amount_cents         INTEGER CHECK (parsed_amount_cents > 0),
      parsed_description          TEXT,
      parsed_occurred_on          TEXT CHECK (
        parsed_occurred_on IS NULL OR parsed_occurred_on IS date(parsed_occurred_on)
      ),
      suggested_category_id       TEXT REFERENCES categories (id) ON DELETE SET NULL,
      flags                       TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(flags)),
      duplicate_of_transaction_id TEXT REFERENCES transactions (id) ON DELETE SET NULL,
      duplicate_of_entry_id       TEXT REFERENCES captured_entries (id) ON DELETE SET NULL,
      transaction_id              TEXT REFERENCES transactions (id) ON DELETE RESTRICT,
      resolved_at                 TEXT,
      created_at                  TEXT NOT NULL,
      updated_at                  TEXT NOT NULL,
      deleted_at                  TEXT,
      CHECK ((status = 'confirmed') = (transaction_id IS NOT NULL)),
      CHECK ((status = 'pending') = (resolved_at IS NULL))
    ) STRICT;

    -- One capture becomes at most one transaction, and vice versa.
    CREATE UNIQUE INDEX captured_entries_transaction_unique
      ON captured_entries (transaction_id) WHERE transaction_id IS NOT NULL;
    CREATE INDEX captured_entries_by_status
      ON captured_entries (status, captured_at) WHERE deleted_at IS NULL;
    CREATE INDEX captured_entries_by_day ON captured_entries (captured_on) WHERE deleted_at IS NULL;

    CREATE TRIGGER captured_entries_raw_text_is_permanent
    BEFORE UPDATE OF raw_text ON captured_entries
    WHEN NEW.raw_text IS NOT OLD.raw_text
    BEGIN
      SELECT RAISE(ABORT, 'The original captured text cannot be changed');
    END;

    -- ────────────────────────── planned_expenses ──────────────────────────
    -- What the user expects to spend. A plan line is never money spent.
    CREATE TABLE planned_expenses (
      id                     TEXT PRIMARY KEY NOT NULL,
      name                   TEXT NOT NULL CHECK (length(trim(name)) > 0),
      category_id            TEXT NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
      expected_amount_cents  INTEGER NOT NULL CHECK (expected_amount_cents > 0),
      frequency              TEXT NOT NULL CHECK (
        frequency IN ('once', 'weekly', 'biweekly', 'semimonthly', 'monthly', 'quarterly', 'yearly')
      ),
      first_due_on           TEXT CHECK (first_due_on IS NULL OR first_due_on IS date(first_due_on)),
      semimonthly_second_day INTEGER CHECK (semimonthly_second_day BETWEEN 1 AND 31),
      is_fixed               INTEGER NOT NULL CHECK (is_fixed IN (0, 1)),
      is_active              INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
      ends_on                TEXT CHECK (ends_on IS NULL OR ends_on IS date(ends_on)),
      notes                  TEXT,
      created_at             TEXT NOT NULL,
      updated_at             TEXT NOT NULL,
      deleted_at             TEXT,
      CHECK (first_due_on IS NOT NULL OR (is_fixed = 0 AND frequency <> 'once')),
      CHECK ((frequency = 'semimonthly') = (semimonthly_second_day IS NOT NULL)),
      CHECK (ends_on IS NULL OR first_due_on IS NULL OR ends_on >= first_due_on)
    ) STRICT;

    CREATE TRIGGER planned_expenses_category_kind_insert
    BEFORE INSERT ON planned_expenses
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A planned expense needs an expense category');
    END;

    CREATE TRIGGER planned_expenses_category_kind_update
    BEFORE UPDATE OF category_id ON planned_expenses
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A planned expense needs an expense category');
    END;

    -- ───────────────────────── planned_occurrences ────────────────────────
    -- One dated instance of a fixed planned expense: the expected bill.
    -- Settled by linking to at most one confirmed transaction, which is what
    -- prevents a bill and its payment from being counted twice.
    CREATE TABLE planned_occurrences (
      id                    TEXT PRIMARY KEY NOT NULL,
      planned_expense_id    TEXT NOT NULL REFERENCES planned_expenses (id) ON DELETE CASCADE,
      due_on                TEXT NOT NULL CHECK (due_on IS date(due_on)),
      expected_amount_cents INTEGER NOT NULL CHECK (expected_amount_cents > 0),
      status                TEXT NOT NULL DEFAULT 'expected' CHECK (
        status IN ('expected', 'paid', 'skipped', 'missed')
      ),
      transaction_id        TEXT REFERENCES transactions (id) ON DELETE RESTRICT,
      resolved_at           TEXT,
      created_at            TEXT NOT NULL,
      updated_at            TEXT NOT NULL,
      deleted_at            TEXT,
      CHECK ((status = 'paid') = (transaction_id IS NOT NULL)),
      CHECK ((status = 'expected') = (resolved_at IS NULL))
    ) STRICT;

    CREATE UNIQUE INDEX planned_occurrences_due_unique
      ON planned_occurrences (planned_expense_id, due_on) WHERE deleted_at IS NULL;
    CREATE UNIQUE INDEX planned_occurrences_transaction_unique
      ON planned_occurrences (transaction_id) WHERE transaction_id IS NOT NULL;
    CREATE INDEX planned_occurrences_by_status_due
      ON planned_occurrences (status, due_on) WHERE deleted_at IS NULL;

    -- ───────────────────────── recurring_expenses ─────────────────────────
    -- A repeating pattern found in actual confirmed spending, or declared by
    -- the user. Unlinked to a plan line = recurring spending nobody planned.
    CREATE TABLE recurring_expenses (
      id                   TEXT PRIMARY KEY NOT NULL,
      name                 TEXT NOT NULL CHECK (length(trim(name)) > 0),
      match_key            TEXT NOT NULL CHECK (length(match_key) > 0),
      category_id          TEXT NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
      typical_amount_cents INTEGER NOT NULL CHECK (typical_amount_cents > 0),
      cadence              TEXT NOT NULL CHECK (
        cadence IN ('weekly', 'biweekly', 'semimonthly', 'monthly', 'quarterly', 'yearly')
      ),
      is_fixed             INTEGER NOT NULL DEFAULT 0 CHECK (is_fixed IN (0, 1)),
      origin               TEXT NOT NULL CHECK (origin IN ('detected', 'user')),
      status               TEXT NOT NULL CHECK (status IN ('suggested', 'confirmed', 'dismissed', 'ended')),
      first_seen_on        TEXT CHECK (first_seen_on IS NULL OR first_seen_on IS date(first_seen_on)),
      last_seen_on         TEXT CHECK (last_seen_on IS NULL OR last_seen_on IS date(last_seen_on)),
      next_expected_on     TEXT CHECK (next_expected_on IS NULL OR next_expected_on IS date(next_expected_on)),
      occurrence_count     INTEGER NOT NULL DEFAULT 0 CHECK (occurrence_count >= 0),
      planned_expense_id   TEXT REFERENCES planned_expenses (id) ON DELETE SET NULL,
      created_at           TEXT NOT NULL,
      updated_at           TEXT NOT NULL,
      deleted_at           TEXT
    ) STRICT;

    CREATE UNIQUE INDEX recurring_expenses_match_key_unique
      ON recurring_expenses (match_key) WHERE deleted_at IS NULL;

    CREATE TRIGGER recurring_expenses_category_kind_insert
    BEFORE INSERT ON recurring_expenses
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A recurring expense needs an expense category');
    END;

    CREATE TRIGGER recurring_expenses_category_kind_update
    BEFORE UPDATE OF category_id ON recurring_expenses
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A recurring expense needs an expense category');
    END;

    -- ─────────────────────────── monthly_budgets ──────────────────────────
    -- A spending limit for one category in one month. Overrides the
    -- category's standing default for that month only.
    CREATE TABLE monthly_budgets (
      id          TEXT PRIMARY KEY NOT NULL,
      month       TEXT NOT NULL CHECK (month || '-01' IS date(month || '-01')),
      category_id TEXT NOT NULL REFERENCES categories (id) ON DELETE CASCADE,
      limit_cents INTEGER NOT NULL CHECK (limit_cents >= 0),
      created_at  TEXT NOT NULL,
      updated_at  TEXT NOT NULL,
      deleted_at  TEXT
    ) STRICT;

    CREATE UNIQUE INDEX monthly_budgets_month_category_unique
      ON monthly_budgets (month, category_id) WHERE deleted_at IS NULL;

    CREATE TRIGGER monthly_budgets_category_kind_insert
    BEFORE INSERT ON monthly_budgets
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A budget limit needs an expense category');
    END;

    CREATE TRIGGER monthly_budgets_category_kind_update
    BEFORE UPDATE OF category_id ON monthly_budgets
    WHEN (SELECT kind FROM categories WHERE id = NEW.category_id) IS NOT 'expense'
    BEGIN
      SELECT RAISE(ABORT, 'A budget limit needs an expense category');
    END;

    -- ─────────────────────────── tracking_periods ─────────────────────────
    -- A 30-day tracking run. Entries belong to it by date, not by foreign key.
    CREATE TABLE tracking_periods (
      id            TEXT PRIMARY KEY NOT NULL,
      starts_on     TEXT NOT NULL CHECK (starts_on IS date(starts_on)),
      ends_on       TEXT NOT NULL CHECK (ends_on IS date(ends_on)),
      status        TEXT NOT NULL DEFAULT 'active' CHECK (
        status IN ('active', 'awaiting_reconciliation', 'reconciled', 'cancelled')
      ),
      reconciled_at TEXT,
      created_at    TEXT NOT NULL,
      updated_at    TEXT NOT NULL,
      deleted_at    TEXT,
      CHECK (ends_on > starts_on),
      CHECK ((status = 'reconciled') = (reconciled_at IS NOT NULL))
    ) STRICT;

    -- Only one period can be running or awaiting review at a time.
    CREATE UNIQUE INDEX tracking_periods_one_open
      ON tracking_periods ((status IN ('active', 'awaiting_reconciliation')))
      WHERE status IN ('active', 'awaiting_reconciliation') AND deleted_at IS NULL;

    -- ───────────────────────── tracking_plan_items ────────────────────────
    -- The plan as it stood when a tracking period began. Reconciliation
    -- compares against this frozen copy.
    CREATE TABLE tracking_plan_items (
      id                   TEXT PRIMARY KEY NOT NULL,
      tracking_period_id   TEXT NOT NULL REFERENCES tracking_periods (id) ON DELETE CASCADE,
      planned_expense_id   TEXT REFERENCES planned_expenses (id) ON DELETE SET NULL,
      name                 TEXT NOT NULL CHECK (length(trim(name)) > 0),
      category_id          TEXT NOT NULL REFERENCES categories (id) ON DELETE RESTRICT,
      expected_total_cents INTEGER NOT NULL CHECK (expected_total_cents >= 0),
      expected_occurrences INTEGER NOT NULL CHECK (expected_occurrences >= 0),
      is_fixed             INTEGER NOT NULL CHECK (is_fixed IN (0, 1)),
      created_at           TEXT NOT NULL,
      updated_at           TEXT NOT NULL,
      deleted_at           TEXT
    ) STRICT;

    CREATE INDEX tracking_plan_items_by_period
      ON tracking_plan_items (tracking_period_id) WHERE deleted_at IS NULL;

    -- ──────────────────────────────── debts ───────────────────────────────
    CREATE TABLE debts (
      id                     TEXT PRIMARY KEY NOT NULL,
      name                   TEXT NOT NULL CHECK (length(trim(name)) > 0),
      type                   TEXT NOT NULL CHECK (type IN (
        'credit_card', 'personal_loan', 'student_loan', 'line_of_credit',
        'vehicle_loan', 'mortgage', 'other'
      )),
      creditor_name          TEXT,
      balance_cents          INTEGER NOT NULL CHECK (balance_cents >= 0),
      starting_balance_cents INTEGER NOT NULL CHECK (starting_balance_cents >= 0),
      apr_ppm                INTEGER NOT NULL CHECK (apr_ppm BETWEEN 0 AND 10000000),
      minimum_payment_cents  INTEGER NOT NULL CHECK (minimum_payment_cents >= 0),
      due_day                INTEGER NOT NULL CHECK (due_day BETWEEN 1 AND 31),
      promo_apr_ppm          INTEGER CHECK (promo_apr_ppm BETWEEN 0 AND 10000000),
      promo_expires_on       TEXT CHECK (
        promo_expires_on IS NULL OR promo_expires_on IS date(promo_expires_on)
      ),
      notes                  TEXT,
      status                 TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'paid_off', 'closed')),
      paid_off_on            TEXT CHECK (paid_off_on IS NULL OR paid_off_on IS date(paid_off_on)),
      created_at             TEXT NOT NULL,
      updated_at             TEXT NOT NULL,
      deleted_at             TEXT,
      CHECK ((promo_apr_ppm IS NULL) = (promo_expires_on IS NULL)),
      CHECK (status <> 'paid_off' OR balance_cents = 0)
    ) STRICT;

    -- ──────────────────────────── debt_payments ───────────────────────────
    CREATE TABLE debt_payments (
      id             TEXT PRIMARY KEY NOT NULL,
      debt_id        TEXT NOT NULL REFERENCES debts (id) ON DELETE CASCADE,
      amount_cents   INTEGER NOT NULL CHECK (amount_cents > 0),
      paid_on        TEXT NOT NULL CHECK (paid_on IS date(paid_on)),
      transaction_id TEXT REFERENCES transactions (id) ON DELETE SET NULL,
      note           TEXT,
      created_at     TEXT NOT NULL,
      updated_at     TEXT NOT NULL,
      deleted_at     TEXT
    ) STRICT;

    -- One expense transaction backs at most one debt payment.
    CREATE UNIQUE INDEX debt_payments_transaction_unique
      ON debt_payments (transaction_id) WHERE transaction_id IS NOT NULL;
    CREATE INDEX debt_payments_by_debt_day ON debt_payments (debt_id, paid_on) WHERE deleted_at IS NULL;

    -- ─────────────────────── debt_balance_snapshots ───────────────────────
    -- Balance history: written when a debt is added, on each payment, and
    -- when the user corrects the balance to match a statement.
    CREATE TABLE debt_balance_snapshots (
      id              TEXT PRIMARY KEY NOT NULL,
      debt_id         TEXT NOT NULL REFERENCES debts (id) ON DELETE CASCADE,
      balance_cents   INTEGER NOT NULL CHECK (balance_cents >= 0),
      recorded_on     TEXT NOT NULL CHECK (recorded_on IS date(recorded_on)),
      source          TEXT NOT NULL CHECK (source IN ('initial', 'manual', 'payment')),
      debt_payment_id TEXT REFERENCES debt_payments (id) ON DELETE SET NULL,
      created_at      TEXT NOT NULL,
      updated_at      TEXT NOT NULL,
      deleted_at      TEXT
    ) STRICT;

    CREATE INDEX debt_balance_snapshots_by_debt_day
      ON debt_balance_snapshots (debt_id, recorded_on) WHERE deleted_at IS NULL;

    -- ──────────────────────────────── goals ───────────────────────────────
    CREATE TABLE goals (
      id                         TEXT PRIMARY KEY NOT NULL,
      name                       TEXT NOT NULL CHECK (length(trim(name)) > 0),
      type                       TEXT NOT NULL CHECK (type IN (
        'pay_off_debt', 'debt_free', 'emergency_fund', 'savings', 'reduce_spending', 'custom'
      )),
      target_amount_cents        INTEGER NOT NULL CHECK (target_amount_cents > 0),
      current_amount_cents       INTEGER NOT NULL DEFAULT 0 CHECK (current_amount_cents >= 0),
      baseline_amount_cents      INTEGER CHECK (baseline_amount_cents >= 0),
      deadline                   TEXT CHECK (deadline IS NULL OR deadline IS date(deadline)),
      monthly_contribution_cents INTEGER NOT NULL DEFAULT 0 CHECK (monthly_contribution_cents >= 0),
      debt_id                    TEXT REFERENCES debts (id) ON DELETE SET NULL,
      category_id                TEXT REFERENCES categories (id) ON DELETE SET NULL,
      origin                     TEXT NOT NULL DEFAULT 'user' CHECK (origin IN ('user', 'suggested')),
      status                     TEXT NOT NULL DEFAULT 'active' CHECK (
        status IN ('active', 'achieved', 'paused', 'archived')
      ),
      achieved_on                TEXT CHECK (achieved_on IS NULL OR achieved_on IS date(achieved_on)),
      notes                      TEXT,
      created_at                 TEXT NOT NULL,
      updated_at                 TEXT NOT NULL,
      deleted_at                 TEXT,
      CHECK (debt_id IS NULL OR type = 'pay_off_debt')
    ) STRICT;

    -- ─────────────────────────── user_preferences ─────────────────────────
    -- One setting per row; value is JSON. Unknown keys are left untouched.
    CREATE TABLE user_preferences (
      key        TEXT PRIMARY KEY NOT NULL,
      value      TEXT NOT NULL CHECK (json_valid(value)),
      updated_at TEXT NOT NULL
    ) STRICT, WITHOUT ROWID;

    -- ─────────────────── reference data: built-in categories ──────────────
    INSERT INTO categories (id, kind, name, system_key, icon, sort_order, created_at, updated_at)
    SELECT c.id, c.kind, c.name, c.system_key, c.icon, c.sort_order, t.now, t.now
    FROM (
      SELECT 'cat-expense-housing' AS id, 'expense' AS kind, 'Housing' AS name,
             'housing' AS system_key, 'house.fill' AS icon, 10 AS sort_order
      UNION ALL SELECT 'cat-expense-utilities',      'expense', 'Utilities',      'utilities',      'bolt.fill',                        20
      UNION ALL SELECT 'cat-expense-groceries',      'expense', 'Groceries',      'groceries',      'cart.fill',                        30
      UNION ALL SELECT 'cat-expense-transportation', 'expense', 'Transportation', 'transportation', 'bus.fill',                         40
      UNION ALL SELECT 'cat-expense-fuel',           'expense', 'Fuel',           'fuel',           'fuelpump.fill',                    50
      UNION ALL SELECT 'cat-expense-restaurants',    'expense', 'Restaurants',    'restaurants',    'fork.knife',                       60
      UNION ALL SELECT 'cat-expense-shopping',       'expense', 'Shopping',       'shopping',       'bag.fill',                         70
      UNION ALL SELECT 'cat-expense-entertainment',  'expense', 'Entertainment',  'entertainment',  'ticket.fill',                      80
      UNION ALL SELECT 'cat-expense-subscriptions',  'expense', 'Subscriptions',  'subscriptions',  'arrow.triangle.2.circlepath',      90
      UNION ALL SELECT 'cat-expense-insurance',      'expense', 'Insurance',      'insurance',      'shield.fill',                     100
      UNION ALL SELECT 'cat-expense-healthcare',     'expense', 'Healthcare',     'healthcare',     'cross.case.fill',                 110
      UNION ALL SELECT 'cat-expense-personal-care',  'expense', 'Personal care',  'personal_care',  'sparkles',                        120
      UNION ALL SELECT 'cat-expense-education',      'expense', 'Education',      'education',      'graduationcap.fill',              130
      UNION ALL SELECT 'cat-expense-travel',         'expense', 'Travel',         'travel',         'airplane',                        140
      UNION ALL SELECT 'cat-expense-debt-payments',  'expense', 'Debt payments',  'debt_payments',  'creditcard.fill',                 150
      UNION ALL SELECT 'cat-expense-other',          'expense', 'Other',          'other',          'ellipsis.circle.fill',            160
      UNION ALL SELECT 'cat-income-employment',      'income',  'Employment income', 'employment',  'briefcase.fill',                   10
      UNION ALL SELECT 'cat-income-overtime',        'income',  'Overtime',          'overtime',    'clock.fill',                       20
      UNION ALL SELECT 'cat-income-side-income',     'income',  'Side income',       'side_income', 'hammer.fill',                      30
      UNION ALL SELECT 'cat-income-freelance',       'income',  'Freelance income',  'freelance',   'laptopcomputer',                   40
      UNION ALL SELECT 'cat-income-investment',      'income',  'Investment income', 'investment',  'chart.line.uptrend.xyaxis',        50
      UNION ALL SELECT 'cat-income-other-income',    'income',  'Other income',      'other_income','ellipsis.circle.fill',             60
    ) AS c
    CROSS JOIN (SELECT strftime('%Y-%m-%dT%H:%M:%SZ', 'now') AS now) AS t;
    """
}
