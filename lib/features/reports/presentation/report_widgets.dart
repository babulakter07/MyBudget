import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/report_ui.dart';
import '../../../l10n/l10n.dart';
import '../data/report_exporters.dart';
import '../domain/report_document.dart';
import '../domain/report_models.dart';
import '../providers/report_providers.dart';
import 'period_presets.dart';

/// Money text for the UI ('৳' for BDT, otherwise the currency code).
String moneyText(int minor, String currencyCode) =>
    formatMinor(minor, symbol: currencyCode == 'BDT' ? '৳' : '$currencyCode ');

/// Localized full month name (1..12) for on-screen use. PDF/CSV exports keep
/// the English `monthName`.
String localMonthName(AppLocalizations l, int month) => switch (month) {
  1 => l.reportsMonth01Full,
  2 => l.reportsMonth02Full,
  3 => l.reportsMonth03Full,
  4 => l.reportsMonth04Full,
  5 => l.reportsMonth05Full,
  6 => l.reportsMonth06Full,
  7 => l.reportsMonth07Full,
  8 => l.reportsMonth08Full,
  9 => l.reportsMonth09Full,
  10 => l.reportsMonth10Full,
  11 => l.reportsMonth11Full,
  _ => l.reportsMonth12Full,
};

/// Localized short month name (1..12).
String localMonthShort(AppLocalizations l, int month) => switch (month) {
  1 => l.reportsMonth01Short,
  2 => l.reportsMonth02Short,
  3 => l.reportsMonth03Short,
  4 => l.reportsMonth04Short,
  5 => l.reportsMonth05Short,
  6 => l.reportsMonth06Short,
  7 => l.reportsMonth07Short,
  8 => l.reportsMonth08Short,
  9 => l.reportsMonth09Short,
  10 => l.reportsMonth10Short,
  11 => l.reportsMonth11Short,
  _ => l.reportsMonth12Short,
};

const chartPalette = <Color>[
  Color(0xFF1B7F5C),
  Color(0xFF1565C0),
  Color(0xFFEF6C00),
  Color(0xFF6A1B9A),
  Color(0xFFC62828),
  Color(0xFF00838F),
  Color(0xFF9E9D24),
  Color(0xFFAD1457),
  Color(0xFF4E342E),
  Color(0xFF546E7A),
];

/// Income, expense and net, then how much of the budget is used.
class ReportSummary extends StatelessWidget {
  const ReportSummary({
    super.key,
    required this.currencyCode,
    required this.incomeMinor,
    required this.expenseMinor,
    required this.netMinor,
    this.showBudget = true,
    this.budgetMinor,
    this.remainingMinor,
    this.utilizationPermille,
    this.extra,
  });
  final String currencyCode;
  final int incomeMinor;
  final int expenseMinor;
  final int netMinor;

  /// False for reports without budgets (custom range).
  final bool showBudget;
  final int? budgetMinor;
  final int? remainingMinor;
  final int? utilizationPermille;

  /// More figures under the budget.
  final Widget? extra;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    String m(int v) => moneyText(v, currencyCode);
    final budget = budgetMinor;
    final remaining = remainingMinor;
    final over = remaining != null && remaining < 0;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatRow(
              tiles: [
                StatTile(
                  label: l.reportsIncome,
                  value: m(incomeMinor),
                  color: AppColors.income,
                  icon: Icons.south_west,
                ),
                StatTile(
                  label: l.reportsExpense,
                  value: m(expenseMinor),
                  color: AppColors.expense,
                  icon: Icons.north_east,
                ),
                StatTile(
                  label: l.reportsNet,
                  value: m(netMinor),
                  color: netMinor < 0 ? AppColors.expense : null,
                  icon: Icons.account_balance_wallet_outlined,
                ),
              ],
            ),
            if (showBudget) ...[
              const Divider(height: 24),
              StatRow(
                tiles: [
                  StatTile(
                    label: l.reportsBudget,
                    value: budget == null ? l.reportsNotSet : m(budget),
                  ),
                  StatTile(
                    label: over ? l.reportsOverBudget : l.reportsRemaining,
                    value: remaining == null ? '-' : m(remaining),
                    color: over ? AppColors.expense : null,
                  ),
                ],
              ),
              if (budget != null) ...[
                const SizedBox(height: 8),
                UsageBar(used: expenseMinor, limit: budget),
                if (utilizationPermille != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          '${l.reportsUtilization}: ',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          percentText(utilizationPermille),
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
            if (extra != null) ...[const Divider(height: 24), extra!],
          ],
        ),
      ),
    );
  }
}

