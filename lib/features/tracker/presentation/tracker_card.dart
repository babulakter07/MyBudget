import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/money.dart';
import '../../../l10n/l10n.dart';
import '../domain/tracker_models.dart';
import '../providers/tracker_providers.dart';

/// One tracked income with what is left of it.
class TrackerTile extends StatelessWidget {
  const TrackerTile(this.tracker, {super.key});
  final TrackerSummary tracker;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final over = tracker.remainingMinor < 0;
    final title = tracker.title.isEmpty ? l10n.trackerIncome : tracker.title;
    return Card(
      child: InkWell(
        onTap: () => context.push('/tracker/${tracker.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$title · ${tracker.date}',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${l10n.trackerRemaining}: '
                '${formatMinor(tracker.remainingMinor)}',
                style: theme.textTheme.titleLarge?.copyWith(
                  color: over ? theme.colorScheme.error : null,
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: tracker.receivedMinor <= 0
                    ? 0
                    : (tracker.usedMinor / tracker.receivedMinor)
                          .clamp(0, 1)
                          .toDouble(),
                color: over ? theme.colorScheme.error : null,
              ),
              const SizedBox(height: 4),
              Text(
                '${l10n.trackerUsed}: ${formatMinor(tracker.usedMinor)} / '
                '${formatMinor(tracker.receivedMinor)}',
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dashboard shortcut: the newest tracked income, else a way to start.
class TrackerCard extends ConsumerWidget {
  const TrackerCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(trackerListProvider).value?.firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: latest != null
          ? TrackerTile(latest)
          : Card(
              child: ListTile(
                leading: const Icon(Icons.route_outlined),
                title: Text(context.l10n.trackerTitle),
                subtitle: Text(context.l10n.trackerAdd),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.push('/tracker'),
              ),
            ),
    );
  }
}
