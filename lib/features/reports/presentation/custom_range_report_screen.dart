import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/date_keys.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../core/widgets/widgets.dart';
import '../../../l10n/l10n.dart';
import '../domain/report_document.dart';
import '../domain/report_models.dart';
import '../providers/report_providers.dart';
import 'period_presets.dart';
import 'report_widgets.dart';

/// Route: /reports/range
class CustomRangeReportScreen extends ConsumerStatefulWidget {
  const CustomRangeReportScreen({super.key, this.from, this.to});

  /// Optional initial bounds ('yyyy-MM-dd'); default is this month to today.
  final String? from;
  final String? to;

  @override
  ConsumerState<CustomRangeReportScreen> createState() =>
      _CustomRangeReportScreenState();
}

class _CustomRangeReportScreenState
    extends ConsumerState<CustomRangeReportScreen> {
  late String _from;
  late String _to;

  @override
  void initState() {
    super.initState();
    final month = periodRange(PeriodPreset.thisMonth, DateTime.now());
    _from = widget.from ?? month.$1;
    _to = widget.to ?? month.$2;
  }

  Future<void> _pick() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      initialDateRange: isValidDateKey(_from) && isValidDateKey(_to)
          ? DateTimeRange(start: parseDateKey(_from), end: parseDateKey(_to))
          : null,
    );
    if (picked != null) {
      setState(() {
        _from = dateKey(picked.start);
        _to = dateKey(picked.end);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final key = (_from, _to);
    final async = ref.watch(rangeReportProvider(key));
    final report = async.asData?.value;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.reportsCustomRangeReport),
        actions: exportActions(
          context: context,
          ref: ref,
          enabled: report != null && !report.isEmpty,
          currencyCode: report?.currencyCode ?? 'BDT',
          build: (f) => ReportDocumentBuilder.range(report!, f),
        ),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: PeriodChips(
              from: _from,
              to: _to,
              today: DateTime.now(),
              onSelected: (from, to) => setState(() {
                _from = from;
                _to = to;
              }),
              onCustom: _pick,
            ),
          ),
          Expanded(
            child: ReportAsyncBody<RangeReport>(
              value: async,
              onRetry: () => ref.invalidate(rangeReportProvider(key)),
              builder: (r) => r.isEmpty
                  ? EmptyState(
                      message: context.l10n.reportsNoTransactionsRange,
                      icon: Icons.insert_chart_outlined,
                    )
                  : _RangeBody(report: r),
            ),
          ),
        ],
      ),
    );
  }
}

class _RangeBody extends StatelessWidget {
  const _RangeBody({required this.report});
  final RangeReport report;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final r = report;
    String m(int v) => moneyText(v, r.currencyCode);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        ReportSummary(
          currencyCode: r.currencyCode,
          incomeMinor: r.incomeMinor,
          expenseMinor: r.expenseMinor,
          netMinor: r.netMinor,
          showBudget: false,
        ),
        SectionCard(
          id: 'range-categories',
          title: l.reportsCategoryWiseExpense,
          icon: Icons.donut_large,
          initiallyExpanded: true,
          children: [
            if (r.categories.isEmpty)
              Text(l.reportsNoExpensesRange)
            else
              CategoryPie(
                categories: r.categories,
                currencyCode: r.currencyCode,
              ),
          ],
        ),
        SectionCard(
          id: 'range-transactions',
          title: l.reportsTransactions,
          icon: Icons.receipt_long_outlined,
          children: [
            TransactionLines(
              transactions: r.transactions,
              currencyCode: r.currencyCode,
            ),
          ],
        ),
        SectionCard(
          id: 'range-daily',
          title: l.reportsDailyExpenditure,
          icon: Icons.bar_chart,
          children: [DailyBarChart(daily: r.daily)],
        ),
        SectionCard(
          id: 'range-items',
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
      ],
    );
  }
}