/// Simple responsive table (no horizontal overflow on phones).
class SimpleTable extends StatelessWidget {
  const SimpleTable({
    super.key,
    required this.headers,
    required this.rows,
    this.emptyText,
    this.onRowTap,
  });
  final List<String> headers;
  final List<List<String>> rows;
  final String? emptyText;
  final void Function(int index)? onRowTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (rows.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(
          emptyText ?? context.l10n.reportsNoData,
          style: theme.textTheme.bodyMedium,
        ),
      );
    }
    Widget cell(String t, int i, {bool bold = false}) => Expanded(
      flex: i == 0 ? 3 : 2,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Text(
          t,
          textAlign: i == 0 ? TextAlign.start : TextAlign.end,
          style:
              (bold ? theme.textTheme.labelMedium : theme.textTheme.bodySmall)
                  ?.copyWith(fontWeight: bold ? FontWeight.bold : null),
        ),
      ),
    );
    return Column(
      children: [
        ColoredBox(
          color: theme.colorScheme.surfaceContainerHighest,
          child: Row(
            children: [
              for (var i = 0; i < headers.length; i++)
                cell(headers[i], i, bold: true),
            ],
          ),
        ),
        for (var n = 0; n < rows.length; n++) ...[
          if (n > 0) const Divider(height: 1),
          InkWell(
            onTap: onRowTap == null ? null : () => onRowTap!(n),
            child: Row(
              children: [
                for (var i = 0; i < rows[n].length; i++) cell(rows[n][i], i),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class CategoryPie extends StatelessWidget {
  const CategoryPie({
    super.key,
    required this.categories,
    required this.currencyCode,
  });
  final List<CategoryTotal> categories;
  final String currencyCode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final total = categories.fold<int>(0, (a, c) => a + c.amountMinor);
    if (total <= 0) return const SizedBox.shrink();
    return Column(
      children: [
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 36,
              sections: [
                for (var i = 0; i < categories.length; i++)
                  PieChartSectionData(
                    value: categories[i].amountMinor / 100,
                    color: chartPalette[i % chartPalette.length],
                    radius: 56,
                    title:
                        (permille(categories[i].amountMinor, total) ?? 0) >= 50
                        ? percentText(
                            permille(categories[i].amountMinor, total),
                          )
                        : '',
                    titleStyle: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        for (var i = 0; i < categories.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: Row(
              children: [
                Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: chartPalette[i % chartPalette.length],
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    categories[i].name,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                Text(
                  moneyText(categories[i].amountMinor, currencyCode),
                  style: theme.textTheme.bodySmall,
                ),
                SizedBox(
                  width: 56,
                  child: Text(
                    categories.length < 2
                        ? ''
                        : percentText(
                            permille(categories[i].amountMinor, total),
                          ),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class DailyBarChart extends StatelessWidget {
  const DailyBarChart({super.key, required this.daily});
  final List<DailyTotal> daily;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final maxY = daily.fold<int>(0, (a, d) => math.max(a, d.amountMinor));
    final step = daily.length > 40 ? 10 : 5;
    return SizedBox(
      height: 200,
      child: BarChart(
        BarChartData(
          maxY: maxY == 0 ? 1 : maxY / 100 * 1.1,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            leftTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            topTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 22,
                getTitlesWidget: (v, meta) {
                  final i = v.toInt();
                  if (i < 0 || i >= daily.length) return const SizedBox();
                  final show = i == 0 || (i + 1) % step == 0;
                  if (!show) return const SizedBox();
                  return Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      daily[i].date.substring(8),
                      style: theme.textTheme.labelSmall,
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < daily.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: daily[i].amountMinor / 100,
                    color: AppColors.expense,
                    width: daily.length > 40 ? 3 : 5,
                    borderRadius: BorderRadius.circular(1),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Loading / error / empty-aware wrapper for async report bodies.
class ReportAsyncBody<T> extends StatelessWidget {
  const ReportAsyncBody({
    super.key,
    required this.value,
    required this.builder,
    required this.onRetry,
  });
  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return value.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.error_outline,
                size: 56,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(height: 12),
              Text('$e', textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: onRetry,
                child: Text(context.l10n.commonRetry),
              ),
            ],
          ),
        ),
      ),
      data: builder,
    );
  }
}

/// Export menu (PDF, CSV, print). [build] receives the money formatter to use
/// (plain decimals for CSV, 'BDT ' text for PDF).
List<Widget> exportActions({
  required BuildContext context,
  required WidgetRef ref,
  required bool enabled,
  required String currencyCode,
  required ReportDocument Function(MoneyFormatter f) build,
}) {
  Future<void> run(Future<void> Function() task) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    try {
      await task();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text(l.reportsExportFailed('$e'))),
      );
    }
  }

  final svc = ref.read(reportFileServiceProvider);
  final l = context.l10n;
  PopupMenuItem<Future<void> Function()> item(
    IconData icon,
    String label,
    Future<void> Function() task,
  ) => PopupMenuItem(
    value: task,
    child: Row(children: [Icon(icon), const SizedBox(width: 12), Text(label)]),
  );
  return [
    PopupMenuButton<Future<void> Function()>(
      tooltip: l.reportsExportMenu,
      icon: const Icon(Icons.ios_share),
      enabled: enabled,
      onSelected: run,
      itemBuilder: (_) => [
        item(
          Icons.picture_as_pdf_outlined,
          l.reportsExportPdf,
          () => svc.sharePdf(build(pdfMoneyFormatter(currencyCode))),
        ),
        item(
          Icons.table_view_outlined,
          l.reportsExportCsv,
          () => svc.shareCsv(build(plainDecimal)),
        ),
        item(
          Icons.print_outlined,
          l.reportsPrint,
          () => svc.printPdf(build(pdfMoneyFormatter(currencyCode))),
        ),
      ],
    ),
  ];
}

/// Prev / label / next navigation row used by month and year pickers.
class PeriodNavigator extends StatelessWidget {
  const PeriodNavigator({
    super.key,
    required this.label,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
  });
  final String label;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          tooltip: context.l10n.reportsPrevious,
          icon: const Icon(Icons.chevron_left),
          onPressed: onPrev,
        ),
        TextButton.icon(
          onPressed: onPick,
          icon: const Icon(Icons.calendar_month_outlined),
          label: Text(label),
        ),
        IconButton(
          tooltip: context.l10n.reportsNext,
          icon: const Icon(Icons.chevron_right),
          onPressed: onNext,
        ),
      ],
    );
  }
}

/// Transaction list for reports, grouped by day: category / item, amount, plus
/// the optional Title and Comment the user typed (shown only when present).
class TransactionLines extends StatefulWidget {
  const TransactionLines({
    super.key,
    required this.transactions,
    required this.currencyCode,
  });
  final List<ReportTxn> transactions;
  final String currencyCode;

  @override
  State<TransactionLines> createState() => _TransactionLinesState();
}

class _TransactionLinesState extends State<TransactionLines> {
  /// Null shows both; otherwise 'income' or 'expense'.
  String? _type;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final theme = Theme.of(context);
    if (widget.transactions.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(l.reportsNoData, style: theme.textTheme.bodyMedium),
      );
    }
    final shown = [
      for (final t in widget.transactions)
        if (_type == null || t.type == _type) t,
    ];
    Widget chip(String label, String? type) => ChoiceChip(
      label: Text(label),
      selected: _type == type,
      onSelected: (_) => setState(() => _type = type),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            chip(l.reportsFilterAll, null),
            chip(l.reportsIncome, 'income'),
            chip(l.reportsExpense, 'expense'),
          ],
        ),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(l.reportsNoData, style: theme.textTheme.bodyMedium),
          ),
        for (var i = 0; i < shown.length; i++) ...[
          if (i == 0 || shown[i].date != shown[i - 1].date)
            DayHeader(friendlyDate(l, shown[i].date))
          else
            const Divider(height: 1),
          _line(context, shown[i]),
        ],
      ],
    );
  }

  Widget _line(BuildContext context, ReportTxn t) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final income = t.type == 'income';
    final detail = <String>[
      if (t.title != null) '${l.reportsTxnTitle}: ${t.title}',
      if (t.remarks != null) '${l.reportsTxnComment}: ${t.remarks}',
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t.categoryName} / ${t.itemName}',
                  style: theme.textTheme.bodyMedium,
                ),
                for (final d in detail)
                  Text(d, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${income ? '+' : '-'}'
            '${moneyText(t.amountMinor, widget.currencyCode)}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: income ? AppColors.income : AppColors.expense,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }
}
