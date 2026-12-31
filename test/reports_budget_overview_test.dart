import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/core/utils/budget_month.dart';
import 'package:my_budget/features/budgets/data/budget_repository.dart';
import 'package:my_budget/features/reports/presentation/reports_view.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';
import 'package:my_budget/shared/providers/core_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reports_helpers.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

String _selected(WidgetTester tester) => tester
    .widget<DropdownButton<String>>(find.byKey(const ValueKey('report-budget')))
    .value!;

void main() {
  testWidgets('budget dropdown shows one budget at a glance, live', (
    tester,
  ) async {
    // Tall enough to build every section of the list.
    await tester.binding.setSurfaceSize(const Size(420, 4000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final db = AppDatabase.memory();
    final current = BudgetMonth.of(DateTime.now());
    final previous = BudgetMonth.shift(current, -1);
    final cur = BudgetMonth.parse(current);
    final prev = BudgetMonth.parse(previous);
    late int p, account, food;
    Future<void> spend(String month, int amount) =>
        TransactionRepository(db).createExpense(
          profileId: p,
          accountId: account,
          categoryId: food,
          amountMinor: amount,
          date: '$month-02',
        );
    await tester.runAsync(() async {
      p = await addProfile(db, 'Home');
      account = await addAccount(db, p, 'Cash');
      food = await addCategory(db, p, 'Food');
      await addBudget(db, p, cur.year, cur.month, 1000000);
      await addBudget(db, p, prev.year, prev.month, 2000000);
      await BudgetRepository(db).setCategoryAllocation(
        profileId: p,
        year: cur.year,
        month: cur.month,
        categoryId: food,
        amountMinor: 30000,
      );
      await spend(current, 12300);
      await spend(previous, 45600);
    });

    SharedPreferences.setMockInitialValues({activeProfileKey: p});
    final prefs = await SharedPreferences.getInstance();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appDatabaseProvider.overrideWithValue(db),
          sharedPreferencesProvider.overrideWithValue(prefs),
        ],
        child: const MaterialApp(home: Scaffold(body: ReportsView())),
      ),
    );
    await _settle(tester);

    expect(_selected(tester), current);
    expect(find.text('Category budgets'), findsOneWidget);
    expect(find.textContaining('123.00'), findsWidgets);
    // Last month's spending only shows in the account's opening balance.
    expect(find.text('৳456.00'), findsNothing);
    expect(find.textContaining('Over budget'), findsNothing);

    // A new expense shows without reopening the tab, and breaks the limit.
    await tester.runAsync(() => spend(current, 20000));
    await _settle(tester);
    expect(find.textContaining('323.00'), findsWidgets);
    expect(find.text('Over budget: Food'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('report-budget')));
    await _settle(tester);
    await tester.tap(find.textContaining('20,000.00').last);
    await _settle(tester);
    expect(_selected(tester), previous);
    expect(find.textContaining('456.00'), findsWidgets);
    expect(find.text('No category limits for this budget.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    await tester.runAsync(() => db.close());
  });
}
