import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../reports/presentation/period_presets.dart';
import '../domain/ledger_models.dart';
import '../providers/ledger_providers.dart';
import 'ledger_table.dart';
import 'ledger_view_toggle.dart';
import 'period_pickers.dart';

class BudgetLedgerTab extends ConsumerWidget {
  const BudgetLedgerTab({super.key});

  static List<LedgerColumn> _columns(AppLocalizations l) => [
    LedgerColumn(l.ledgerColDate, 96),
    LedgerColumn(l.ledgerColCostItem, 170),
    LedgerColumn(l.ledgerColCategory, 140),
    LedgerColumn(l.ledgerColExpense, 110, numeric: true),
    LedgerColumn(l.ledgerColRemainingBudget, 150, numeric: true),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final month = ref.watch(budgetLedgerMonthProvider);
    final notifier = ref.read(budgetLedgerMonthProvider.notifier);
    final ledgerAsync = ref.watch(budgetLedgerProvider);
    final asTable = ref.watch(ledgerTableViewProvider);

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: context.l10n.ledgerPreviousMonth,
                icon: const Icon(Icons.chevron_left),
                onPressed: () =>
                    notifier.set(DateTime(month.year, month.month - 1)),
              ),
              TextButton(
                onPressed: () async {
                  final picked = await showMonthYearPicker(
                    context,
                    initial: month,
                  );
                  if (picked != null) notifier.set(picked);
                },
                child: Text(monthLabel(month)),
              ),
              IconButton(
                tooltip: context.l10n.ledgerNextMonth,
                icon: const Icon(Icons.chevron_right),
                onPressed: () =>
                    notifier.set(DateTime(month.year, month.month + 1)),
              ),
              const LedgerViewToggle(),
            ],
          ),
        ),
        Expanded(
          child: ledgerAsync.when(
            loading: () => const LoadingView(),
            error: (e, _) => ErrorState(error: e),
            data: (ledger) {
              if (ledger == null) return const LoadingView();
              final rows = ledger.rows;
              final errorColor = theme.colorScheme.error;
              Widget remainingText(int? v, {bool bold = false}) => v == null
                  ? Text(
                      context.l10n.ledgerNoBudget,
                      style: theme.textTheme.bodySmall,
                    )
                  : Text(
                      formatMinor(v),
                      style: TextStyle(
                        color: v < 0 ? errorColor : null,
                        fontWeight: bold ? FontWeight.bold : null,
                      ),
                    );
              return Column(
                children: [
                  if (ledger.budgetMinor == null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        context.l10n.ledgerNoBudgetSet,
                        style: theme.textTheme.bodyMedium,
                      ),
                    )
                  else if (asTable || rows.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        context.l10n.ledgerMonthlyBudget(
                          formatMinor(ledger.budgetMinor!),
                        ),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ),
                  Expanded(
                    child: rows.isEmpty
                        ? EmptyState(
                            icon: Icons.receipt_long_outlined,
                            message: context.l10n.ledgerNoExpenses,
                          )
                        : !asTable
                        ? _BudgetList(ledger: ledger)
                        : LedgerTable(
                            columns: _columns(context.l10n),
                            rowCount: rows.length,
                            onRowTap: (i) =>
                                context.push('/transactions/${rows[i].id}'),
                            rowBuilder: (context, i) {
                              final r = rows[i];
                              return [
                                Text(r.date),
                                Text(r.costItem),
                                Text(r.category),
                                Text(
                                  formatMinor(r.expenseMinor),
                                  style: const TextStyle(
                                    color: AppColors.expense,
                                  ),
                                ),
                                remainingText(r.remainingMinor),
                              ];
                            },
                            footer: [
                              const SizedBox.shrink(),
                              Text(
                                context.l10n.ledgerTotal,
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox.shrink(),
                              Text(formatMinor(ledger.totalExpenseMinor)),
                              remainingText(ledger.remainingMinor, bold: true),
                            ],
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// Phone-friendly budget statement: totals first, then expenses day by day.
class _BudgetList extends StatelessWidget {
  const _BudgetList({required this.ledger});
  final BudgetLedger ledger;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final rows = ledger.rows;
    final budget = ledger.budgetMinor;
    final remaining = ledger.remainingMinor;
    final over = remaining != null && remaining < 0;
    TextStyle? leftStyle(TextStyle? base, int? v) => v != null && v < 0
        ? base?.copyWith(color: theme.colorScheme.error)
        : base;
    final totals = Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: StatTile(
                    label: l.reportsBudget,
                    value: budget == null
                        ? l.ledgerNoBudget
                        : formatMinor(budget),
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: l.reportsSpent,
                    value: formatMinor(ledger.totalExpenseMinor),
                    color: AppColors.expense,
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: l.reportsRemaining,
                    value: remaining == null ? '-' : formatMinor(remaining),
                    color: over ? theme.colorScheme.error : null,
                  ),
                ),
              ],
            ),
            if (budget != null) ...[
              const SizedBox(height: 4),
              UsageBar(used: ledger.totalExpenseMinor, limit: budget),
            ],
          ],
        ),
      ),
    );
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
      itemCount: rows.length + 1,
      itemBuilder: (context, i) {
        if (i == 0) return totals;
        final r = rows[i - 1];
        final hasItem = r.costItem.isNotEmpty && r.costItem != '-';
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (i == 1 || r.date != rows[i - 2].date)
              DayHeader(friendlyDate(l, r.date)),
            Card(
              margin: const EdgeInsets.symmetric(vertical: 3),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: () => context.push('/transactions/${r.id}'),
                title: Text(hasItem ? r.costItem : r.category),
                subtitle: hasItem ? Text(r.category) : null,
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '-${formatMinor(r.expenseMinor)}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.expense,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    if (r.remainingMinor == null)
                      Text(l.ledgerNoBudget, style: theme.textTheme.bodySmall)
                    else
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${l.ledgerLeft}: ',
                            style: theme.textTheme.bodySmall,
                          ),
                          Text(
                            formatMinor(r.remainingMinor!),
                            style: leftStyle(
                              theme.textTheme.bodySmall,
                              r.remainingMinor,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
