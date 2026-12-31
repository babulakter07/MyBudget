import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/l10n.dart';
import '../providers/ledger_providers.dart';
import 'account_ledger_tab.dart';
import 'budget_ledger_tab.dart';

/// Ledger tab body: Account Ledger / Budget Ledger. No Scaffold of its own.
class LedgerView extends ConsumerStatefulWidget {
  const LedgerView({super.key});

  @override
  ConsumerState<LedgerView> createState() => _LedgerViewState();
}

class _LedgerViewState extends ConsumerState<LedgerView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;

  /// The sub-tab last agreed between the controller and the provider.
  late int _known;

  @override
  void initState() {
    super.initState();
    _known = ref.read(ledgerSubTabProvider);
    _tabs = TabController(length: 2, vsync: this, initialIndex: _known)
      ..addListener(_remember);
  }

  void _remember() {
    if (_tabs.index == _known) return;
    _known = _tabs.index;
    ref.read(ledgerSubTabProvider.notifier).select(_known);
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wanted = ref.watch(ledgerSubTabProvider);
    if (wanted != _known) {
      // Another screen asked for a ledger. Move after this frame.
      _known = wanted;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _tabs.index = wanted;
      });
    }
    return Column(
      children: [
        TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: context.l10n.ledgerAccountTab),
            Tab(text: context.l10n.ledgerBudgetTab),
          ],
        ),
        Expanded(
          child: TabBarView(
            controller: _tabs,
            children: const [AccountLedgerTab(), BudgetLedgerTab()],
          ),
        ),
      ],
    );
  }
}
