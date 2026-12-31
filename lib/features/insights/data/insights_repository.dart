import 'package:drift/drift.dart';

import '../../../core/database/app_database.dart';
import '../../../core/utils/budget_month.dart';
import '../../../core/utils/date_keys.dart';
import '../domain/insights_calculations.dart';
import '../domain/insights_models.dart';

/// Read-only spending insights. Every query filters `profile_id` and
/// (for transactions) `is_deleted = 0`. Only `expense` rows feed the spending
/// insights; income is used solely for the savings rate.
class InsightsRepository {
  InsightsRepository(this._db);
  final AppDatabase _db;

  static const _uncategorized = 'Uncategorized';

  /// Re-emits whenever transactions, budgets, recurring rules or categories
  /// change.
  Stream<Insights> watchInsights(
    int profileId,
    int year,
    int month, {
    required DateTime now,
  }) {
    return _db
        .customSelect(
          'SELECT 1',
          readsFrom: {
            _db.financialTransactions,
            _db.monthlyBudgets,
            _db.recurringRules,
            _db.categories,
            _db.financialProfiles,
          },
        )
        .watch()
        .asyncMap((_) => compute(profileId, year, month, now: now));
  }

  /// Computes the insights for [year]/[month]; [now] supplies "today".
  Future<Insights> compute(
    int profileId,
    int year,
    int month, {
    required DateTime now,
  }) async {
    final key = monthKey(year, month);
    final profile = await (_db.select(
      _db.financialProfiles,
    )..where((p) => p.id.equals(profileId))).getSingleOrNull();
    final isCurrent =
        BudgetMonth.currentFor(now, profile?.currentBudgetMonth) ==
        DateTime(year, month);
    final today = DateTime(now.year, now.month, now.day);

    final cur = await _categoryTotals(profileId, key);
    final prv = await _categoryTotals(profileId, BudgetMonth.shift(key, -1));
    final comparison = MonthComparison(
      currentMinor: cur.values.fold(0, (a, b) => a + b.minor),
      previousMinor: prv.values.fold(0, (a, b) => a + b.minor),
      categories: InsightsCalculations.categoryDeltas(cur, prv),
    );

    final income = await _sum(profileId, 'income', key);

    return Insights(
      year: year,
      month: month,
      isCurrentMonth: isCurrent,
      comparison: comparison,
      unusual: await _unusual(profileId, key),
      forecast: isCurrent
          ? await _forecast(profileId, year, month, today)
          : null,
      weekdays: await _weekdays(
        profileId,
        year,
        month,
        monthEndKey(year, month),
        today,
        isCurrent,
      ),
      topItems: await _topItems(profileId, key),
      savings: SavingsRate(
        incomeMinor: income,
        expenseMinor: comparison.currentMinor,
      ),
    );
  }

