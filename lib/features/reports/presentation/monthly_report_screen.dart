import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/budget_month.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../../profiles/data/profile_providers.dart';
import '../domain/report_document.dart';
import '../domain/report_models.dart';
import '../providers/report_providers.dart';
import 'report_widgets.dart';

class MonthlyReportScreen extends ConsumerStatefulWidget {
  const MonthlyReportScreen({super.key, this.year, this.month});
  final int? year;
  final int? month;

  @override
  ConsumerState<MonthlyReportScreen> createState() =>
      _MonthlyReportScreenState();
}

class _MonthlyReportScreenState extends ConsumerState<MonthlyReportScreen> {
  /// Null until the user moves: then the current budget month is shown.
  DateTime? _chosen;

  DateTime get _shown {
    final chosen = _chosen;
    if (chosen != null) return chosen;
    final current = BudgetMonth.currentFor(
      DateTime.now(),
      ref.read(currentBudgetMonthSettingProvider),
    );
    return DateTime(
      widget.year ?? current.year,
      (widget.month ?? current.month).clamp(1, 12),
    );
  }

  void _shift(int delta) {
    final shown = _shown;
    setState(() => _chosen = DateTime(shown.year, shown.month + delta));
  }

  Future<void> _pick() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _shown,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: context.l10n.reportsSelectDayHelp,
    );
    if (picked != null) {
      setState(() => _chosen = DateTime(picked.year, picked.month));
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(currentBudgetMonthSettingProvider);
    final shown = _shown;
    final key = (shown.year, shown.month);
    final async = ref.watch(monthlyReportProvider(key));
    final report = async.asData?.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.reportsMonthlyReport),
        actions: exportActions(
          context: context,
          ref: ref,
          enabled: report != null && !report.isEmpty,
          currencyCode: report?.currencyCode ?? 'BDT',
          build: (f) => ReportDocumentBuilder.monthly(report!, f),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: PeriodNavigator(
              label:
                  '${localMonthName(context.l10n, shown.month)} ${shown.year}',
              onPrev: () => _shift(-1),
              onNext: () => _shift(1),
              onPick: _pick,
            ),
          ),
          Expanded(
            child: ReportAsyncBody<MonthlyReport>(
              value: async,
              onRetry: () => ref.invalidate(monthlyReportProvider(key)),
              builder: (r) => r.isEmpty
                  ? EmptyState(
                      message: context.l10n.reportsNoDataMonth,
                      icon: Icons.insert_chart_outlined,
                    )
                  : MonthlyReportBody(report: r),
            ),
          ),
        ],
      ),
    );
  }
}

/// All sections of one month's report.
class MonthlyReportBody extends StatelessWidget {
  const MonthlyReportBody({
    required this.report,
    this.header = const [],
    this.afterSummary = const [],
    super.key,
  });
  final MonthlyReport report;

  /// Widgets above the summary that scroll with the report.
  final List<Widget> header;

  /// Extra sections shown under the summary.
  final List<Widget> afterSummary;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = report;
    final cur = r.currencyCode;
    String m(int v) => moneyText(v, cur);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        ...header,
        ReportSummary(
          currencyCode: cur,
          incomeMinor: r.incomeMinor,
          expenseMinor: r.expenseMinor,
          netMinor: r.netMinor,
          budgetMinor: r.budgetMinor,
          remainingMinor: r.remainingMinor,
          utilizationPermille: r.utilizationPermille,
        ),
        ...afterSummary,
        SectionCard(
          id: 'month-categories',
          title: l.reportsCategoryWiseExpense,
          icon: Icons.donut_large,
          initiallyExpanded: true,
          children: [
            if (r.categories.isEmpty)
              Text(l.reportsNoExpensesMonth)
            else
              CategoryPie(categories: r.categories, currencyCode: cur),
          ],
        ),
        SectionCard(
          id: 'month-transactions',
          title: l.reportsTransactions,
          icon: Icons.receipt_long_outlined,
          children: [
            TransactionLines(transactions: r.transactions, currencyCode: cur),
          ],
        ),
        SectionCard(
          id: 'month-daily',
          title: l.reportsDailyExpenditure,
          icon: Icons.bar_chart,
          children: [DailyBarChart(daily: r.daily)],
        ),
        SectionCard(
          id: 'month-subcategories',
          title: l.reportsSubCategories,
          icon: Icons.account_tree_outlined,
          children: [
            SimpleTable(
              headers: [l.reportsSubCategory, l.reportsAmount],
              rows: [
                for (final s in r.subCategories)
                  ['${s.categoryName} / ${s.name}', m(s.amountMinor)],
              ],
            ),
          ],
        ),
        SectionCard(
          id: 'month-items',
          title: l.reportsItems,
          icon: Icons.list_alt,
          children: [
            SimpleTable(
              headers: [l.reportsItem, l.reportsAmount],
              rows: [
                for (final i in r.items)
                  [
                    '${i.name}\n${i.categoryName} / ${i.subCategoryName}',
                    m(i.amountMinor),
                  ],
              ],
            ),
          ],
        ),
        SectionCard(
          id: 'month-accounts',
          title: l.reportsAccountMovements,
          icon: Icons.account_balance_outlined,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                l.reportsAccountMovementsByDate,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            SimpleTable(
              headers: [l.reportsAccount, l.reportsOpening, l.reportsClosing],
              rows: [
                for (final a in r.accounts)
                  [
                    l.reportsAccountFlow(
                      a.accountName,
                      m(a.incomeMinor),
                      m(a.expenseMinor),
                      m(a.transferInMinor),
                      m(a.transferOutMinor),
                    ),
                    m(a.openingMinor),
                    m(a.closingMinor),
                  ],
              ],
            ),
          ],
        ),
      ],
    );
  }
}
