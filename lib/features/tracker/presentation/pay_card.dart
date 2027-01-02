import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';
import 'pay_totals_row.dart';

/// Dashboard shortcut: this month's totals, else a way to start.
class PayCard extends ConsumerWidget {
  const PayCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(payEntriesProvider).value ?? const <PayEntry>[];
    if (all.isEmpty) {
      return Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: const Icon(Icons.payments_outlined),
          title: Text(context.l10n.trackerTitle),
          subtitle: Text(context.l10n.trackerNewSheet),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/tracker'),
        ),
      );
    }
    final month = PayPeriod.monthOf(DateTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: () => context.push('/tracker'),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(
                context.l10n.trackerThisMonth,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              PayTotalsRow(PayTotals(all.where((e) => month.contains(e.date)))),
            ],
          ),
        ),
      ),
    );
  }
}
