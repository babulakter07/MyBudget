import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/date_keys.dart';
import '../../transactions/data/transaction_repository.dart';
import '../domain/tracker_models.dart';

/// Salary tracker. Spending lines are real transactions, written through
/// [TransactionRepository] so balances, budgets and the audit log stay right.
class TrackerRepository {
  TrackerRepository(this._db) : _txns = TransactionRepository(_db);

  final AppDatabase _db;
  final TransactionRepository _txns;

  // -------------------------------------------------------------- trackers

  /// A line counts while it and its transaction (if any) are not deleted.
  static const _used = '''
COALESCE((SELECT SUM(COALESCE(x.amount_minor, e.amount_minor))
  FROM flow_entries e
  LEFT JOIN financial_transactions x
    ON x.id = e.transaction_id AND x.profile_id = e.profile_id
  WHERE e.profile_id = f.profile_id AND e.tracker_id = f.id
    AND e.is_deleted = 0 AND COALESCE(x.is_deleted, 0) = 0), 0)''';

  Stream<List<TrackerSummary>> watchTrackers(int profileId, {int? id}) => _db
      .customSelect(
        '''
SELECT f.id, t.id AS income_id, t.title, t.income_source, t.txn_date,
       t.account_id, t.account_name_snapshot, t.amount_minor, $_used AS used
FROM flow_trackers f
JOIN financial_transactions t
  ON t.id = f.income_transaction_id AND t.profile_id = f.profile_id
WHERE f.profile_id = ?1 AND f.is_active = 1 AND t.is_deleted = 0
  ${id == null ? '' : 'AND f.id = ?2'}
ORDER BY t.txn_date DESC, f.id DESC
''',
        variables: [
          Variable<int>(profileId),
          if (id != null) Variable<int>(id),
        ],
        readsFrom: {
          _db.flowTrackers,
          _db.flowEntries,
          _db.financialTransactions,
        },
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            TrackerSummary(
              id: r.read<int>('id'),
              incomeTransactionId: r.read<int>('income_id'),
              title:
                  r.readNullable<String>('title') ??
                  r.readNullable<String>('income_source') ??
                  '',
              date: r.read<String>('txn_date'),
              accountId: r.read<int>('account_id'),
              accountName: r.read<String>('account_name_snapshot'),
              receivedMinor: r.read<int>('amount_minor'),
              usedMinor: r.read<int>('used'),
            ),
        ],
      );

  /// Recent incomes that are not being tracked yet.
  Stream<List<TrackableIncome>> watchTrackableIncomes(int profileId) => _db
      .customSelect(
        '''
SELECT t.id, t.title, t.income_source, t.txn_date, t.amount_minor
FROM financial_transactions t
WHERE t.profile_id = ?1 AND t.type = 'income' AND t.is_deleted = 0
  AND NOT EXISTS (SELECT 1 FROM flow_trackers f
    WHERE f.profile_id = t.profile_id
      AND f.income_transaction_id = t.id AND f.is_active = 1)
ORDER BY t.txn_date DESC, t.id DESC
LIMIT 30
''',
        variables: [Variable<int>(profileId)],
        readsFrom: {_db.flowTrackers, _db.financialTransactions},
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            TrackableIncome(
              transactionId: r.read<int>('id'),
              title:
                  r.readNullable<String>('title') ??
                  r.readNullable<String>('income_source') ??
                  '',
              date: r.read<String>('txn_date'),
              amountMinor: r.read<int>('amount_minor'),
            ),
        ],
      );

  /// Starts (or resumes) tracking an income and returns the tracker id.
  Future<int> track(int profileId, int incomeTransactionId) =>
      _db.transaction(() async {
        final txn =
            await (_db.select(_db.financialTransactions)..where(
                  (t) =>
                      t.id.equals(incomeTransactionId) &
                      t.profileId.equals(profileId),
                ))
                .getSingleOrNull();
        if (txn == null) throw NotFoundException('Income not found.');
        if (txn.type != 'income' || txn.isDeleted) {
          throw ValidationException('Only an income can be tracked.');
        }
        final existing =
            await (_db.select(_db.flowTrackers)..where(
                  (f) =>
                      f.profileId.equals(profileId) &
                      f.incomeTransactionId.equals(incomeTransactionId),
                ))
                .getSingleOrNull();
        if (existing != null) {
          await _setTracker(profileId, existing.id, true);
          return existing.id;
        }
        return _db
            .into(_db.flowTrackers)
            .insert(
              FlowTrackersCompanion.insert(
                profileId: profileId,
                incomeTransactionId: incomeTransactionId,
                createdAt: DateTime.now(),
              ),
            );
      });

  /// Hides a tracker. Its lines and their transactions are kept.
  Future<void> stopTracking(int profileId, int trackerId) async {
    await _tracker(profileId, trackerId);
    await _setTracker(profileId, trackerId, false);
  }

  Future<void> _setTracker(int profileId, int id, bool active) =>
      (_db.update(_db.flowTrackers)
            ..where((f) => f.id.equals(id) & f.profileId.equals(profileId)))
          .write(FlowTrackersCompanion(isActive: Value(active)));

  Future<FlowTrackerRow> _tracker(int profileId, int id) async {
    final row =
        await (_db.select(_db.flowTrackers)
              ..where((f) => f.id.equals(id) & f.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Tracker not found.');
    return row;
  }

  // --------------------------------------------------------------- entries

  Stream<List<TrackerEntry>> watchEntries(int profileId, int trackerId) => _db
      .customSelect(
        '''
SELECT e.id, e.purpose_id, p.name, e.transaction_id, x.type,
       COALESCE(x.amount_minor, e.amount_minor) AS amount,
       COALESCE(x.txn_date, e.entry_date) AS day,
       CASE WHEN e.transaction_id IS NULL THEN e.note ELSE x.remarks END AS note
FROM flow_entries e
JOIN flow_purposes p ON p.id = e.purpose_id AND p.profile_id = e.profile_id
LEFT JOIN financial_transactions x
  ON x.id = e.transaction_id AND x.profile_id = e.profile_id
WHERE e.profile_id = ?1 AND e.tracker_id = ?2
  AND e.is_deleted = 0 AND COALESCE(x.is_deleted, 0) = 0
ORDER BY day, e.id
''',
        variables: [Variable<int>(profileId), Variable<int>(trackerId)],
        readsFrom: {
          _db.flowEntries,
          _db.flowPurposes,
          _db.financialTransactions,
        },
      )
      .watch()
      .map(
        (rows) => [
          for (final r in rows)
            TrackerEntry(
              id: r.read<int>('id'),
              purposeId: r.read<int>('purpose_id'),
              purposeName: r.read<String>('name'),
              amountMinor: r.read<int>('amount'),
              date: r.read<String>('day'),
              note: r.readNullable<String>('note'),
              transactionId: r.readNullable<int>('transaction_id'),
              isTransfer: r.readNullable<String>('type') == 'transfer',
            ),
        ],
      );

  /// The category last used for a purpose, to prefill the next entry.
  Future<int?> lastCategoryFor(int profileId, int purposeId) async {
    final row = await _db
        .customSelect(
          '''
SELECT x.category_id FROM flow_entries e
JOIN financial_transactions x
  ON x.id = e.transaction_id AND x.profile_id = e.profile_id
WHERE e.profile_id = ?1 AND e.purpose_id = ?2 AND x.category_id IS NOT NULL
ORDER BY e.id DESC LIMIT 1
''',
          variables: [Variable<int>(profileId), Variable<int>(purposeId)],
        )
        .getSingleOrNull();
    return row?.read<int>('category_id');
  }

  /// Records money set aside. No account or budget changes.
  Future<void> addSetAside({
    required int profileId,
    required int trackerId,
    required int purposeId,
    required int amountMinor,
    required String date,
    String? note,
  }) => _db.transaction(() async {
    await _tracker(profileId, trackerId);
    final purpose = await _purpose(profileId, purposeId);
    if (!purpose.isSetAside) {
      throw ValidationException('This purpose records spending.');
    }
    _checkLine(amountMinor, date);
    await _insertEntry(
      profileId,
      trackerId,
      purposeId,
      amountMinor: amountMinor,
      date: date,
      note: note,
    );
  });

  /// Changes a set-aside line. Spending lines are edited as transactions.
  Future<void> updateSetAside({
    required int profileId,
    required int entryId,
    required int amountMinor,
    required String date,
    String? note,
  }) => _db.transaction(() async {
    final entry = await _entry(profileId, entryId);
    if (entry.transactionId != null) {
      throw ValidationException('Edit this entry as a transaction.');
    }
    _checkLine(amountMinor, date);
    await (_db.update(_db.flowEntries)
          ..where((e) => e.id.equals(entryId) & e.profileId.equals(profileId)))
        .write(
          FlowEntriesCompanion(
            amountMinor: Value(amountMinor),
            entryDate: Value(date),
            note: Value(_clean(note)),
          ),
        );
  });

  /// Records spending: an expense (with [categoryId]) or a transfer (with
  /// [toAccountId]), linked to the tracker in one DB transaction.
  Future<void> addSpending({
    required int profileId,
    required int trackerId,
    required int purposeId,
    required int accountId,
    int? categoryId,
    int? toAccountId,
    required int amountMinor,
    required String date,
    String? note,
  }) => _db.transaction(() async {
    await _tracker(profileId, trackerId);
    final purpose = await _purpose(profileId, purposeId);
    if (purpose.isSetAside) {
      throw ValidationException('This purpose only sets money aside.');
    }
    if ((categoryId == null) == (toAccountId == null)) {
      throw ValidationException(
        'Choose a category, or an account to move it to.',
      );
    }
    final txn = toAccountId == null
        ? await _txns.createExpense(
            profileId: profileId,
            accountId: accountId,
            categoryId: categoryId!,
            amountMinor: amountMinor,
            date: date,
            title: purpose.name,
            remarks: note,
          )
        : await _txns.createTransfer(
            profileId: profileId,
            fromAccountId: accountId,
            toAccountId: toAccountId,
            amountMinor: amountMinor,
            date: date,
            title: purpose.name,
            remarks: note,
          );
    await _insertEntry(profileId, trackerId, purposeId, transactionId: txn.id);
  });

  /// Removes a line, and soft deletes the expense or transfer behind it.
  Future<void> removeEntry(int profileId, int entryId) =>
      _db.transaction(() async {
        final entry = await _entry(profileId, entryId);
        await (_db.update(_db.flowEntries)..where(
              (e) => e.id.equals(entryId) & e.profileId.equals(profileId),
            ))
            .write(const FlowEntriesCompanion(isDeleted: Value(true)));
        final txnId = entry.transactionId;
        if (txnId != null) await _txns.softDelete(profileId, txnId);
      });

  Future<void> _insertEntry(
    int profileId,
    int trackerId,
    int purposeId, {
    int? transactionId,
    int? amountMinor,
    String? date,
    String? note,
  }) => _db
      .into(_db.flowEntries)
      .insert(
        FlowEntriesCompanion.insert(
          profileId: profileId,
          trackerId: trackerId,
          purposeId: purposeId,
          transactionId: Value(transactionId),
          amountMinor: Value(amountMinor),
          entryDate: Value(date),
          note: Value(_clean(note)),
          createdAt: DateTime.now(),
        ),
      );

  Future<FlowEntryRow> _entry(int profileId, int id) async {
    final row =
        await (_db.select(_db.flowEntries)
              ..where((e) => e.id.equals(id) & e.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Entry not found.');
    return row;
  }

  void _checkLine(int amountMinor, String date) {
    if (amountMinor <= 0) {
      throw ValidationException('Enter an amount greater than zero.');
    }
    if (!isValidDateKey(date)) throw ValidationException('Enter a valid date.');
  }

  // -------------------------------------------------------------- purposes

  Stream<List<FlowPurpose>> watchPurposes(int profileId) =>
      (_db.select(_db.flowPurposes)
            ..where((p) => p.profileId.equals(profileId))
            ..orderBy([(p) => OrderingTerm(expression: p.id)]))
          .watch()
          .map(
            (rows) => [
              for (final r in rows)
                FlowPurpose(
                  id: r.id,
                  name: r.name,
                  isSetAside: r.isSetAside,
                  isActive: r.isActive,
                ),
            ],
          );

  Future<int> addPurpose(
    int profileId,
    String name, {
    bool isSetAside = false,
  }) => _db.transaction(() async {
    final clean = await _freeName(profileId, name);
    return _db
        .into(_db.flowPurposes)
        .insert(
          FlowPurposesCompanion.insert(
            profileId: profileId,
            name: clean,
            isSetAside: Value(isSetAside),
            createdAt: DateTime.now(),
          ),
        );
  });

  /// The kind is fixed once created, so earlier lines keep their meaning.
  Future<void> renamePurpose(int profileId, int id, String name) =>
      _db.transaction(() async {
        await _purpose(profileId, id);
        final clean = await _freeName(profileId, name, except: id);
        await _writePurpose(
          profileId,
          id,
          FlowPurposesCompanion(name: Value(clean)),
        );
      });

  Future<void> setPurposeActive(int profileId, int id, bool active) async {
    await _purpose(profileId, id);
    await _writePurpose(
      profileId,
      id,
      FlowPurposesCompanion(isActive: Value(active)),
    );
  }

  Future<void> _writePurpose(
    int profileId,
    int id,
    FlowPurposesCompanion values,
  ) =>
      (_db.update(_db.flowPurposes)
            ..where((p) => p.id.equals(id) & p.profileId.equals(profileId)))
          .write(values);

  Future<FlowPurposeRow> _purpose(int profileId, int id) async {
    final row =
        await (_db.select(_db.flowPurposes)
              ..where((p) => p.id.equals(id) & p.profileId.equals(profileId)))
            .getSingleOrNull();
    if (row == null) throw NotFoundException('Purpose not found.');
    return row;
  }

  Future<String> _freeName(int profileId, String name, {int? except}) async {
    final clean = name.trim();
    if (clean.isEmpty || clean.length > 40) {
      throw ValidationException('Enter a name of 1 to 40 characters.');
    }
    final rows = await (_db.select(
      _db.flowPurposes,
    )..where((p) => p.profileId.equals(profileId))).get();
    if (rows.any(
      (p) => p.id != except && p.name.toLowerCase() == clean.toLowerCase(),
    )) {
      throw DuplicateNameException('A purpose with this name already exists.');
    }
    return clean;
  }

  static String? _clean(String? s) {
    final t = s?.trim();
    return t == null || t.isEmpty ? null : t;
  }
}
