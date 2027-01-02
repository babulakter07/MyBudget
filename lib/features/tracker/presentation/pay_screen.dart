import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';
import 'pay_totals_row.dart';
import 'sheet_dialog.dart';

/// The list of pay sheets, with each one's balance.
class PayScreen extends ConsumerWidget {
  const PayScreen({super.key});

  Future<void> _newSheet(BuildContext context) async {
    final id = await showSheetDialog(context);
    if (id != null && context.mounted) context.push('/tracker/sheet/$id');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final entries = ref.watch(payEntriesProvider).value ?? const <PayEntry>[];

    Widget tile(String title, String route, Iterable<PayEntry> of) => Card(
      child: InkWell(
        onTap: () => context.push(route),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleMedium),
              PayTotalsRow(PayTotals(of)),
            ],
          ),
        ),
      ),
    );
    Widget sheetTile(PaySheet s) => tile(
      s.name,
      '/tracker/sheet/${s.id}',
      entries.where((e) => e.sheetId == s.id),
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.trackerTitle),
        actions: [
          IconButton(
            tooltip: l10n.trackerHeads,
            icon: const Icon(Icons.label_outline),
            onPressed: () => context.push('/tracker/heads'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _newSheet(context),
        icon: const Icon(Icons.add),
        label: Text(l10n.trackerNewSheet),
      ),
      body: ref
          .watch(paySheetsProvider)
          .when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorState(error: e),
            data: (sheets) {
              if (sheets.isEmpty) {
                return EmptyState(
                  message: l10n.trackerNoSheets,
                  icon: Icons.payments_outlined,
                );
              }
              final inactive = [
                for (final s in sheets)
                  if (!s.isActive) s,
              ];
              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  if (sheets.length > 1)
                    tile(l10n.trackerAllSheets, '/tracker/all', entries),
                  for (final s in sheets)
                    if (s.isActive) sheetTile(s),
                  if (inactive.isNotEmpty)
                    SectionCard(
                      id: 'pay-inactive',
                      title: l10n.trackerInactiveSheets,
                      icon: Icons.archive_outlined,
                      children: [for (final s in inactive) sheetTile(s)],
                    ),
                ],
              );
            },
          ),
    );
  }
}
