import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/utils/money.dart';
import '../../../l10n/l10n.dart';
import '../domain/dashboard_calculations.dart';
import '../providers/dashboard_providers.dart';
import 'dashboard_widgets.dart';

class OverviewSection extends ConsumerWidget {
  const OverviewSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cash = ref.watch(cashBalanceProvider);
    return AsyncSection(
      value: ref.watch(monthOverviewProvider),
      builder: (o) {
        final over = o.expenseMinor > o.budgetMinor && o.hasBudget;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _HeroCard(
              remainingMinor: o.remainingMinor,
              budgetMinor: o.budgetMinor,
              percent: DashboardCalculations.utilizationPercent(
                o.budgetMinor,
                o.expenseMinor,
              ),
              progress: DashboardCalculations.utilizationProgress(
                o.budgetMinor,
                o.expenseMinor,
              ),
              over: over,
              cash: cash.when(
                data: formatMinor,
                loading: () => '...',
                error: (_, _) => '-',
              ),
            ),
            const SizedBox(height: 8),
            StatGrid(
              children: [
                StatCard(
                  label: context.l10n.dashboardMonthIncome,
                  value: formatMinor(o.incomeMinor),
                  color: AppColors.incomeOf(Theme.of(context).brightness),
                  icon: Icons.south_west,
                ),
                StatCard(
                  label: context.l10n.dashboardMonthExpense,
                  value: formatMinor(o.expenseMinor),
                  color: AppColors.expenseOf(Theme.of(context).brightness),
                  icon: Icons.north_east,
                ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The month at a glance: what is left of the budget, and the cash in hand.
class _HeroCard extends StatelessWidget {
  const _HeroCard({
    required this.remainingMinor,
    required this.budgetMinor,
    required this.percent,
    required this.progress,
    required this.over,
    required this.cash,
  });

  final int remainingMinor;
  final int budgetMinor;
  final double percent;
  final double progress;
  final bool over;
  final String cash;

  static const _warning = Color(0xFFFFD180);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final soft = Colors.white.withValues(alpha: 0.8);
    final accent = over ? _warning : Colors.white;

    Widget figure(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: theme.textTheme.labelMedium?.copyWith(color: soft)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
          ),
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.cardRadius + 4),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E5C44), Color(0xFF1B7F5C), Color(0xFF23916F)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.dashboardRemainingBudget,
            style: theme.textTheme.labelLarge?.copyWith(color: soft),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMinor(remainingMinor),
              style: theme.textTheme.displaySmall?.copyWith(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: progress,
            color: accent,
            backgroundColor: Colors.white.withValues(alpha: 0.24),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                l10n.dashboardBudgetUtilization,
                style: theme.textTheme.labelMedium?.copyWith(color: soft),
              ),
              const Spacer(),
              Text(
                '${percent.toStringAsFixed(1)}%',
                style: theme.textTheme.labelLarge?.copyWith(color: accent),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: figure(
                  l10n.dashboardMonthlyBudget,
                  formatMinor(budgetMinor),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: figure(l10n.dashboardCashBalance, cash)),
            ],
          ),
        ],
      ),
    );
  }
}
