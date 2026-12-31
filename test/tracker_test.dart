import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/core/errors/app_exception.dart';
import 'package:my_budget/features/backup/data/backup_service.dart';
import 'package:my_budget/features/tracker/data/tracker_repository.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';

import 'ledger_test_helpers.dart';

void main() {
  late AppDatabase db;
  late TrackerRepository repo;
  late TransactionRepository txns;
  late int pid, bank, bkash, food, salary, tracker, mother, budget;

  setUp(() async {
    db = AppDatabase.memory();
    repo = TrackerRepository(db);
    txns = TransactionRepository(db);
    pid = await addProfile(db, 'Home');
    bank = await addAccount(db, pid, 'Bank');
    bkash = await addAccount(db, pid, 'bKash');
    food = await addCategory(db, pid, 'Family');
    salary = (await txns.createIncome(
      profileId: pid,
      accountId: bank,
      incomeSource: 'Salary',
      amountMinor: 9000000,
      date: '2026-12-26',
    )).id;
    tracker = await repo.track(pid, salary);
    mother = await repo.addPurpose(pid, 'Mother');
    budget = await repo.addPurpose(pid, 'Budget', isSetAside: true);
  });

  tearDown(() => db.close());

  Future<int> remaining() async =>
      (await repo.watchTrackers(pid, id: tracker).first).single.remainingMinor;

  Future<void> setAside([int amount = 500000]) => repo.addSetAside(
    profileId: pid,
    trackerId: tracker,
    purposeId: budget,
    amountMinor: amount,
    date: '2026-12-27',
  );

  Future<void> give({int? categoryId, int? to, int amount = 1000000}) =>
      repo.addSpending(
        profileId: pid,
        trackerId: tracker,
        purposeId: mother,
        accountId: bank,
        categoryId: categoryId,
        toAccountId: to,
        amountMinor: amount,
        date: '2026-12-27',
        note: 'monthly',
      );

  test(
    'salary flow: set aside, expense and transfer reduce remaining',
    () async {
      await setAside();
      await give(categoryId: food);
      await give(to: bkash, amount: 2000000);

      expect(await remaining(), 5500000);
      final entries = await repo.watchEntries(pid, tracker).first;
      expect(entries.map((e) => e.amountMinor), [500000, 1000000, 2000000]);
      expect(entries.map((e) => e.isSetAside), [true, false, false]);
      expect(entries.last.isTransfer, isTrue);
      expect(entries[1].note, 'monthly');
      // Set aside created no transaction; the other two did.
      final all = await db.select(db.financialTransactions).get();
      expect(all.map((t) => t.type), ['income', 'expense', 'transfer']);
      expect(await repo.lastCategoryFor(pid, mother), food);
    },
  );

  test('editing or deleting the transaction flows through', () async {
    await give(categoryId: food);
    final txn = (await repo.watchEntries(pid, tracker).first).single;

    await txns.updateExpense(
      profileId: pid,
      id: txn.transactionId!,
      accountId: bank,
      categoryId: food,
      amountMinor: 1500000,
      date: '2026-12-28',
    );
    expect(await remaining(), 7500000);

    await txns.softDelete(pid, txn.transactionId!);
    expect(await remaining(), 9000000);
    expect(await repo.watchEntries(pid, tracker).first, isEmpty);
  });

  test('removing an entry soft deletes its expense', () async {
    await give(categoryId: food);
    final entry = (await repo.watchEntries(pid, tracker).first).single;
    await repo.removeEntry(pid, entry.id);

    expect(await remaining(), 9000000);
    final txn = await txns.getById(pid, entry.transactionId!);
    expect(txn!.isDeleted, isTrue);
  });

  test('a failed expense leaves no entry behind', () async {
    await expectLater(give(categoryId: 999), throwsA(isA<AppException>()));
    expect(await db.select(db.flowEntries).get(), isEmpty);
    expect(await db.select(db.financialTransactions).get(), hasLength(1));
  });

  test('rules: income only, matching kind, unique names', () async {
    await give(categoryId: food);
    final expense = (await repo.watchEntries(pid, tracker).first).single;
    await expectLater(
      repo.track(pid, expense.transactionId!),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(give(), throwsA(isA<ValidationException>()));
    await expectLater(
      repo.addPurpose(pid, ' mother '),
      throwsA(isA<DuplicateNameException>()),
    );
  });

  test('tracking twice reuses the tracker; stop hides it', () async {
    expect(await repo.track(pid, salary), tracker);
    expect(await repo.watchTrackableIncomes(pid).first, isEmpty);

    await repo.stopTracking(pid, tracker);
    expect(await repo.watchTrackers(pid).first, isEmpty);
    expect(await repo.watchTrackableIncomes(pid).first, hasLength(1));
    expect(await repo.track(pid, salary), tracker);
  });

  test('another profile cannot reach the tracker', () async {
    final other = await addProfile(db, 'Other');
    await expectLater(
      repo.track(other, salary),
      throwsA(isA<NotFoundException>()),
    );
    await expectLater(
      repo.stopTracking(other, tracker),
      throwsA(isA<NotFoundException>()),
    );
    await expectLater(
      repo.addSetAside(
        profileId: other,
        trackerId: tracker,
        purposeId: budget,
        amountMinor: 1,
        date: '2026-12-27',
      ),
      throwsA(isA<NotFoundException>()),
    );
    expect(await repo.watchTrackers(other).first, isEmpty);
  });

  test('backup round trip keeps trackers; bad link is rejected', () async {
    await setAside();
    await give(categoryId: food);
    final dir = Directory.systemTemp.createTempSync('mybudget_tracker_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final service = BackupService(db, backupsDirectory: dir);
    final text = await service.exportJson();

    await db.customStatement('DELETE FROM flow_entries');
    await service.restore(text);
    expect(await remaining(), 7500000);

    final j = jsonDecode(text) as Map<String, dynamic>;
    ((j['tables'] as Map)['flow_trackers'] as List)
            .first['income_transaction_id'] =
        999;
    expect(service.validate(jsonEncode(j)).isValid, isFalse);
  });

  test('upgrades a v10 database', () async {
    final dir = Directory.systemTemp.createTempSync('mybudget_v11_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    await addProfile(old, 'Kept');
    for (final table in ['flow_entries', 'flow_trackers', 'flow_purposes']) {
      await old.customStatement('DROP TABLE $table');
    }
    await old.customStatement('PRAGMA user_version = 10');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    final profile = await upgraded
        .select(upgraded.financialProfiles)
        .getSingle();
    await TrackerRepository(upgraded).addPurpose(profile.id, 'Rent');
    expect(await upgraded.select(upgraded.flowPurposes).get(), hasLength(1));
  });
}
