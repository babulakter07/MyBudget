import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../providers/tracker_providers.dart';
import 'purpose_dialog.dart';

/// Add, rename and hide the purposes money can go to.
class PurposeListScreen extends ConsumerWidget {
  const PurposeListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.trackerPurposes)),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.trackerNewPurpose,
        onPressed: () => showPurposeDialog(context),
        child: const Icon(Icons.add),
      ),
      body: ref
          .watch(flowPurposesProvider)
          .when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorState(error: e),
            data: (list) => list.isEmpty
                ? EmptyState(
                    message: l10n.trackerNoPurposes,
                    icon: Icons.label_outline,
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 96),
                    children: [
                      for (final p in list)
                        ListTile(
                          title: Text(p.name),
                          subtitle: Text(
                            [
                              p.isSetAside
                                  ? l10n.trackerSetAside
                                  : l10n.trackerSpent,
                              if (!p.isActive) l10n.trackerHidden,
                            ].join(' · '),
                          ),
                          onTap: () => showPurposeDialog(context, existing: p),
                          trailing: TextButton(
                            onPressed: () {
                              final pid = ref.read(activeProfileIdProvider);
                              if (pid == null) return;
                              ref
                                  .read(trackerRepositoryProvider)
                                  .setPurposeActive(pid, p.id, !p.isActive);
                            },
                            child: Text(
                              p.isActive ? l10n.trackerHide : l10n.trackerShow,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
