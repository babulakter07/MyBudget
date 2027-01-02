/// A book of entries. One can hold everything, or each source can have its own.
class PaySheet {
  const PaySheet({
    required this.id,
    required this.name,
    required this.isActive,
  });

  final int id;
  final String name;
  final bool isActive;
}

/// A configurable type of earning or deduction.
class PayHead {
  const PayHead({
    required this.id,
    required this.name,
    required this.isDeduction,
    required this.isActive,
  });

  final int id;
  final String name;
  final bool isDeduction;
  final bool isActive;
}

class PayEntry {
  const PayEntry({
    required this.id,
    required this.sheetId,
    required this.sheetName,
    required this.headId,
    required this.headName,
    required this.isDeduction,
    required this.amountMinor,
    required this.date,
    this.party,
    this.note,
  });

  final int id;
  final int sheetId;
  final String sheetName;
  final int headId;
  final String headName;
  final bool isDeduction;
  final int amountMinor;

  /// 'yyyy-MM-dd'
  final String date;

  /// Company, client, bank... or who a deduction went to.
  final String? party;
  final String? note;
}

/// A calendar month, a calendar year, or everything.
enum PayRange { month, year, all }

class PayPeriod {
  const PayPeriod(this.range, this.year, this.month);
  PayPeriod.monthOf(DateTime d) : this(PayRange.month, d.year, d.month);

  final PayRange range;
  final int year;
  final int month;

  /// Date-key prefix of the entries inside the period.
  String get prefix => switch (range) {
    PayRange.month => '$year-${month.toString().padLeft(2, '0')}',
    PayRange.year => '$year',
    PayRange.all => '',
  };

  bool contains(String date) => date.startsWith(prefix);

  PayPeriod withRange(PayRange r) => PayPeriod(r, year, month);

  PayPeriod shift(int step) {
    if (range == PayRange.year) return PayPeriod(range, year + step, month);
    final d = DateTime(year, month + step);
    return PayPeriod(range, d.year, d.month);
  }
}

/// Totals of a set of entries.
class PayTotals {
  PayTotals(Iterable<PayEntry> entries) {
    for (final e in entries) {
      if (e.isDeduction) {
        deductionMinor += e.amountMinor;
      } else {
        earningMinor += e.amountMinor;
      }
    }
  }

  int earningMinor = 0;
  int deductionMinor = 0;

  int get netMinor => earningMinor - deductionMinor;
}

/// Sums [entries] by [key], biggest first. Entries with a null key are left out.
/// Keys that differ only in letter case are the same.
List<MapEntry<String, int>> sumBy(
  Iterable<PayEntry> entries,
  String? Function(PayEntry) key,
) {
  final labels = <String, String>{};
  final sums = <String, int>{};
  for (final e in entries) {
    final k = key(e);
    if (k == null) continue;
    final low = k.toLowerCase();
    labels.putIfAbsent(low, () => k);
    sums[low] = (sums[low] ?? 0) + e.amountMinor;
  }
  return [for (final s in sums.entries) MapEntry(labels[s.key]!, s.value)]
    ..sort((a, b) => b.value.compareTo(a.value));
}
