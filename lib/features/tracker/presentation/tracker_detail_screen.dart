import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/tracker_models.dart';
import '../providers/tracker_providers.dart';
import 'entry_sheet.dart';

class TrackerDetailScreen extends ConsumerWidget {
  const TrackerDetailScreen({super.key, required this.trackerId});
  final int trackerId;

  Future<void> _stop(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l10n.trackerStop,
      message: l10n.trackerStopMessage,
    );
    final pid = ref.read(activeProfileIdProvider);
    if (!ok || pid == null) return;
    await ref.read(trackerRepositoryProvider).stopTracking(pid, trackerId);
    if (context.mounted) context.pop();
  }

  Future<void> _remove(
    BuildContext context,
    WidgetRef ref,
    TrackerEntry entry,
  ) async {
    final l10n = context.l10n;
    final ok = await showConfirmDialog(
      context,
      title: l10n.trackerRemoveTitle,
      message: entry.isSetAside
          ? l10n.trackerRemoveSetAside
          : l10n.trackerRemoveLinked,
    );
    final pid = ref.read(activeProfileIdProvider);
    if (!ok || pid == null) return;
    await ref.read(trackerRepositoryProvider).removeEntry(pid, entry.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final async = ref.watch(trackerProvider(trackerId));
    final tracker = async.value;
    final entries =
        ref.watch(trackerEntriesProvider(trackerId)).value ?? const [];

    final byPurpose = <String, int>{};
    for (final e in entries) {
      byPurpose[e.purposeName] =
          (byPurpose[e.purposeName] ?? 0) + e.amountMinor;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.trackerTitle),
        actions: [
          if (tracker != null)
            IconButton(
              tooltip: l10n.trackerStop,
              icon: const Icon(Icons.visibility_off_outlined),
              onPressed: () => _stop(context, ref),
            ),
        ],
      ),
      floatingActionButton: tracker == null
          ? null
          : FloatingActionButton.extended(
              onPressed: () => showEntrySheet(context, tracker),
              icon: const Icon(Icons.add),
              label: Text(l10n.trackerAddEntry),
            ),
      body: async.when(
        loading: () => const LoadingView(),
        error: (e, _) => ErrorState(error: e),
        data: (t) => t == null
            ? EmptyState(message: l10n.trackerNotFound)
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children: [
                          Text(
                            '${t.title.isEmpty ? l10n.trackerIncome : t.title}'
                            ' · ${t.date} · ${t.accountName}',
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                          StatRow(
                            tiles: [
                              StatTile(
                                label: l10n.trackerReceived,
                                value: formatMinor(t.receivedMinor),
                              ),
                              StatTile(
                                label: l10n.trackerUsed,
                                value: formatMinor(t.usedMinor),
                              ),
                              StatTile(
                                label: l10n.trackerRemaining,
                                value: formatMinor(t.remainingMinor),
                                color: t.remainingMinor < 0
                                    ? theme.colorScheme.error
                                    : theme.colorScheme.primary,
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          UsageBar(used: t.usedMinor, limit: t.receivedMinor),
                        ],
                      ),
                    ),
                  ),
                  if (byPurpose.isNotEmpty)
                    SectionCard(
                      id: 'tracker-purposes',
                      title: l10n.trackerByPurpose,
                      icon: Icons.label_outline,
                      initiallyExpanded: true,
                      children: [
                        for (final p in byPurpose.entries)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Row(
                              children: [
                                Expanded(child: Text(p.key)),
                                Text(formatMinor(p.value)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  DayHeader(l10n.trackerEntries),
                  if (entries.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        l10n.trackerNoEntries,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ..._rows(context, ref, t, entries),
                ],
              ),
      ),
    );
  }

  /// Entries in date order, each with what was left after it.
  List<Widget> _rows(
    BuildContext context,
    WidgetRef ref,
    TrackerSummary t,
    List<TrackerEntry> entries,
  ) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    var left = t.receivedMinor;
    final rows = <Widget>[];
    for (final e in entries) {
      left -= e.amountMinor;
      final detail = [
        e.date,
        if (e.isSetAside) l10n.trackerSetAside,
        if (e.isTransfer) l10n.trackerMoved,
        ?e.note,
      ].join(' · ');
      rows.add(
        Card(
          child: ListTile(
            title: Text(e.purposeName),
            subtitle: Text(
              '$detail\n${l10n.trackerRemaining}: ${formatMinor(left)}',
            ),
            isThreeLine: true,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  formatMinor(e.amountMinor),
                  style: theme.textTheme.titleMedium,
                ),
                IconButton(
                  tooltip: l10n.trackerRemoveTitle,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _remove(context, ref, e),
                ),
              ],
            ),
            onTap: () {
              final txn = e.transactionId;
              if (txn == null) {
                showEntrySheet(context, t, existing: e);
              } else {
                context.push('/transactions/$txn');
              }
            },
          ),
        ),
      );
    }
    return rows;
  }
}