  Future<int> _sum(int profileId, String type, String budgetMonth) async {
    final r = await _db
        .customSelect(
          '''
SELECT COALESCE(SUM(amount_minor), 0) AS s FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = ?2
  AND ${BudgetMonth.sql} = ?3
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(type),
            Variable<String>(budgetMonth),
          ],
        )
        .getSingle();
    return r.read<int>('s');
  }

  Future<Map<int?, ({String name, int minor})>> _categoryTotals(
    int profileId,
    String budgetMonth,
  ) async {
    final rows = await _db
        .customSelect(
          '''
SELECT t.category_id AS cid,
       COALESCE(c.name, MAX(t.category_name_snapshot), ?3) AS name,
       SUM(t.amount_minor) AS total
FROM financial_transactions t
LEFT JOIN categories c ON c.id = t.category_id AND c.profile_id = t.profile_id
WHERE t.profile_id = ?1 AND t.is_deleted = 0 AND t.type = 'expense'
  AND ${BudgetMonth.sqlFor('t')} = ?2
GROUP BY t.category_id
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(budgetMonth),
            const Variable<String>(_uncategorized),
          ],
        )
        .get();
    return {
      for (final r in rows)
        r.readNullable<int>('cid'): (
          name: r.read<String>('name'),
          minor: r.read<int>('total'),
        ),
    };
  }

  /// Transactions this month above mean + 2*stddev (population) of the same
  /// category's expenses over the previous 6 full months; categories need at
  /// least [InsightsCalculations.minOutlierSamples] historical samples.
  /// Top 5 by excess over the mean.
  Future<List<UnusualTransaction>> _unusual(int profileId, String key) async {
    final hist = await _db
        .customSelect(
          '''
SELECT category_id AS cid, COUNT(*) AS n, SUM(amount_minor) AS s,
       SUM(amount_minor * amount_minor) AS sq
FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = 'expense'
  AND ${BudgetMonth.sql} BETWEEN ?2 AND ?3
GROUP BY category_id
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(BudgetMonth.shift(key, -6)),
            Variable<String>(BudgetMonth.shift(key, -1)),
          ],
        )
        .get();
    final stats = {
      for (final r in hist)
        r.readNullable<int>('cid'): (
          n: r.read<int>('n'),
          sum: r.read<int>('s'),
          sq: r.read<int>('sq'),
        ),
    };
    if (stats.isEmpty) return const [];

    final rows = await _db
        .customSelect(
          '''
SELECT t.id AS id, t.txn_date AS d, t.title AS title, t.amount_minor AS amt,
       t.category_id AS cid,
       COALESCE(c.name, t.category_name_snapshot, ?3) AS cname
FROM financial_transactions t
LEFT JOIN categories c ON c.id = t.category_id AND c.profile_id = t.profile_id
WHERE t.profile_id = ?1 AND t.is_deleted = 0 AND t.type = 'expense'
  AND ${BudgetMonth.sqlFor('t')} = ?2
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(key),
            const Variable<String>(_uncategorized),
          ],
        )
        .get();

    final out = <UnusualTransaction>[];
    for (final r in rows) {
      final st = stats[r.readNullable<int>('cid')];
      if (st == null) continue;
      final amt = r.read<int>('amt');
      if (!InsightsCalculations.isOutlier(amt, st.n, st.sum, st.sq)) continue;
      out.add(
        UnusualTransaction(
          transactionId: r.read<int>('id'),
          date: r.read<String>('d'),
          title: r.readNullable<String>('title'),
          categoryName: r.read<String>('cname'),
          amountMinor: amt,
          usualMinor: InsightsCalculations.mean(st.n, st.sum),
        ),
      );
    }
    out.sort((a, b) {
      final c = b.excessMinor.compareTo(a.excessMinor);
      return c != 0 ? c : b.transactionId.compareTo(a.transactionId);
    });
    return out.take(5).toList();
  }

  Future<Forecast> _forecast(
    int profileId,
    int year,
    int month,
    DateTime today,
  ) async {
    final todayKey = dateKey(today);
    // Counted in this budget month and already spent by today. Such spending
    // can be dated before the month starts.
    final soFar = await _db
        .customSelect(
          '''
SELECT COALESCE(SUM(amount_minor), 0) AS s, MIN(txn_date) AS first
FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = 'expense'
  AND ${BudgetMonth.sql} = ?2 AND txn_date <= ?3
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(monthKey(year, month)),
            Variable<String>(todayKey),
          ],
        )
        .getSingle();
    final spent = soFar.read<int>('s');
    // The daily pace is what was actually spent in the last 14 days.
    final recent = await _db
        .customSelect(
          r'''
SELECT COALESCE(SUM(amount_minor), 0) AS s FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = 'expense'
  AND txn_date >= ?2 AND txn_date <= ?3
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(
              dateKey(DateTime(today.year, today.month, today.day - 13)),
            ),
            Variable<String>(todayKey),
          ],
        )
        .getSingle();
    final last14 = recent.read<int>('s');
    // The month's spending starts at its 1st, or earlier when some of it was
    // paid before (or today, when the month has not started yet).
    var spanStart = DateTime(year, month);
    final first = soFar.read<String?>('first');
    for (final d in [if (first != null) parseDateKey(first), today]) {
      if (d.isBefore(spanStart)) spanStart = d;
    }
    int days(DateTime to) =>
        DateTime.utc(to.year, to.month, to.day)
            .difference(
              DateTime.utc(spanStart.year, spanStart.month, spanStart.day),
            )
            .inDays +
        1;
    final budgetRow = await _db
        .customSelect(
          r'''
SELECT COALESCE(SUM(total_budget_minor), 0) AS b FROM monthly_budgets
WHERE profile_id = ?1 AND year = ?2 AND month = ?3
''',
          variables: [
            Variable<int>(profileId),
            Variable<int>(year),
            Variable<int>(month),
          ],
        )
        .getSingle();

    final rules = await _db
        .customSelect(
          r'''
SELECT amount_minor, frequency, interval_count, start_date, end_date,
       next_due_date
FROM recurring_rules
WHERE profile_id = ?1 AND is_active = 1 AND type = 'expense'
''',
          variables: [Variable<int>(profileId)],
        )
        .get();
    var recurring = 0;
    for (final r in rules) {
      final n = InsightsCalculations.occurrencesInMonth(
        frequency: r.read<String>('frequency'),
        interval: r.read<int>('interval_count'),
        startDate: r.read<String>('start_date'),
        nextDue: r.read<String>('next_due_date'),
        endDate: r.readNullable<String>('end_date'),
        monthStart: dateKey(spanStart),
        monthEnd: monthEndKey(year, month),
      );
      recurring += n * r.read<int>('amount_minor');
    }

    return InsightsCalculations.forecast(
      spentSoFarMinor: spent,
      last14Minor: last14,
      daysElapsed: days(today),
      daysInThisMonth: days(DateTime(year, month + 1, 0)),
      recurringRemainingMinor: recurring,
      budgetMinor: budgetRow.read<int>('b'),
    );
  }

  /// Expense totals per weekday over the 90 days ending at today (current
  /// month) or at the month end (other months, capped at today).
  Future<List<WeekdayBucket>> _weekdays(
    int profileId,
    int year,
    int month,
    String monthEnd,
    DateTime today,
    bool isCurrent,
  ) async {
    var anchor = parseDateKey(monthEnd);
    if (isCurrent || anchor.isAfter(today)) anchor = today;
    final from = DateTime(anchor.year, anchor.month, anchor.day - 89);
    final rows = await _db
        .customSelect(
          r'''
SELECT CAST(strftime('%w', txn_date) AS INTEGER) AS dow,
       SUM(amount_minor) AS total
FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = 'expense'
  AND txn_date >= ?2 AND txn_date <= ?3
GROUP BY dow
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(dateKey(from)),
            Variable<String>(dateKey(anchor)),
          ],
        )
        .get();
    final totals = List<int>.filled(8, 0);
    for (final r in rows) {
      final dow = r.read<int>('dow');
      totals[dow == 0 ? 7 : dow] = r.read<int>('total');
    }
    return [
      for (var w = 1; w <= 7; w++)
        WeekdayBucket(weekday: w, totalMinor: totals[w]),
    ];
  }

  /// Top 5 cost items (falling back to title, then category) by total.
  Future<List<TopItem>> _topItems(int profileId, String budgetMonth) async {
    final rows = await _db
        .customSelect(
          '''
SELECT COALESCE(NULLIF(TRIM(cost_item_name_snapshot), ''),
                NULLIF(TRIM(title), ''),
                category_name_snapshot, ?3) AS name,
       SUM(amount_minor) AS total
FROM financial_transactions
WHERE profile_id = ?1 AND is_deleted = 0 AND type = 'expense'
  AND ${BudgetMonth.sql} = ?2
GROUP BY name
ORDER BY total DESC, name ASC
LIMIT 5
''',
          variables: [
            Variable<int>(profileId),
            Variable<String>(budgetMonth),
            const Variable<String>(_uncategorized),
          ],
        )
        .get();
    return [
      for (final r in rows)
        TopItem(name: r.read<String>('name'), totalMinor: r.read<int>('total')),
    ];
  }
}
