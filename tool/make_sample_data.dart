// Writes fictional data for store screenshots. Not part of the app.
//   flutter test tool/make_sample_data.dart
// Output: build/sample/mybudget.sqlite and build/sample/mybudget-sample.json
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/features/accounts/data/account_repository.dart';
import 'package:my_budget/features/backup/data/backup_service.dart';
import 'package:my_budget/features/budgets/data/budget_repository.dart';
import 'package:my_budget/features/categories/data/category_repository.dart';
import 'package:my_budget/features/debts/data/debt_repository.dart';
import 'package:my_budget/features/dps/data/dps_repository.dart';
import 'package:my_budget/features/dps/domain/dps.dart';
import 'package:my_budget/features/recurring/data/recurring_repository.dart';
import 'package:my_budget/features/recurring/domain/recurring_models.dart';
import 'package:my_budget/features/sub_categories/data/sub_category_repository.dart';
import 'package:my_budget/features/fixed_deposits/data/fixed_deposit_repository.dart';
import 'package:my_budget/features/goals/data/goal_repository.dart';
import 'package:my_budget/features/loans/data/loan_repository.dart';
import 'package:my_budget/features/profiles/data/profile_repository.dart';
import 'package:my_budget/features/tracker/data/pay_repository.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';

void main() {
  test('make sample data', () async {
    final dir = Directory('build/sample')..createSync(recursive: true);
    final file = File('${dir.path}/mybudget.sqlite');
    if (file.existsSync()) file.deleteSync();
    final db = AppDatabase(NativeDatabase(file));

    final pid = (await ProfileRepository(db).create('Family')).id;
    final accounts = AccountRepository(db);
    Future<int> account(String name, String type, int taka) async =>
        (await accounts.create(
          profileId: pid,
          name: name,
          type: type,
          openingBalanceMinor: taka * 100,
          openingDate: '2026-10-01',
        )).id;
    final bank = await account('City Bank', 'bank', 85000);
    final cash = await account('Cash', 'cash', 6000);
    final wallet = await account('bKash', 'mobile', 24000);

    final categories = <String, int>{};
    for (final name in [
      'Food',
      'House rent',
      'Transport',
      'Utilities',
      'Health',
      'Education',
    ]) {
      categories[name] = (await CategoryRepository(
        db,
      ).create(profileId: pid, name: name)).id;
    }

    for (final (category, name) in [
      ('Food', 'Groceries'),
      ('Food', 'Eating out'),
      ('Utilities', 'Electricity'),
      ('Utilities', 'Internet'),
      ('Transport', 'Bus and rickshaw'),
    ]) {
      await SubCategoryRepository(
        db,
      ).create(profileId: pid, categoryId: categories[category]!, name: name);
    }

    final txns = TransactionRepository(db);
    final budgets = BudgetRepository(db);
    for (final (year, month) in [(2026, 11), (2026, 12), (2027, 1)]) {
      final ym = '$year-${month.toString().padLeft(2, '0')}';
      await budgets.setMonthlyBudget(
        profileId: pid,
        year: year,
        month: month,
        totalMinor: 6000000,
      );
      for (final (name, taka) in [
        ('Food', 18000),
        ('House rent', 20000),
        ('Transport', 6000),
        ('Utilities', 7000),
        ('Health', 4000),
        ('Education', 5000),
      ]) {
        await budgets.setCategoryAllocation(
          profileId: pid,
          year: year,
          month: month,
          categoryId: categories[name]!,
          amountMinor: taka * 100,
        );
      }
      await txns.createIncome(
        profileId: pid,
        accountId: bank,
        incomeSource: 'Salary',
        amountMinor: 7500000,
        date: '$ym-01',
      );
      await txns.createTransfer(
        profileId: pid,
        fromAccountId: bank,
        toAccountId: cash,
        amountMinor: 1500000,
        date: '$ym-02',
      );
      for (final (day, name, taka, from) in [
        ('03', 'House rent', 20000, bank),
        ('04', 'Food', 4200, cash),
        ('07', 'Transport', 1800, wallet),
        ('10', 'Utilities', 3100, bank),
        ('12', 'Food', 5300, cash),
        ('15', 'Education', 4500, bank),
        ('18', 'Transport', 1500, cash),
        ('21', 'Health', 2200, bank),
        ('24', 'Food', 3900, cash),
        ('26', 'Utilities', 1400, bank),
      ]) {
        await txns.createExpense(
          profileId: pid,
          accountId: from,
          categoryId: categories[name]!,
          amountMinor: taka * 100 + (month % 3) * 25000,
          date: '$ym-$day',
        );
      }
    }

    final pay = PayRepository(db);
    Future<int> head(String name, {bool deduction = false}) =>
        pay.addHead(pid, name, isDeduction: deduction);
    final salary = await head('Salary');
    final bonus = await head('Bonus');
    final interest = await head('Interest');
    final tax = await head('Tax', deduction: true);
    final pf = await head('Provident fund', deduction: true);
    final rent = await head('Rent', deduction: true);
    final parents = await head('Parents', deduction: true);
    final personal = await pay.addSheet(pid, 'Personal earning');
    final company = await pay.addSheet(pid, 'Company earning');
    for (final (sheet, type, taka, date, party) in [
      (company, salary, 75000, '2027-01-01', 'Acme Ltd'),
      (company, bonus, 10000, '2027-01-10', 'Acme Ltd'),
      (company, tax, 3500, '2027-01-01', null),
      (company, pf, 4000, '2027-01-01', null),
      (company, rent, 20000, '2027-01-03', null),
      (company, parents, 10000, '2027-01-05', 'Mother'),
      (personal, salary, 30000, '2027-01-07', 'Globex'),
      (personal, interest, 2400, '2027-01-15', 'City Bank'),
      (personal, parents, 5000, '2027-01-16', 'Father'),
    ]) {
      await pay.addEntry(
        profileId: pid,
        sheetId: sheet,
        headId: type,
        amountMinor: taka * 100,
        date: date,
        party: party,
      );
    }

    final loans = LoanRepository(db);
    final loan = await loans.create(
      profileId: pid,
      lenderName: 'City Bank',
      principalMinor: 30000000,
      interestRateBp: 1100,
      tenureCount: 36,
      startDate: '2026-10-05',
      firstDueDate: '2026-11-05',
    );
    for (final date in ['2026-11-05', '2026-12-05', '2027-01-05']) {
      await loans.addPayment(
        profileId: pid,
        loanId: loan.loan.id,
        amountMinor: 982200,
        paymentDate: date,
      );
    }
    await FixedDepositRepository(db).create(
      profileId: pid,
      bankName: 'City Bank',
      instrumentNumber: 'FD-10245',
      startDate: '2026-11-01',
      tenureDays: 180,
      rateBp: 950,
      principalMinor: 20000000,
    );
    await GoalRepository(db).create(
      profileId: pid,
      name: 'Family trip',
      accountId: wallet,
      targetMinor: 5000000,
    );

    await DpsRepository(db).create(
      profileId: pid,
      terms: const DpsTerms(
        bankName: 'City Bank',
        accountNumber: 'DPS-5521',
        installmentMinor: 500000,
        tenureMonths: 60,
        openDate: '2026-10-08',
        firstDueDate: '2026-11-08',
        rateBp: 900,
      ),
      paidInstallments: 3,
    );
    final debts = DebtRepository(db);
    final lent = await debts.create(
      profileId: pid,
      direction: 'lent',
      personName: 'Rahim',
      principalMinor: 1500000,
      startDate: '2026-12-10',
      dueDate: '2027-02-10',
    );
    await debts.addPayment(
      profileId: pid,
      debtId: lent.id,
      amountMinor: 500000,
      paymentDate: '2027-01-12',
    );
    await debts.create(
      profileId: pid,
      direction: 'borrowed',
      personName: 'Karim',
      principalMinor: 800000,
      startDate: '2027-01-08',
      dueDate: '2027-02-05',
    );
    await RecurringRepository(db).create(
      pid,
      RecurringInput(
        type: 'expense',
        accountId: bank,
        categoryId: categories['Utilities'],
        amountMinor: 120000,
        title: 'Internet bill',
        frequency: 'monthly',
        startDate: '2027-02-10',
      ),
    );

    final json = await BackupService(db, backupsDirectory: dir).exportJson();
    File('${dir.path}/mybudget-sample.json').writeAsStringSync(json);
    await db.close();
  });
}
