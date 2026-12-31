/// One-tap date ranges shared by the range report and the account ledger.
library;

import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/l10n.dart';
import 'report_widgets.dart';

enum PeriodPreset { thisMonth, lastMonth, last3Months, thisYear }

/// Inclusive ('yyyy-MM-dd', 'yyyy-MM-dd') bounds of [preset] around [today].
(String, String) periodRange(PeriodPreset preset, DateTime today) {
  final y = today.year, m = today.month;
  (String, String) months(int first, int last) {
    final a = DateTime(y, first), b = DateTime(y, last);
    return (monthStartKey(a.year, a.month), monthEndKey(b.year, b.month));
  }

  return switch (preset) {
    PeriodPreset.thisMonth => months(m, m),
    PeriodPreset.lastMonth => months(m - 1, m - 1),
    PeriodPreset.last3Months => months(m - 2, m),
    PeriodPreset.thisYear => months(1, 12),
  };
}

/// "5 Mar 2026" in the app language; the key itself if it is not a date.
String friendlyDate(AppLocalizations l, String key) {
  if (!isValidDateKey(key)) return key;
  final d = parseDateKey(key);
  return '${d.day} ${localMonthShort(l, d.month)} ${d.year}';
}

/// Preset chips plus a chip that shows, and picks, any other range.
class PeriodChips extends StatelessWidget {
  const PeriodChips({
    super.key,
    required this.from,
    required this.to,
    required this.today,
    required this.onSelected,
    required this.onCustom,
  });
  final String from;
  final String to;
  final DateTime today;
  final void Function(String from, String to) onSelected;
  final VoidCallback onCustom;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final labels = {
      PeriodPreset.thisMonth: l.reportsPeriodThisMonth,
      PeriodPreset.lastMonth: l.reportsPeriodLastMonth,
      PeriodPreset.last3Months: l.reportsPeriodLast3Months,
      PeriodPreset.thisYear: l.reportsPeriodThisYear,
    };
    PeriodPreset? active;
    for (final p in PeriodPreset.values) {
      if (periodRange(p, today) == (from, to)) {
        active = p;
        break;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in PeriodPreset.values)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(labels[p]!),
                    selected: p == active,
                    onSelected: (_) {
                      final range = periodRange(p, today);
                      onSelected(range.$1, range.$2);
                    },
                  ),
                ),
              ChoiceChip(
                label: Text(l.reportsPeriodCustom),
                selected: active == null,
                onSelected: (_) => onCustom(),
              ),
            ],
          ),
        ),
        InkWell(
          onTap: onCustom,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.date_range, size: 18),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    l.reportsRangeFromTo(
                      friendlyDate(l, from),
                      friendlyDate(l, to),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
