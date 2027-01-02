import 'package:drift/drift.dart';

// ---------------------------------------------------------------------------
// Schema v12: earnings and deductions. A stand-alone record of what a person
// earned (salary from each employer, business, interest...) and what was
// deducted. It touches no account, budget or transaction.
// ---------------------------------------------------------------------------

/// A book of entries: "Personal", "Company A", one month's salary... Keep one
/// or many.
@DataClassName('PaySheetRow')
class PaySheets extends Table {
  @override
  String get tableName => 'pay_sheets';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  TextColumn get name => text().withLength(min: 1, max: 60)();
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

/// A configurable type: Salary, Business, Tax...
@DataClassName('PayHeadRow')
class PayHeads extends Table {
  @override
  String get tableName => 'pay_heads';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  TextColumn get name => text().withLength(min: 1, max: 40)();
  BoolColumn get isDeduction => boolean().withDefault(const Constant(false))();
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

/// One earning or deduction; its head says which.
@DataClassName('PayEntryRow')
class PayEntries extends Table {
  @override
  String get tableName => 'pay_entries';

  IntColumn get id => integer().autoIncrement()();
  IntColumn get profileId => integer()();
  IntColumn get sheetId => integer()();
  IntColumn get headId => integer()();
  IntColumn get amountMinor => integer()();

  /// 'yyyy-MM-dd'
  TextColumn get entryDate => text()();

  /// Company, client, bank... or who a deduction went to.
  TextColumn get party => text().nullable()();
  TextColumn get note => text().nullable()();
  BoolColumn get isDeleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {profileId, id},
  ];

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (profile_id, sheet_id) REFERENCES pay_sheets (profile_id, id)',
    'FOREIGN KEY (profile_id, head_id) REFERENCES pay_heads (profile_id, id)',
    'CHECK (amount_minor > 0)',
  ];
}
