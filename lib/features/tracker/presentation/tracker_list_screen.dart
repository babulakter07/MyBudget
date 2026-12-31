import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../providers/tracker_providers.dart';
import 'tracker_card.dart';

class TrackerListScreen extends ConsumerWidget {
  const TrackerListScreen({super.key});

  Future<void> _choose(BuildContext context, WidgetRef ref) async {
    final id = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (_) => const _IncomePicker(),
    );
    final pid = ref.read(activeProfileIdProvider);
    if (id == null || pid == null) return;
    try {
      final tracker = await ref.read(trackerRepositoryProvider).track(pid, id);
      if (context.mounted) context.push('/tracker/$tracker');
    } on AppException catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.trackerTitle),
        actions: [
          IconButton(
            tooltip: l10n.trackerPurposes,
            icon: const Icon(Icons.label_outline),
            onPressed: () => context.push('/tracker/purposes'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _choose(context, ref),
        icon: const Icon(Icons.add),
        label: Text(l10n.trackerAdd),
      ),
      body: ref
          .watch(trackerListProvider)
          .when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorState(error: e),
            data: (list) => list.isEmpty
                ? EmptyState(
                    message: l10n.trackerEmpty,
                    icon: Icons.route_outlined,
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                    children: [for (final t in list) TrackerTile(t)],
                  ),
          ),
    );
  }
}

class _IncomePicker extends ConsumerWidget {
  const _IncomePicker();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final incomes = ref.watch(trackableIncomesProvider).value;
    if (incomes == null) {
      return const SizedBox(height: 160, child: LoadingView());
    }
    if (incomes.isEmpty) {
      return SizedBox(
        height: 220,
        child: EmptyState(message: l10n.trackerNoIncome),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            l10n.trackerChooseIncome,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final i in incomes)
          ListTile(
            leading: const Icon(Icons.south_west),
            title: Text(i.title.isEmpty ? l10n.trackerIncome : i.title),
            subtitle: Text(i.date),
            trailing: Text(formatMinor(i.amountMinor)),
            onTap: () => Navigator.of(context).pop(i.transactionId),
          ),
      ],
    );
  }
}
