import 'package:drift/drift.dart';

// ---------------------------------------------------------------------------
// Schema v11: salary tracker. It follows one income transaction and lists where
// that money went. A spending line only LINKS to a real expense or transfer
// (amount, date and note live there, so they can never disagree). A "set aside"
// line is the tracker's own record and touches no account or budget.
// ---------------------------------------------------------------------------

/// Who or what money goes to: Mother, Rent, Budget...
@DataClassName('FlowPurposeRow')
class FlowPurposes extends Table {
  @override
  String get tableName => 'flow_purposes';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  TextColumn get name => text().withLength(min: 1, max: 40)();

  /// True: only marks money as set aside. False: money that is spent or moved.
  BoolColumn get isSetAside => boolean().withDefault(const Constant(false))();
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {profileId, id},
  ];

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (profile_id) REFERENCES financial_profiles (id)',
  ];
}

/// One tracked income.
@DataClassName('FlowTrackerRow')
class FlowTrackers extends Table {
  @override
  String get tableName => 'flow_trackers';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  IntColumn get incomeTransactionId => integer()();

  /// False once the user stops tracking it (the lines are kept).
  BoolColumn get isActive => boolean().withDefault(const Constant(true))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {profileId, id},
    {profileId, incomeTransactionId},
  ];

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (profile_id, income_transaction_id) REFERENCES financial_transactions (profile_id, id)',
  ];
}

@DataClassName('FlowEntryRow')
class FlowEntries extends Table {
  @override
  String get tableName => 'flow_entries';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  IntColumn get trackerId => integer()();
  IntColumn get purposeId => integer()();

  /// The real expense or transfer; null for a set-aside line.
  IntColumn get transactionId => integer().nullable()();

  /// Set-aside lines only.
  IntColumn get amountMinor => integer().nullable()();
  TextColumn get entryDate => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {profileId, id},
  ];

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (profile_id, tracker_id) REFERENCES flow_trackers (profile_id, id)',
    'FOREIGN KEY (profile_id, purpose_id) REFERENCES flow_purposes (profile_id, id)',
    'FOREIGN KEY (profile_id, transaction_id) REFERENCES financial_transactions (profile_id, id)',
    'CHECK ((transaction_id IS NULL AND amount_minor IS NOT NULL AND amount_minor > 0 AND entry_date IS NOT NULL) '
        'OR (transaction_id IS NOT NULL AND amount_minor IS NULL AND entry_date IS NULL))',
  ];
}
