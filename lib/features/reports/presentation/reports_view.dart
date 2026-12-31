import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/shell/home_tab_provider.dart';
import '../../../app/theme/app_colors.dart';
import '../../../core/utils/budget_month.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../../budgets/presentation/budget_month_widgets.dart';
import '../../budgets/providers/budget_providers.dart';
import '../../ledger/providers/ledger_providers.dart';
import '../../profiles/data/profile_providers.dart';
import '../domain/report_document.dart';
import '../domain/report_models.dart';
import '../providers/report_providers.dart';
import 'monthly_report_screen.dart';
import 'report_widgets.dart';

/// Reports tab body (no Scaffold): shortcuts to every report and ledger, then
/// the whole report of one budget, picked from a dropdown.
class ReportsView extends ConsumerWidget {
  const ReportsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileId = ref.watch(activeProfileIdProvider);
    if (profileId == null) {
      return Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _Shortcuts(),
          ),
          Expanded(
            child: EmptyState(
              icon: Icons.person_off,
              message: context.l10n.reportsSelectProfile,
            ),
          ),
        ],
      );
    }
    // A new profile starts again on its current budget.
    return _BudgetOverview(key: ValueKey(profileId));
  }
}

/// One tap to each report and ledger.
class _Shortcuts extends ConsumerWidget {
  const _Shortcuts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    void openLedger(int tab) {
      ref.read(ledgerSubTabProvider.notifier).select(tab);
      ref.read(homeTabProvider.notifier).select(HomeTab.ledger);
    }

    Widget tile(IconData icon, String label, VoidCallback onTap) => Expanded(
      child: Card(
        margin: const EdgeInsets.all(4),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Column(
              children: [
                CircleAvatar(
                  radius: 18,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    icon,
                    size: 20,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium,
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Same height for tiles whose label wraps and those whose label does not.
    Widget row(List<Widget> tiles) => IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: tiles,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Heading(l.reportsSectionReports),
        row([
          tile(
            Icons.calendar_view_month,
            l.reportsMonthlyReport,
            () => context.push('/reports/monthly'),
          ),
          tile(
            Icons.bar_chart,
            l.reportsYearlyReport,
            () => context.push('/reports/yearly'),
          ),
          tile(
            Icons.date_range,
            l.reportsCustomRange,
            () => context.push('/reports/range'),
          ),
        ]),
        _Heading(l.reportsSectionLedgers),
        row([
          tile(
            Icons.account_balance_wallet_outlined,
            l.ledgerAccountTab,
            () => openLedger(0),
          ),
          tile(Icons.pie_chart_outline, l.ledgerBudgetTab, () => openLedger(1)),
        ]),
      ],
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );
}

class _BudgetOverview extends ConsumerStatefulWidget {
  const _BudgetOverview({super.key});

  @override
  ConsumerState<_BudgetOverview> createState() => _BudgetOverviewState();
}

class _BudgetOverviewState extends ConsumerState<_BudgetOverview> {
  /// Null until picked: then the current budget month.
  String? _picked;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final current = BudgetMonth.resolve(
      DateTime.now(),
      ref.watch(currentBudgetMonthSettingProvider),
    );
    final choices =
        ref.watch(budgetChoicesProvider(current)).value ??
        const <BudgetChoice>[];
    final picked = _picked;
    final selected = picked != null && choices.any((c) => c.month == picked)
        ? picked
        : current;
    final month = BudgetMonth.parse(selected);
    final key = (month.year, month.month);
    final async = ref.watch(budgetOverviewProvider(key));
    final report = async.asData?.value;
    String optionText(BudgetChoice c) {
      final total = c.budgetMinor == null
          ? l.reportsNoBudgetOption
          : moneyText(c.budgetMinor!, report?.currencyCode ?? 'BDT');
      return '${budgetMonthLabel(l, c.month)} · $total';
    }

    final header = <Widget>[
      const _Shortcuts(),
      const SizedBox(height: 16),
      Row(
        children: [
          Expanded(
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: l.reportsSelectBudget,
                border: const OutlineInputBorder(),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  key: const ValueKey('report-budget'),
                  isExpanded: true,
                  isDense: true,
                  value: choices.any((c) => c.month == selected)
                      ? selected
                      : null,
                  items: [
                    for (final c in choices)
                      DropdownMenuItem(
                        value: c.month,
                        child: Text(
                          optionText(c),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _picked = v),
                ),
              ),
            ),
          ),
          ...exportActions(
            context: context,
            ref: ref,
            enabled: report != null && !report.isEmpty,
            currencyCode: report?.currencyCode ?? 'BDT',
            build: (f) => ReportDocumentBuilder.monthly(report!, f),
          ),
        ],
      ),
      const SizedBox(height: 8),
    ];

    if (report != null && !report.isEmpty) {
      return MonthlyReportBody(
        // Start at the top again for another budget.
        key: ValueKey(selected),
        report: report,
        header: header,
        afterSummary: [
          _CategoryBudgets(
            year: report.year,
            month: report.month,
            currencyCode: report.currencyCode,
          ),
        ],
      );
    }
    // Loading, error or an empty budget: the shortcuts and picker stay.
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        ...header,
        SizedBox(
          height: 240,
          child: ReportAsyncBody<MonthlyReport>(
            value: async,
            onRetry: () => ref.invalidate(budgetOverviewProvider(key)),
            builder: (_) => EmptyState(
              message: l.reportsNoDataMonth,
              icon: Icons.insert_chart_outlined,
            ),
          ),
        ),
      ],
    );
  }
}

/// Limit, spending and what is left for every category of the budget.
class _CategoryBudgets extends ConsumerWidget {
  const _CategoryBudgets({
    required this.year,
    required this.month,
    required this.currencyCode,
  });
  final int year;
  final int month;
  final String currencyCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final budget = ref
        .watch(budgetForMonthProvider(SelectedMonth(year, month)))
        .value;
    if (budget == null) return const SizedBox.shrink();
    String m(int v) => moneyText(v, currencyCode);
    final theme = Theme.of(context);
    final over = [
      for (final c in budget.categories)
        if (c.remainingMinor < 0) c.categoryName,
    ];
    return SectionCard(
      id: 'category-budgets',
      title: l.reportsCategoryBudgets,
      icon: Icons.speed_outlined,
      initiallyExpanded: true,
      children: [
        if (budget.categories.isEmpty) Text(l.reportsNoCategoryBudgets),
        for (final c in budget.categories)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        c.categoryName,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                    Text(
                      // The limit includes money carried over from last month.
                      l.reportsSpentOfLimit(
                        m(c.spentMinor),
                        m(c.effectiveAllowanceMinor),
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                UsageBar(used: c.spentMinor, limit: c.effectiveAllowanceMinor),
                const SizedBox(height: 2),
                Text(
                  '${l.reportsRemaining}: ${m(c.remainingMinor)}',
                  textAlign: TextAlign.end,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: c.remainingMinor < 0 ? AppColors.expense : null,
                  ),
                ),
              ],
            ),
          ),
        if (over.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '${l.reportsOverBudget}: ${over.join(', ')}',
              style: const TextStyle(color: AppColors.expense),
            ),
          ),
      ],
    );
  }
}
