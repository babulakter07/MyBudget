import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_keys.dart';
import '../domain/pay_models.dart';

/// Earnings and deductions. A stand-alone ledger: nothing here changes an
/// account, a budget or a transaction.
class PayRepository {
  PayRepository(this._db);

  final AppDatabase _db;

  // --------------------------------------------------------------- entries

  /// Every live entry of the profile, newest first.
  Stream<List<PayEntry>> watchEntries(int profileId) {
    final e = _db.payEntries;
    final h = _db.payHeads;
    final s = _db.paySheets;
    final query =
        _db.select(e).join([
            innerJoin(
              h,
              h.id.equalsExp(e.headId) & h.profileId.equalsExp(e.profileId),
            ),
            innerJoin(
              s,
              s.id.equalsExp(e.sheetId) & s.profileId.equalsExp(e.profileId),
            ),
          ])
          ..where(e.profileId.equals(profileId) & e.isDeleted.equals(false))
          ..orderBy([OrderingTerm.desc(e.entryDate), OrderingTerm.desc(e.id)]);
    return query.watch().map((rows) {
      return [
        for (final r in rows)
          PayEntry(
            id: r.readTable(e).id,
            sheetId: r.readTable(s).id,
            sheetName: r.readTable(s).name,
            headId: r.readTable(h).id,
            headName: r.readTable(h).name,
            isDeduction: r.readTable(h).isDeduction,
            amountMinor: r.readTable(e).amountMinor,
            date: r.readTable(e).entryDate,
            party: r.readTable(e).party,
            note: r.readTable(e).note,
          ),
      ];
    });
  }

  Future<int> addEntry({
    required int profileId,
    required int sheetId,
    required int headId,
    required int amountMinor,
    required String date,
    String? party,
    String? note,
  }) => _db.transaction(() async {
    _requireActive((await _sheet(profileId, sheetId)).isActive);
    _requireActive((await _head(profileId, headId)).isActive);
    _check(amountMinor, date);
    return _db
        .into(_db.payEntries)
        .insert(
          PayEntriesCompanion.insert(
            profileId: profileId,
            sheetId: sheetId,
            headId: headId,
            amountMinor: amountMinor,
            entryDate: date,
            party: Value(_clean(party)),
            note: Value(_clean(note)),
            createdAt: DateTime.now(),
          ),
        );
  });

  Future<void> updateEntry({
    required int profileId,
    required int entryId,
    required int sheetId,
    required int headId,
    required int amountMinor,
    required String date,
    String? party,
    String? note,
  }) => _db.transaction(() async {
    final entry = await _entry(profileId, entryId);
    final head = await _head(profileId, headId);
    final old = await _head(profileId, entry.headId);
    final sheet = await _sheet(profileId, sheetId);
    // Keeping an inactive sheet or type is fine; moving into one is not.
    if (sheetId != entry.sheetId) _requireActive(sheet.isActive);
    if (headId != entry.headId) _requireActive(head.isActive);
    if (head.isDeduction != old.isDeduction) {
      throw ValidationException(
        'An earning cannot become a deduction, or the other way round.',
      );
    }
    _check(amountMinor, date);
    await _writeEntry(
      profileId,
      entryId,
      PayEntriesCompanion(
        sheetId: Value(sheetId),
        headId: Value(headId),
        amountMinor: Value(amountMinor),
        entryDate: Value(date),
        party: Value(_clean(party)),
        note: Value(_clean(note)),
      ),
    );
  });

  /// Soft delete; [restoreEntry] brings it back.
  Future<void> removeEntry(int profileId, int entryId) =>
      _setDeleted(profileId, entryId, true);

  Future<void> restoreEntry(int profileId, int entryId) =>
      _setDeleted(profileId, entryId, false);

  Future<void> _setDeleted(int profileId, int entryId, bool deleted) async {
    await _entry(profileId, entryId);
    await _writeEntry(
      profileId,
      entryId,
      PayEntriesCompanion(isDeleted: Value(deleted)),
    );
  }

  Future<void> _writeEntry(int profileId, int id, PayEntriesCompanion values) =>
      (_db.update(_db.payEntries)
            ..where((e) => e.id.equals(id) & e.profileId.equals(profileId)))
          .write(values);

