import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:my_budget/core/database/app_database.dart';
import 'package:my_budget/core/errors/app_exception.dart';
import 'package:my_budget/features/backup/data/backup_service.dart';
import 'package:my_budget/features/tracker/data/pay_repository.dart';
import 'package:my_budget/features/tracker/domain/pay_models.dart';
import 'package:my_budget/features/transactions/data/transaction_repository.dart';

import 'ledger_test_helpers.dart';

/// A v11 salary tracker: one tracked salary, one expense and one set-aside.
Future<void> _addLegacyTracker(AppDatabase db, int pid) async {
  final bank = await addAccount(db, pid, 'Bank');
  final family = await addCategory(db, pid, 'Family');
  final txns = TransactionRepository(db);
  final salary = await txns.createIncome(
    profileId: pid,
    accountId: bank,
    incomeSource: 'Salary',
    amountMinor: 9000000,
    date: '2026-12-26',
    title: 'Acme',
  );
  final given = await txns.createExpense(
    profileId: pid,
    accountId: bank,
    categoryId: family,
    amountMinor: 1000000,
    date: '2026-12-28',
  );
  final now = DateTime(2026);
  Future<int> purpose(String name) => db
      .into(db.flowPurposes)
      .insert(
        FlowPurposesCompanion.insert(
          profileId: pid,
          name: name,
          createdAt: now,
        ),
      );
  final tracker = await db
      .into(db.flowTrackers)
      .insert(
        FlowTrackersCompanion.insert(
          profileId: pid,
          incomeTransactionId: salary.id,
          createdAt: now,
        ),
      );
  await db
      .into(db.flowEntries)
      .insert(
        FlowEntriesCompanion.insert(
          profileId: pid,
          trackerId: tracker,
          purposeId: await purpose('Mother'),
          transactionId: Value(given.id),
          createdAt: now,
        ),
      );
  await db
      .into(db.flowEntries)
      .insert(
        FlowEntriesCompanion.insert(
          profileId: pid,
          trackerId: tracker,
          purposeId: await purpose('Saving'),
          amountMinor: const Value(500000),
          entryDate: const Value('2026-12-27'),
          createdAt: now,
        ),
      );
}

