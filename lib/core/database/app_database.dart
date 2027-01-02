import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'database_tables.dart';
import 'database_tables_v6.dart';
import 'database_tables_v7.dart';
import 'database_tables_v8.dart';
import 'database_tables_v11.dart';
import 'database_tables_v12.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    FinancialProfiles,
    Categories,
    SubCategories,
    CostItems,
    ApplicationSettings,
    MonthlyBudgets,
    CategoryBudgets,
    Accounts,
    FinancialTransactions,
    TransactionAuditLogs,
    RecurringRules,
    SavingsGoals,
    Debts,
    DebtPayments,
    Tags,
    TransactionTags,
    TransactionAttachments,
    ExchangeRates,
    Loans,
    LoanPayments,
    CreditCards,
    CreditCardBills,
    CreditCardPayments,
    FixedDeposits,
    FixedDepositTerms,
    DpsAccounts,
    DpsPayments,
    FlowPurposes,
    FlowTrackers,
    FlowEntries,
    PaySheets,
    PayHeads,
    PayEntries,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// In-memory database for tests.
  AppDatabase.memory() : super(NativeDatabase.memory());

  static const int currentSchemaVersion = 12;

  @override
  int get schemaVersion => currentSchemaVersion;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createIndexes();
      await _createV2Indexes();
      await _createV4Indexes();
      await _createV5Indexes();
      await _createV6Indexes();
      await _createV7Indexes();
      await _createV8Indexes();
      await _createV11Indexes();
      await _createV12Indexes();
    },
    onUpgrade: (m, from, to) async {
      // Stepwise migrations. Never rewrite earlier steps.
      if (from < 2) {
        await m.createTable(monthlyBudgets);
        await m.createTable(categoryBudgets);
        await m.createTable(accounts);
        await m.createTable(financialTransactions);
        await m.createTable(transactionAuditLogs);
        await _createV2Indexes();
      }
      // from < 2 already created the v2 tables from the current definitions
      // (which include the v3 shape), so v3 only applies to real v2 databases.
      if (from >= 2 && from < 3) {
        // Widen the accounts.type CHECK (rebuilds the table, keeps rows/ids).
        await m.alterTable(TableMigration(accounts));
        await m.addColumn(financialTransactions, financialTransactions.paidBy);
        await m.addColumn(financialTransactions, financialTransactions.forWhom);
        // Rebuilding a table drops its indexes; recreate them.
        await _createV2Indexes();
      }
      if (from < 4) {
        await m.createTable(recurringRules);
        await m.createTable(savingsGoals);
        await m.createTable(debts);
        await m.createTable(debtPayments);
        await m.createTable(tags);
        await m.createTable(transactionTags);
        await m.createTable(transactionAttachments);
        await m.addColumn(costItems, costItems.isFavorite);
        // Databases upgraded from v1 got category_budgets (already including
        // the column) from the v2 step above.
        if (from >= 2) {
          await m.addColumn(categoryBudgets, categoryBudgets.rolloverEnabled);
        }
        await _createV4Indexes();
      }
      if (from < 5) {
        await m.createTable(exchangeRates);
        // Databases created before v2 get the (already extended) table from
        // the v2 step above, so only add columns for real v2+ databases.
        if (from >= 2) {
          await m.addColumn(
            financialTransactions,
            financialTransactions.originalAmountMinor,
          );
          await m.addColumn(
            financialTransactions,
            financialTransactions.originalCurrency,
          );
          await m.addColumn(
            financialTransactions,
            financialTransactions.rateMicro,
          );
        }
        await _createV5Indexes();
      }
      if (from < 6) {
        await m.createTable(loans);
        await m.createTable(loanPayments);
        await m.createTable(creditCards);
        await m.createTable(creditCardBills);
        await m.createTable(creditCardPayments);
        await _createV6Indexes();
      }
      if (from < 7) {
        // Loans created by the v6 step above already have the v7 columns.
        if (from >= 6) {
          await m.addColumn(loans, loans.closingType);
          await m.addColumn(loans, loans.closedDate);
          await m.addColumn(loans, loans.closingRemarks);
          await m.addColumn(loans, loans.closingPaidMinor);
          await m.addColumn(loans, loans.parentLoanId);
        }
        await m.createTable(fixedDeposits);
        await m.createTable(fixedDepositTerms);
        await _createV7Indexes();
      }
      if (from < 8) {
        await m.createTable(dpsAccounts);
        await m.createTable(dpsPayments);
        await _createV8Indexes();
      }
      // v9 was an unreleased test build (a month start day, since dropped).
      // Its unused column may remain in such a database.
      if (from < 10) {
        await m.addColumn(
          financialProfiles,
          financialProfiles.currentBudgetMonth,
        );
        // Databases from before v2 got the column with the new table above.
        if (from >= 2) {
          await m.addColumn(
            financialTransactions,
            financialTransactions.budgetMonth,
          );
        }
      }
      if (from < 11) {
        await m.createTable(flowPurposes);
        await m.createTable(flowTrackers);
        await m.createTable(flowEntries);
        await _createV11Indexes();
      }
      if (from < 12) {
        await m.createTable(paySheets);
        await m.createTable(payHeads);
        await m.createTable(payEntries);
        await _createV12Indexes();
        if (from >= 11) await copyLegacyTracker();
      }
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Case-insensitive uniqueness rules (names are unique per parent).
  Future<void> _createIndexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX uq_profiles_name ON financial_profiles (name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX uq_categories_profile_name ON categories (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX uq_sub_categories_cat_name ON sub_categories (profile_id, category_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX uq_cost_items_sub_name ON cost_items (profile_id, sub_category_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE INDEX idx_sub_categories_category ON sub_categories (profile_id, category_id)',
    );
    await customStatement(
      'CREATE INDEX idx_cost_items_sub ON cost_items (profile_id, sub_category_id)',
    );
  }

  /// v4 indexes (recurring, goals, debts, tags, attachments).
  Future<void> _createV4Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_tags_profile_name ON tags (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_goals_profile_name ON savings_goals (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_recurring_due ON recurring_rules (profile_id, is_active, next_due_date)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_debt_payments_debt ON debt_payments (profile_id, debt_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_txn_tags_tag ON transaction_tags (profile_id, tag_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_attachments_txn ON transaction_attachments (profile_id, transaction_id)',
    );
  }

  /// v6 indexes (loans, credit cards).
  Future<void> _createV6Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_loan_payments_loan ON loan_payments (profile_id, loan_id)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_cards_profile_name ON credit_cards (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_card_bills_month ON credit_card_bills (profile_id, card_id, bill_month) WHERE is_active = 1',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_card_bills_card ON credit_card_bills (profile_id, card_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_card_payments_bill ON credit_card_payments (profile_id, bill_id)',
    );
  }

  /// v12 indexes (earnings and deductions).
  Future<void> _createV12Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_pay_sheet_name ON pay_sheets (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_pay_head_name ON pay_heads (profile_id, is_deduction, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_pay_entries_date ON pay_entries (profile_id, is_deleted, entry_date)',
    );
  }

  /// Copies the v11 salary tracker into pay sheets: each tracked income becomes
  /// a sheet with one earning, and each of its lines a deduction on it. The old rows and
  /// their transactions are left as they are. Only for an empty v12 ledger
  /// (upgrade, or restore of an older backup).
  Future<void> copyLegacyTracker() async {
    const incomeHead =
        "substr(COALESCE(NULLIF(trim(t.income_source), ''), 'Salary'), 1, 40)";
    const sheetName =
        "substr(COALESCE(NULLIF(trim(t.title), ''), $incomeHead), 1, 48) || ' ' || t.txn_date";
    const incomes = '''
FROM flow_trackers f
JOIN financial_transactions t
  ON t.id = f.income_transaction_id AND t.profile_id = f.profile_id
WHERE f.is_active = 1 AND t.is_deleted = 0''';
    const lines = '''
FROM flow_entries e
JOIN flow_trackers f ON f.id = e.tracker_id AND f.profile_id = e.profile_id
JOIN financial_transactions t
  ON t.id = f.income_transaction_id AND t.profile_id = f.profile_id
JOIN flow_purposes p ON p.id = e.purpose_id AND p.profile_id = e.profile_id
LEFT JOIN financial_transactions x
  ON x.id = e.transaction_id AND x.profile_id = e.profile_id
WHERE f.is_active = 1 AND t.is_deleted = 0
  AND e.is_deleted = 0 AND COALESCE(x.is_deleted, 0) = 0''';
    const now = "CAST(strftime('%s', 'now') AS INTEGER)";
    String withJoins(String from, String joins) =>
        from.replaceFirst('WHERE', '$joins WHERE');
    String sheetJoin(String owner) =>
        'JOIN pay_sheets s ON s.profile_id = $owner.profile_id '
        'AND s.name = $sheetName COLLATE NOCASE';
    await customStatement(
      'INSERT OR IGNORE INTO pay_sheets (profile_id, name, created_at) '
      'SELECT f.profile_id, $sheetName, $now $incomes',
    );
    await customStatement(
      'INSERT OR IGNORE INTO pay_heads (profile_id, name, is_deduction, created_at) '
      'SELECT f.profile_id, $incomeHead, 0, $now $incomes',
    );
    await customStatement(
      'INSERT OR IGNORE INTO pay_heads (profile_id, name, is_deduction, created_at) '
      'SELECT e.profile_id, p.name, 1, $now $lines',
    );
    await customStatement(
      'INSERT INTO pay_entries (profile_id, sheet_id, head_id, amount_minor, entry_date, party, created_at) '
      'SELECT f.profile_id, s.id, h.id, t.amount_minor, t.txn_date, t.title, $now '
      '${withJoins(incomes, '${sheetJoin('f')} JOIN pay_heads h ON h.profile_id = f.profile_id AND h.is_deduction = 0 AND h.name = $incomeHead COLLATE NOCASE')}',
    );
    await customStatement(
      'INSERT INTO pay_entries (profile_id, sheet_id, head_id, amount_minor, entry_date, note, created_at) '
      'SELECT e.profile_id, s.id, h.id, COALESCE(x.amount_minor, e.amount_minor), '
      'COALESCE(x.txn_date, e.entry_date), '
      'CASE WHEN e.transaction_id IS NULL THEN e.note ELSE x.remarks END, $now '
      '${withJoins(lines, '${sheetJoin('e')} JOIN pay_heads h ON h.profile_id = e.profile_id AND h.is_deduction = 1 AND h.name = p.name COLLATE NOCASE')}',
    );
  }

  /// v11 indexes (salary tracker).
  Future<void> _createV11Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_flow_purpose_name ON flow_purposes (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_flow_entries_tracker ON flow_entries (profile_id, tracker_id)',
    );
  }

  /// v8 indexes (DPS).
  Future<void> _createV8Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_dps_account_number ON dps_accounts (profile_id, account_number COLLATE NOCASE) WHERE account_number IS NOT NULL',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_dps_payments_account ON dps_payments (profile_id, dps_id)',
    );
  }

  /// v7 indexes (fixed deposits).
  Future<void> _createV7Indexes() async {
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_fd_terms_deposit ON fixed_deposit_terms (profile_id, deposit_id)',
    );
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_fd_terms_instrument ON fixed_deposit_terms (profile_id, instrument_number COLLATE NOCASE)',
    );
  }

  /// v5 indexes (exchange rates).
  Future<void> _createV5Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_rates_profile_code ON exchange_rates (profile_id, currency_code)',
    );
  }

  /// v2 indexes (accounts, transactions, audit).
  Future<void> _createV2Indexes() async {
    await customStatement(
      'CREATE UNIQUE INDEX IF NOT EXISTS uq_accounts_profile_name ON accounts (profile_id, name COLLATE NOCASE)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_txn_profile_date ON financial_transactions (profile_id, is_deleted, txn_date, id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_txn_account ON financial_transactions (profile_id, account_id, txn_date)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_txn_to_account ON financial_transactions (profile_id, to_account_id)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_txn_category ON financial_transactions (profile_id, category_id, txn_date)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS idx_audit_txn ON transaction_audit_logs (profile_id, transaction_id, id)',
    );
  }
}

/// Opens the app database in application-private storage.
Future<AppDatabase> openAppDatabase() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, 'mybudget.sqlite'));
  return AppDatabase(
    NativeDatabase.createInBackground(
      file,
      // The auto-backup isolate opens its own connection: wait for a lock
      // to clear instead of failing with "database is locked".
      setup: (raw) => raw.execute('PRAGMA busy_timeout = 5000'),
    ),
  );
}
