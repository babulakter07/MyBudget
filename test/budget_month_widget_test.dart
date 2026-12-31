import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/core/utils/budget_month.dart';
import 'package:my_budget/features/budgets/data/budget_repository.dart';
import 'package:my_budget/features/budgets/presentation/budget_month_widgets.dart';
import 'package:my_budget/features/budgets/presentation/budget_view.dart';
import 'package:my_budget/features/profiles/data/profile_repository.dart';
import 'package:my_budget/features/transactions/presentation/transaction_form.dart';
import 'package:my_budget/shared/providers/core_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'reports_helpers.dart';

/// Lets Drift streams (real async) emit, then rebuilds.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pump(
  WidgetTester tester,
  AppDatabase db,
  int profileId,
  Widget child,
) async {
  SharedPreferences.setMockInitialValues({activeProfileKey: profileId});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appDatabaseProvider.overrideWithValue(db),
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await _settle(tester);
}

Future<void> _close(WidgetTester tester, AppDatabase db) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(() => db.close());
}

String _selected(WidgetTester tester) => tester
    .widget<DropdownButton<String>>(
      find.byKey(const ValueKey('budget-month-field')),
    )
    .value!;

void main() {
  // The screens use the real clock.
  final thisMonth = BudgetMonth.of(DateTime.now());
  final nextMonth = BudgetMonth.shift(thisMonth, 1);

  Future<String?> setting(WidgetTester tester, AppDatabase db, int p) async =>
      (await tester.runAsync(() => ProfileRepository(db).getById(p)))!
          .currentBudgetMonth;

  testWidgets('add form defaults to the current budget month', (tester) async {
    final db = AppDatabase.memory();
    late int p;
    await tester.runAsync(() async {
      p = await addProfile(db, 'Home');
      await addAccount(db, p, 'Cash');
      await ProfileRepository(db).setCurrentBudgetMonth(p, nextMonth);
    });

    await _pump(tester, db, p, const TransactionForm());
    expect(_selected(tester), nextMonth);
    expect(find.byKey(const ValueKey('budget-target')), findsOneWidget);
    expect(
      find.text(
        'No budget set for this month yet. The expense is still saved.',
      ),
      findsOneWidget,
    );

    // Income has the field too, without the expense box; transfers neither.
    await tester.tap(find.text('Income'));
    await _settle(tester);
    expect(_selected(tester), nextMonth);
    expect(find.byKey(const ValueKey('budget-target')), findsNothing);
    await tester.tap(find.text('Transfer'));
    await _settle(tester);
    expect(find.byKey(const ValueKey('budget-month-field')), findsNothing);
    await _close(tester, db);
  });

  testWidgets('the expense box names the budget and category limit', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    late int p, food, rent;
    await tester.runAsync(() async {
      p = await addProfile(db, 'Home');
      food = await addCategory(db, p, 'Food');
      rent = await addCategory(db, p, 'Rent');
      await addBudget(db, p, 2026, 12, 100000);
      await BudgetRepository(db).setCategoryAllocation(
        profileId: p,
        year: 2026,
        month: 12,
        categoryId: food,
        amountMinor: 5000,
      );
    });

    await _pump(
      tester,
      db,
      p,
      BudgetMonthField(
        date: DateTime(2026, 11, 28),
        value: '2026-12',
        categoryIds: {food, rent},
        onChanged: (_) {},
      ),
    );
    expect(find.text('Counts in: December 2026 budget'), findsOneWidget);
    expect(find.text('Category limit: Food'), findsOneWidget);
    expect(find.textContaining('No budget set'), findsNothing);
    await _close(tester, db);
  });

  testWidgets('Budget tab switches new entries to next month and back', (
    tester,
  ) async {
    final db = AppDatabase.memory();
    late int p;
    await tester.runAsync(() async => p = await addProfile(db, 'Home'));

    await _pump(tester, db, p, const BudgetView());
    expect(find.text('Entries dated today go to this budget.'), findsOneWidget);

    await tester.tap(find.byTooltip('Next month'));
    await _settle(tester);
    await tester.tap(find.text('Use for new entries'));
    await _settle(tester);
    expect(await setting(tester, db, p), nextMonth);
    await _close(tester, db);
  });

  testWidgets('Copy last month fills an empty month', (tester) async {
    final db = AppDatabase.memory();
    late int p;
    final now = DateTime.now();
    final previous = DateTime(now.year, now.month - 1);
    await tester.runAsync(() async {
      p = await addProfile(db, 'Home');
      await addBudget(db, p, previous.year, previous.month, 500000);
    });

    await _pump(tester, db, p, const BudgetView());
    await tester.tap(find.text('Copy last month'));
    await _settle(tester);

    expect(find.text('Copy last month'), findsNothing);
    final total = await tester.runAsync(
      () => BudgetRepository(db).getMonthlyTotal(p, now.year, now.month),
    );
    expect(total, 500000);
    await _close(tester, db);
  });

  testWidgets('Preferences sets the current budget month', (tester) async {
    final db = AppDatabase.memory();
    late int p;
    await tester.runAsync(() async => p = await addProfile(db, 'Home'));

    await _pump(tester, db, p, const CurrentBudgetMonthTile());
    await tester.tap(find.byKey(const ValueKey('current-budget-month')));
    await _settle(tester);
    // Entries: automatic, then next month.
    await tester.tap(find.byType(DropdownMenuItem<String>).last);
    await _settle(tester);
    expect(await setting(tester, db, p), nextMonth);
    await _close(tester, db);
  });
}
