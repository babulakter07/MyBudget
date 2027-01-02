import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../domain/pay_models.dart';
import '../providers/pay_providers.dart';
import 'head_dialog.dart';

/// Add, rename and hide the types of earnings and deductions.
class HeadListScreen extends ConsumerWidget {
  const HeadListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.trackerHeads)),
      body: ref
          .watch(payHeadsProvider)
          .when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorState(error: e),
            data: (list) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              children: [
                ..._section(context, ref, list, false),
                ..._section(context, ref, list, true),
              ],
            ),
          ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    WidgetRef ref,
    List<PayHead> all,
    bool deduction,
  ) {
    final l10n = context.l10n;
    return [
      DayHeader(deduction ? l10n.trackerDeduction : l10n.trackerAdd),
      for (final h in all.where((h) => h.isDeduction == deduction))
        ListTile(
          title: Text(h.name),
          subtitle: Text(
            h.isActive ? l10n.trackerActive : l10n.trackerInactive,
          ),
          onTap: () =>
              showHeadDialog(context, isDeduction: deduction, existing: h),
          trailing: Switch(
            value: h.isActive,
            onChanged: (active) {
              final pid = ref.read(activeProfileIdProvider);
              if (pid == null) return;
              ref.read(payRepositoryProvider).setHeadActive(pid, h.id, active);
            },
          ),
        ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          onPressed: () => showHeadDialog(context, isDeduction: deduction),
          icon: const Icon(Icons.add),
          label: Text(
            deduction ? l10n.trackerNewDeduction : l10n.trackerNewEarning,
          ),
        ),
      ),
    ];
  }
}
