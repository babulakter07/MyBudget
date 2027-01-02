import 'package:material_ui/material_ui.dart';

import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../l10n/l10n.dart';
import '../domain/pay_models.dart';

/// Add, deduction and balance, side by side.
class PayTotalsRow extends StatelessWidget {
  const PayTotalsRow(this.totals, {super.key});
  final PayTotals totals;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return StatRow(
      tiles: [
        StatTile(
          label: l10n.trackerAdd,
          value: formatMinor(totals.earningMinor),
        ),
        StatTile(
          label: l10n.trackerDeduction,
          value: formatMinor(totals.deductionMinor),
        ),
        StatTile(
          label: l10n.trackerBalance,
          value: formatMinor(totals.netMinor),
          color: totals.netMinor < 0 ? scheme.error : scheme.primary,
        ),
      ],
    );
  }
}
