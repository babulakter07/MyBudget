import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../providers/ledger_providers.dart';

/// Switches the ledgers between the list and the full table.
class LedgerViewToggle extends ConsumerWidget {
  const LedgerViewToggle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final asTable = ref.watch(ledgerTableViewProvider);
    return IconButton(
      tooltip: asTable ? l.ledgerShowList : l.ledgerShowTable,
      icon: Icon(
        asTable ? Icons.view_agenda_outlined : Icons.table_chart_outlined,
      ),
      onPressed: () => ref.read(ledgerTableViewProvider.notifier).toggle(),
    );
  }
}
