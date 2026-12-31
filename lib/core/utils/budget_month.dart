import 'date_keys.dart';

/// The BUDGET MONTH ('yyyy-MM') of an expense or income: the month whose
/// budget and reports it counts in. It is independent of the transaction date
/// (salary received on 25 November can pay for December). Account balances
/// and ledgers always use the date.
abstract final class BudgetMonth {
  /// SQL for the budget month of a `financial_transactions` row. Rows saved
  /// without one (all rows before schema v10) count in the month of the date.
  static const sql = 'COALESCE(budget_month, substr(txn_date, 1, 7))';

  /// [sql] for a query that aliases the table.
  static String sqlFor(String alias) =>
      'COALESCE($alias.budget_month, substr($alias.txn_date, 1, 7))';

  static final _format = RegExp(r'^(\d{4})-(0[1-9]|1[0-2])$');

  static bool isValid(String key) => _format.hasMatch(key);

  /// The calendar month of [date].
  static String of(DateTime date) => monthKey(date.year, date.month);

  /// Day 1 of the month [key]. Throws [FormatException] when invalid.
  static DateTime parse(String key) {
    final m = _format.firstMatch(key);
    if (m == null) throw FormatException('Invalid budget month: $key');
    return DateTime(int.parse(m[1]!), int.parse(m[2]!));
  }

  /// [key] moved by [months].
  static String shift(String key, int months) {
    final d = parse(key);
    return of(DateTime(d.year, d.month + months));
  }

  /// Whole months from [from] to [to].
  static int distance(String from, String to) {
    final a = parse(from), b = parse(to);
    return (b.year - a.year) * 12 + b.month - a.month;
  }

  /// Default budget month for an entry dated [date], given the profile's
  /// "current budget month" setting.
  ///
  /// The setting moves entries of the month just before it forward into it
  /// (late November spending into December). Every other date keeps its own
  /// month, so a setting nobody updated can never pull January into December.
  static String resolve(DateTime date, String? current) {
    final own = of(date);
    return current != null && isValid(current) && shift(own, 1) == current
        ? current
        : own;
  }

  /// The budget month screens open on at [now], as day 1.
  static DateTime currentFor(DateTime now, String? current) =>
      parse(resolve(now, current));
}