  Future<PayEntryRow> _entry(int profileId, int id) async {
    final row =
        await (_db.select(_db.payEntries)
              ..where((e) => e.id.equals(id) & e.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Entry not found.');
    return row;
  }

  void _requireActive(bool active) {
    if (!active) {
      throw ValidationException('This is inactive. Activate it first.');
    }
  }

  void _check(int amountMinor, String date) {
    if (amountMinor <= 0) {
      throw ValidationException('Enter an amount greater than zero.');
    }
    if (!isValidDateKey(date)) throw ValidationException('Enter a valid date.');
  }

  // ---------------------------------------------------------------- sheets

  Stream<List<PaySheet>> watchSheets(int profileId) =>
      (_db.select(_db.paySheets)
            ..where((s) => s.profileId.equals(profileId))
            ..orderBy([(s) => OrderingTerm(expression: s.id)]))
          .watch()
          .map(
            (rows) => [
              for (final r in rows)
                PaySheet(id: r.id, name: r.name, isActive: r.isActive),
            ],
          );

  Future<int> addSheet(int profileId, String name) => _db.transaction(() async {
    final clean = await _freeSheetName(profileId, name);
    return _db
        .into(_db.paySheets)
        .insert(
          PaySheetsCompanion.insert(
            profileId: profileId,
            name: clean,
            createdAt: DateTime.now(),
          ),
        );
  });

  Future<void> renameSheet(int profileId, int id, String name) =>
      _db.transaction(() async {
        await _sheet(profileId, id);
        final clean = await _freeSheetName(profileId, name, except: id);
        await _writeSheet(
          profileId,
          id,
          PaySheetsCompanion(name: Value(clean)),
        );
      });

  Future<void> setSheetActive(int profileId, int id, bool active) async {
    await _sheet(profileId, id);
    await _writeSheet(
      profileId,
      id,
      PaySheetsCompanion(isActive: Value(active)),
    );
  }

  /// Moves every entry of [fromId] into [intoId] and deactivates [fromId].
  Future<void> mergeSheets(int profileId, int fromId, int intoId) =>
      _db.transaction(() async {
        if (fromId == intoId) {
          throw ValidationException('Choose a different sheet.');
        }
        await _sheet(profileId, fromId);
        _requireActive((await _sheet(profileId, intoId)).isActive);
        await (_db.update(_db.payEntries)..where(
              (e) => e.sheetId.equals(fromId) & e.profileId.equals(profileId),
            ))
            .write(PayEntriesCompanion(sheetId: Value(intoId)));
        await _writeSheet(
          profileId,
          fromId,
          const PaySheetsCompanion(isActive: Value(false)),
        );
      });

  Future<void> _writeSheet(int profileId, int id, PaySheetsCompanion values) =>
      (_db.update(_db.paySheets)
            ..where((s) => s.id.equals(id) & s.profileId.equals(profileId)))
          .write(values);

  Future<PaySheetRow> _sheet(int profileId, int id) async {
    final row =
        await (_db.select(_db.paySheets)
              ..where((s) => s.id.equals(id) & s.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Sheet not found.');
    return row;
  }

  Future<String> _freeSheetName(
    int profileId,
    String name, {
    int? except,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 60) {
      throw ValidationException('Enter a name of 1 to 60 characters.');
    }
    final rows = await (_db.select(
      _db.paySheets,
    )..where((s) => s.profileId.equals(profileId))).get();
    if (rows.any(
      (s) => s.id != except && s.name.toLowerCase() == clean.toLowerCase(),
    )) {
      throw DuplicateNameException('A sheet with this name already exists.');
    }
    return clean;
  }

  // ----------------------------------------------------------------- heads

  Stream<List<PayHead>> watchHeads(int profileId) =>
      (_db.select(_db.payHeads)
            ..where((h) => h.profileId.equals(profileId))
            ..orderBy([(h) => OrderingTerm(expression: h.id)]))
          .watch()
          .map(
            (rows) => [
              for (final r in rows)
                PayHead(
                  id: r.id,
                  name: r.name,
                  isDeduction: r.isDeduction,
                  isActive: r.isActive,
                ),
            ],
          );

  Future<int> addHead(
    int profileId,
    String name, {
    required bool isDeduction,
  }) => _db.transaction(() async {
    final clean = await _freeName(profileId, name, isDeduction);
    return _db
        .into(_db.payHeads)
        .insert(
          PayHeadsCompanion.insert(
            profileId: profileId,
            name: clean,
            isDeduction: Value(isDeduction),
            createdAt: DateTime.now(),
          ),
        );
  });

  /// Earning or deduction is fixed once created, so totals keep their meaning.
  Future<void> renameHead(int profileId, int id, String name) =>
      _db.transaction(() async {
        final head = await _head(profileId, id);
        final clean = await _freeName(
          profileId,
          name,
          head.isDeduction,
          except: id,
        );
        await _writeHead(profileId, id, PayHeadsCompanion(name: Value(clean)));
      });

  Future<void> setHeadActive(int profileId, int id, bool active) async {
    await _head(profileId, id);
    await _writeHead(profileId, id, PayHeadsCompanion(isActive: Value(active)));
  }

  Future<void> _writeHead(int profileId, int id, PayHeadsCompanion values) =>
      (_db.update(_db.payHeads)
            ..where((h) => h.id.equals(id) & h.profileId.equals(profileId)))
          .write(values);

  Future<PayHeadRow> _head(int profileId, int id) async {
    final row =
        await (_db.select(_db.payHeads)
              ..where((h) => h.id.equals(id) & h.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Type not found.');
    return row;
  }

  Future<String> _freeName(
    int profileId,
    String name,
    bool isDeduction, {
    int? except,
  }) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 40) {
      throw ValidationException('Enter a name of 1 to 40 characters.');
    }
    final rows =
        await (_db.select(_db.payHeads)..where(
              (h) =>
                  h.profileId.equals(profileId) &
                  h.isDeduction.equals(isDeduction),
            ))
            .get();
    if (rows.any(
      (h) => h.id != except && h.name.toLowerCase() == clean.toLowerCase(),
    )) {
      throw DuplicateNameException('This type already exists.');
    }
    return clean;
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
