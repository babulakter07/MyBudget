import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/core/errors/app_exception.dart';
import 'package:my_budget/core/utils/budget_month.dart';
import 'package:my_budget/features/backup/data/backup_service.dart';
import 'package:my_budget/features/budgets/data/budget_repository.dart';
import 'package:my_budget/features/dashboard/data/dashboard_repository.dart';
import 'package:my_budget/features/dashboard/domain/dashboard_calculations.dart';
import 'package:my_budget/features/insights/data/insights_repository.dart';
import 'package:my_budget/features/ledger/data/ledger_repository.dart';
import 'package:my_budget/features/profiles/data/profile_repository.dart';
import 'package:my_budget/features/reports/data/reports_repository.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';
import 'package:my_budget/features/transactions/domain/transaction_models.dart';
import 'package:my_budget/features/wallets/data/wallet_repository.dart';

import 'reports_helpers.dart';

void main() {
  group('default budget month', () {
    String resolve(int y, int m, int d, String? current) =>
        BudgetMonth.resolve(DateTime(y, m, d), current);

    test('without a setting it is the month of the date', () {
      expect(resolve(2026, 11, 28, null), '2026-11');
    });

    test('the setting moves the month just before it forward', () {
      expect(resolve(2026, 11, 28, '2026-12'), '2026-12');
      expect(resolve(2026, 12, 5, '2026-12'), '2026-12');
      expect(resolve(2026, 12, 28, '2027-01'), '2027-01');
    });

    test('a forgotten or distant setting is ignored', () {
      expect(resolve(2027, 1, 3, '2026-12'), '2027-01');
      expect(resolve(2026, 10, 30, '2026-12'), '2026-10');
      expect(resolve(2026, 11, 28, 'bad'), '2026-11');
    });
  });

  group('budget month across the app', () {
    late AppDatabase db;
    late TransactionRepository txns;
    late int p, account, food;

    Future<TransactionView> spend(String date, int amount, {String? month}) =>
        txns.createExpense(
          profileId: p,
          accountId: account,
          categoryId: food,
          amountMinor: amount,
          date: date,
          budgetMonth: month,
        );

    setUp(() async {
      db = AppDatabase.memory();
      txns = TransactionRepository(db);
      p = await addProfile(db, 'Home');
      account = await addAccount(db, p, 'Cash', opening: 1000000);
      food = await addCategory(db, p, 'Food');
      await addBudget(db, p, 2026, 12, 10000);
    });

    tearDown(() => db.close());

    /// November: 100. December: 200 and 400 paid in November, 800 in December.
    Future<void> seed() async {
      await spend('2026-11-10', 100);
      await ProfileRepository(db).setCurrentBudgetMonth(p, '2026-12');
      await spend('2026-11-25', 200);
      await spend('2026-11-28', 400);
      await spend('2026-12-03', 800);
      await txns.createIncome(
        profileId: p,
        accountId: account,
        incomeSource: 'Salary',
        amountMinor: 90000,
        date: '2026-11-25',
      );
    }

    test('new entries take the default or the chosen month', () async {
      expect((await spend('2026-11-28', 1)).budgetMonthKey, '2026-11');
      await ProfileRepository(db).setCurrentBudgetMonth(p, '2026-12');
      final moved = await spend('2026-11-28', 1);
      expect(moved.budgetMonth, '2026-12');
      expect(moved.date, '2026-11-28');
      expect(
        (await spend('2026-11-28', 1, month: '2026-11')).budgetMonthKey,
        '2026-11',
      );
    });

    test('changing the setting never moves saved entries', () async {
      await seed();
      await ProfileRepository(db).setCurrentBudgetMonth(p, null);
      final dec = await BudgetRepository(db).loadMonth(p, 2026, 12);
      expect(dec.summary.expenseMinor, 1400);
    });

    test('an edit keeps a moved month and follows an unmoved one', () async {
      Future<String> edit(
        TransactionView t,
        String date, {
        String? month,
      }) async => (await txns.updateExpense(
        profileId: p,
        id: t.id,
        accountId: account,
        categoryId: food,
        amountMinor: t.amountMinor,
        date: date,
        budgetMonth: month,
      )).budgetMonthKey;

      final plain = await spend('2026-11-10', 1);
      expect(await edit(plain, '2026-10-10'), '2026-10');

      final moved = await spend('2026-11-28', 1, month: '2026-12');
      expect(await edit(moved, '2026-11-27'), '2026-12');
      expect(await edit(moved, '2026-11-27', month: '2026-11'), '2026-11');
    });

    test('rejects a malformed or far-away budget month', () async {
      for (final bad in ['2026-13', 'December', '2030-01']) {
        await expectLater(
          spend('2026-11-28', 1, month: bad),
          throwsA(isA<ValidationException>()),
        );
      }
      await expectLater(
        ProfileRepository(db).setCurrentBudgetMonth(p, '2026-1'),
        throwsA(isA<ValidationException>()),
      );
    });

    test('transfers have no budget month', () async {
      final savings = await addAccount(db, p, 'Savings');
      final t = await txns.createTransfer(
        profileId: p,
        fromAccountId: account,
        toAccountId: savings,
        amountMinor: 5,
        date: '2026-11-28',
      );
      expect(t.budgetMonth, isNull);
    });

    test('rows saved before budget months count in their own month', () async {
      await addExpense(
        db,
        p,
        account: account,
        category: food,
        amount: 70,
        date: '2026-12-09',
      );
      final dec = await BudgetRepository(db).loadMonth(p, 2026, 12);
      expect(dec.summary.expenseMinor, 70);
    });

    test('budget, dashboard, ledger, insights and report agree', () async {
      await seed();
      final budget = await BudgetRepository(db).loadMonth(p, 2026, 12);
      expect(budget.summary.expenseMinor, 1400);

      final dash = DashboardRepository(db);
      final overview = await dash.watchMonthOverview(p, 2026, 12).first;
      expect(overview.expenseMinor, 1400);
      expect(overview.incomeMinor, 90000);
      final days = await dash.watchDailyExpenses(p, 2026, 12).first;
      expect(days.map((d) => d.date), [
        '2026-11-25',
        '2026-11-28',
        '2026-12-03',
      ]);
      expect(
        (await dash.watchCategoryTotals(p, 2026, 12).first).single.amountMinor,
        1400,
      );

      final ledger = await LedgerRepository(db)
          .watchBudgetLedger(profileId: p, year: 2026, month: 12)
          .first;
      expect(ledger.totalExpenseMinor, 1400);
      expect(ledger.remainingMinor, 8600);
      expect(ledger.rows.first.date, '2026-11-25');

      final report = await ReportsRepository(db).monthly(p, 2026, 12);
      expect(report.expenseMinor, 1400);
      expect(report.incomeMinor, 90000);
      expect(report.transactions, hasLength(4));
      // The daily series stretches back to the early spending.
      expect(report.daily.first.date, '2026-11-25');
      expect(report.daily.last.date, '2026-12-31');
      expect(
        report.daily.fold<int>(0, (s, d) => s + d.amountMinor),
        report.expenseMinor,
      );

      final insights = await InsightsRepository(db)
          .compute(p, 2026, 12, now: DateTime(2026, 11, 28));
      expect(insights.isCurrentMonth, isTrue);
      expect(insights.comparison.currentMinor, 1400);
      expect(insights.comparison.previousMinor, 100);
      // 25..28 November so far; the span runs on to 31 December.
      expect(insights.forecast!.spentSoFarMinor, 600);
      expect(insights.forecast!.daysElapsed, 4);
      expect(insights.forecast!.daysRemaining, 33);
    });

    test('account balances and wallets follow the date', () async {
      await seed();
      final repo = ReportsRepository(db);
      final nov = await repo.monthly(p, 2026, 11);
      expect(nov.expenseMinor, 100);
      expect(nov.incomeMinor, 0);
      expect(nov.accounts.single.expenseMinor, 700);
      expect(nov.accounts.single.incomeMinor, 90000);
      final dec = await repo.monthly(p, 2026, 12);
      expect(dec.accounts.single.expenseMinor, 800);
      expect(
        dec.accounts.single.openingMinor,
        nov.accounts.single.closingMinor,
      );

      final wallet =
          (await WalletRepository(db)
                  .watchOverview(p, now: DateTime(2026, 11, 28))
                  .first)
              .groups
              .single
              .items
              .single;
      expect(wallet.monthOutMinor, 700);

      final range = await repo.range(p, '2026-11-01', '2026-11-30');
      expect(range.expenseMinor, 700);
    });

    test('yearly views group by budget month across the new year', () async {
      await seed();
      await spend('2026-12-28', 5000, month: '2027-01');
      final y2026 = await ReportsRepository(db).yearly(p, 2026);
      expect(y2026.months[10].expenseMinor, 100);
      expect(y2026.months[11].expenseMinor, 1400);
      expect(y2026.months[11].incomeMinor, 90000);
      expect(y2026.expenseMinor, 1500);
      final y2027 = await ReportsRepository(db).yearly(p, 2027);
      expect(y2027.months[0].expenseMinor, 5000);

      final totals = await DashboardRepository(db)
          .watchYearlyTotals(p, 2026)
          .first;
      expect(totals.expenseByMonth[10], 100);
      expect(totals.expenseByMonth[11], 1400);
      expect(totals.incomeByMonth[11], 90000);
    });

    test('carry-over follows budget months', () async {
      await seed();
      await addBudget(db, p, 2026, 11, 10000);
      final repo = BudgetRepository(db);
      for (final month in [11, 12]) {
        await repo.setCategoryAllocation(
          profileId: p,
          year: 2026,
          month: month,
          categoryId: food,
          amountMinor: 1000,
        );
        final row = (await repo.loadMonth(p, 2026, month)).categories.single;
        await repo.setRolloverEnabled(
          profileId: p,
          categoryBudgetId: row.categoryBudgetId,
          enabled: true,
        );
      }
      final dec = await repo.loadMonth(p, 2026, 12);
      expect(dec.categories.single.carriedOverMinor, 900);
    });

    test('daily average counts from the earliest spending', () {
      expect(
        DashboardCalculations.daysForAverage(
          2026,
          12,
          DateTime(2026, 11, 28),
          firstDate: '2026-11-25',
          lastDate: '2026-11-28',
        ),
        4,
      );
      // Once December is over: 25 November to 31 December.
      expect(
        DashboardCalculations.daysForAverage(
          2026,
          12,
          DateTime(2027, 1, 5),
          firstDate: '2026-11-25',
        ),
        37,
      );
      expect(
        DashboardCalculations.daysForAverage(2026, 11, DateTime(2026, 11, 28)),
        28,
      );
      expect(
        DashboardCalculations.daysForAverage(2026, 10, DateTime(2026, 11, 28)),
        31,
      );
    });

    test('backup keeps budget months and the setting', () async {
      await seed();
      final dir = Directory.systemTemp.createTempSync('mb_month');
      addTearDown(() => dir.deleteSync(recursive: true));
      final service = BackupService(db, backupsDirectory: dir);
      final text = await service.exportJson();
      await ProfileRepository(db).setCurrentBudgetMonth(p, null);
      await service.restore(text);
      expect(
        (await ProfileRepository(db).getById(p))!.currentBudgetMonth,
        '2026-12',
      );
      expect(
        (await BudgetRepository(
          db,
        ).loadMonth(p, 2026, 12)).summary.expenseMinor,
        1400,
      );

      final bad = jsonDecode(text) as Map<String, dynamic>;
      (((bad['tables'] as Map)['financial_transactions'] as List).first
              as Map)['budget_month'] =
          '2026-99';
      expect(service.validate(jsonEncode(bad)).isValid, isFalse);

      // A file from before budget months restores onto the date's month.
      final old = jsonDecode(text) as Map<String, dynamic>;
      old['version'] = 6;
      old['schemaVersion'] = 8;
      for (final r
          in (old['tables'] as Map)['financial_transactions'] as List) {
        (r as Map).remove('budget_month');
      }
      for (final r in (old['tables'] as Map)['financial_profiles'] as List) {
        (r as Map).remove('current_budget_month');
      }
      await service.restore(jsonEncode(old));
      expect(
        (await BudgetRepository(
          db,
        ).loadMonth(p, 2026, 12)).summary.expenseMinor,
        800,
      );
    });
  });

  for (final from in [8, 9]) {
    test('v$from database upgrades and keeps its totals', () async {
      final dir = Directory.systemTemp.createTempSync('mb_upgrade');
      final file = File('${dir.path}/db.sqlite');
      var db = AppDatabase(NativeDatabase(file));
      final p = await addProfile(db, 'Kept');
      final account = await addAccount(db, p, 'Cash');
      final food = await addCategory(db, p, 'Food');
      await addExpense(
        db,
        p,
        account: account,
        category: food,
        amount: 55,
        date: '2026-11-28',
      );
      await db.customStatement(
        'ALTER TABLE financial_profiles DROP COLUMN current_budget_month',
      );
      await db.customStatement(
        'ALTER TABLE financial_transactions DROP COLUMN budget_month',
      );
      if (from == 9) {
        // The unreleased test build's extra column.
        await db.customStatement(
          'ALTER TABLE financial_profiles '
          'ADD COLUMN month_start_day INTEGER NOT NULL DEFAULT 1',
        );
      }
      await db.customStatement('PRAGMA user_version = $from');
      await db.close();

      db = AppDatabase(NativeDatabase(file));
      addTearDown(() async {
        await db.close();
        dir.deleteSync(recursive: true);
      });
      expect(
        (await ProfileRepository(db).getById(p))!.currentBudgetMonth,
        isNull,
      );
      final nov = await BudgetRepository(db).loadMonth(p, 2026, 11);
      expect(nov.summary.expenseMinor, 55);
      await ProfileRepository(db).create('Another');
    });
  }
}