void main() {
  late AppDatabase db;
  late PayRepository repo;
  late int pid, salary, business, tax, sheet;

  setUp(() async {
    db = AppDatabase.memory();
    repo = PayRepository(db);
    pid = await addProfile(db, 'Home');
    sheet = await repo.addSheet(pid, 'Personal');
    salary = await repo.addHead(pid, 'Salary', isDeduction: false);
    business = await repo.addHead(pid, 'Business', isDeduction: false);
    tax = await repo.addHead(pid, 'Tax', isDeduction: true);
  });

  tearDown(() => db.close());

  Future<int> add(
    int head,
    int amount, {
    String date = '2027-01-05',
    String? party,
    int? into,
  }) => repo.addEntry(
    profileId: pid,
    sheetId: into ?? sheet,
    headId: head,
    amountMinor: amount,
    date: date,
    party: party,
  );

  Future<List<PayEntry>> entries() => repo.watchEntries(pid).first;

  test('two salaries in one month are both counted', () async {
    await add(salary, 5000000, party: 'Acme');
    await add(salary, 3000000, date: '2027-01-20', party: 'Globex');
    await add(business, 100000, date: '2027-02-01');
    await add(tax, 400000, party: 'acme');

    final all = await entries();
    final january = all.where(
      (e) => PayPeriod.monthOf(DateTime(2027, 1)).contains(e.date),
    );
    final totals = PayTotals(january);
    expect(totals.earningMinor, 8000000);
    expect(totals.deductionMinor, 400000);
    expect(totals.netMinor, 7600000);
    expect(PayTotals(all).earningMinor, 8100000);
    final bySource = sumBy(
      january.where((e) => !e.isDeduction),
      (e) => e.party,
    );
    expect(bySource.map((e) => '${e.key} ${e.value}'), [
      'Acme 5000000',
      'Globex 3000000',
    ]);
    // Nothing else in the app is touched.
    expect(await db.select(db.financialTransactions).get(), isEmpty);
  });

  test('periods', () {
    const jan = PayPeriod(PayRange.month, 2027, 1);
    expect(jan.shift(-1).prefix, '2026-12');
    expect(jan.withRange(PayRange.year).shift(1).prefix, '2028');
    expect(jan.withRange(PayRange.all).contains('1999-01-01'), isTrue);
  });

  test('edit, remove and restore', () async {
    final id = await add(salary, 100);
    await repo.updateEntry(
      profileId: pid,
      entryId: id,
      sheetId: sheet,
      headId: business,
      amountMinor: 200,
      date: '2027-01-06',
      party: '  ',
    );
    var e = (await entries()).single;
    expect((e.headName, e.amountMinor, e.party), ('Business', 200, null));

    await repo.removeEntry(pid, id);
    expect(await entries(), isEmpty);
    expect(await db.select(db.payEntries).get(), hasLength(1));
    await repo.restoreEntry(pid, id);
    e = (await entries()).single;
    expect(e.id, id);
  });

  test('validation and unique names per kind', () async {
    await expectLater(add(salary, 0), throwsA(isA<ValidationException>()));
    await expectLater(
      add(salary, 1, date: 'x'),
      throwsA(isA<ValidationException>()),
    );
    await expectLater(
      repo.addHead(pid, ' salary ', isDeduction: false),
      throwsA(isA<DuplicateNameException>()),
    );
    await repo.addHead(pid, 'Salary', isDeduction: true);
    final id = await add(salary, 1);
    await expectLater(
      repo.updateEntry(
        profileId: pid,
        entryId: id,
        sheetId: sheet,
        headId: tax,
        amountMinor: 1,
        date: '2027-01-01',
      ),
      throwsA(isA<ValidationException>()),
    );
  });

  test('inactive types and sheets keep entries but take no new ones', () async {
    final id = await add(salary, 100);
    await repo.setHeadActive(pid, salary, false);
    await repo.setSheetActive(pid, sheet, false);
    expect((await entries()).single.headName, 'Salary');
    final refused = throwsA(isA<ValidationException>());
    await expectLater(add(business, 1), refused);
    await expectLater(add(salary, 1), refused);
    // The old entry can still be corrected.
    await repo.updateEntry(
      profileId: pid,
      entryId: id,
      sheetId: sheet,
      headId: salary,
      amountMinor: 200,
      date: '2027-01-05',
    );
    await repo.setSheetActive(pid, sheet, true);
    await add(business, 1);
  });

  test('sheets are separate until merged', () async {
    final company = await repo.addSheet(pid, 'Company');
    await expectLater(
      repo.addSheet(pid, ' company '),
      throwsA(isA<DuplicateNameException>()),
    );
    await add(salary, 100);
    await add(salary, 300, into: company);
    final removed = await add(tax, 50, into: company);
    await repo.removeEntry(pid, removed);

    await repo.mergeSheets(pid, company, sheet);
    await repo.restoreEntry(pid, removed);
    final all = await entries();
    expect(all.map((e) => e.sheetId).toSet(), {sheet});
    expect(PayTotals(all).netMinor, 350);
    final sheets = await repo.watchSheets(pid).first;
    expect(sheets.map((s) => (s.name, s.isActive)), [
      ('Personal', true),
      ('Company', false),
    ]);
    await expectLater(
      repo.mergeSheets(pid, sheet, sheet),
      throwsA(isA<ValidationException>()),
    );
    final other = await addProfile(db, 'Other');
    await expectLater(
      repo.mergeSheets(other, sheet, company),
      throwsA(isA<NotFoundException>()),
    );
  });

  test('another profile cannot reach entries or types', () async {
    final id = await add(salary, 100);
    final other = await addProfile(db, 'Other');
    expect(await repo.watchEntries(other).first, isEmpty);
    expect(await repo.watchHeads(other).first, isEmpty);
    final notFound = throwsA(isA<NotFoundException>());
    await expectLater(repo.removeEntry(other, id), notFound);
    await expectLater(repo.renameHead(other, salary, 'X'), notFound);
    await expectLater(
      repo.addEntry(
        profileId: other,
        sheetId: sheet,
        headId: salary,
        amountMinor: 1,
        date: '2027-01-01',
      ),
      notFound,
    );
    await expectLater(
      db
          .into(db.payEntries)
          .insert(
            PayEntriesCompanion.insert(
              profileId: other,
              sheetId: sheet,
              headId: salary,
              amountMinor: 1,
              entryDate: '2027-01-01',
              createdAt: DateTime(2027),
            ),
          ),
      throwsA(anything),
    );
  });

  BackupService backups() {
    final dir = Directory.systemTemp.createTempSync('mybudget_pay_');
    addTearDown(() => dir.deleteSync(recursive: true));
    return BackupService(db, backupsDirectory: dir);
  }

  test('backup round trip; bad type link is rejected', () async {
    await add(salary, 100, party: 'Acme');
    final service = backups();
    final text = await service.exportJson();

    await db.customStatement('DELETE FROM pay_entries');
    await service.restore(text);
    expect((await entries()).single.party, 'Acme');

    final j = jsonDecode(text) as Map<String, dynamic>;
    ((j['tables'] as Map)['pay_entries'] as List).first['head_id'] = 999;
    expect(service.validate(jsonEncode(j)).isValid, isFalse);
  });

  test('restoring an older backup copies the salary tracker', () async {
    await db.customStatement('DELETE FROM pay_heads');
    await db.customStatement('DELETE FROM pay_sheets');
    await _addLegacyTracker(db, pid);
    final service = backups();
    final j = jsonDecode(await service.exportJson()) as Map<String, dynamic>;
    j['version'] = 9;
    j['schemaVersion'] = 11;
    (j['tables'] as Map)
      ..remove('pay_sheets')
      ..remove('pay_heads')
      ..remove('pay_entries');

    await service.restore(jsonEncode(j));
    _expectCopied(await entries());
  });

  test('upgrading a v11 database copies the salary tracker', () async {
    final dir = Directory.systemTemp.createTempSync('mybudget_v12_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/db.sqlite');
    final old = AppDatabase(NativeDatabase(file));
    final profile = await addProfile(old, 'Kept');
    await _addLegacyTracker(old, profile);
    await old.customStatement('DROP TABLE pay_entries');
    await old.customStatement('DROP TABLE pay_heads');
    await old.customStatement('DROP TABLE pay_sheets');
    await old.customStatement('PRAGMA user_version = 11');
    await old.close();

    final upgraded = AppDatabase(NativeDatabase(file));
    addTearDown(upgraded.close);
    _expectCopied(await PayRepository(upgraded).watchEntries(profile).first);
    expect(
      await upgraded.select(upgraded.financialTransactions).get(),
      hasLength(2),
    );
  });
}

void _expectCopied(List<PayEntry> copied) {
  expect(copied.map((e) => e.sheetName).toSet(), {'Acme 2026-12-26'});
  expect(
    [
      for (final e in copied)
        (e.headName, e.isDeduction, e.amountMinor, e.date, e.party),
    ],
    [
      ('Mother', true, 1000000, '2026-12-28', null),
      ('Saving', true, 500000, '2026-12-27', null),
      ('Salary', false, 9000000, '2026-12-26', 'Acme'),
    ],
  );
}
