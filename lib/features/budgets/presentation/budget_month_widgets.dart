import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/budget_month.dart';
import '../../../l10n/l10n.dart';
import '../../../shared/providers/core_providers.dart';
import '../../profiles/data/profile_providers.dart';
import '../../reports/presentation/report_widgets.dart' show localMonthName;
import '../domain/budget.dart';
import '../providers/budget_providers.dart';

/// 'December 2026' in the app language.
String budgetMonthLabel(AppLocalizations l, String key) {
  final d = BudgetMonth.parse(key);
  return l.budgetsMonthYear(localMonthName(l, d.month), '${d.year}');
}

/// Saves the "current budget month" setting of [profileId].
Future<void> saveCurrentBudgetMonth(
  BuildContext context,
  WidgetRef ref,
  int profileId,
  String? month,
) async {
  try {
    await ref
        .read(profileRepositoryProvider)
        .setCurrentBudgetMonth(profileId, month);
  } on AppException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.message)));
    }
  }
}

/// The "Budget month" input of an expense or income, followed (for expenses)
/// by what it will count against: whether that month has a budget and which
/// category limits apply.
class BudgetMonthField extends ConsumerWidget {
  const BudgetMonthField({
    required this.date,
    required this.value,
    required this.onChanged,
    this.isExpense = true,
    this.categoryIds = const {},
    super.key,
  });

  final DateTime date;

  /// Selected 'yyyy-MM'.
  final String value;
  final ValueChanged<String> onChanged;
  final bool isExpense;
  final Set<int> categoryIds;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final theme = Theme.of(context);
    final own = BudgetMonth.of(date);
    // A couple of months around the date, plus whatever is already selected.
    final options = <String>{
      for (var i = -2; i <= 2; i++) BudgetMonth.shift(own, i),
      value,
    }.toList()..sort();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InputDecorator(
          decoration: InputDecoration(
            labelText: l.budgetsMonthField,
            border: const OutlineInputBorder(),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              key: const ValueKey('budget-month-field'),
              isExpanded: true,
              isDense: true,
              value: value,
              items: [
                for (final key in options)
                  DropdownMenuItem(
                    value: key,
                    child: Text(budgetMonthLabel(l, key)),
                  ),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ),
        if (isExpense && ref.watch(activeProfileIdProvider) != null)
          _target(context, ref, theme),
      ],
    );
  }

  Widget _target(BuildContext context, WidgetRef ref, ThemeData theme) {
    final l = context.l10n;
    final month = BudgetMonth.parse(value);
    final budget = ref
        .watch(budgetForMonthProvider(SelectedMonth(month.year, month.month)))
        .value;
    final limits = [
      for (final c in budget?.categories ?? const <CategoryBudgetSummary>[])
        if (categoryIds.contains(c.categoryId)) c.categoryName,
    ];
    return Container(
      key: const ValueKey('budget-target'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: DefaultTextStyle.merge(
        style: TextStyle(color: theme.colorScheme.onSecondaryContainer),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.budgetsTargetMonth(budgetMonthLabel(l, value)),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            if (budget != null && !budget.hasBudget)
              Text(l.budgetsTargetNoBudget),
            if (limits.isNotEmpty)
              Text(l.budgetsTargetCategories(limits.join(', '))),
          ],
        ),
      ),
    );
  }
}

/// On the Budget tab: says whether new entries go to the shown month, and lets
/// the user switch to it (this month or the next one, e.g. after salary).
class CurrentBudgetMonthBar extends ConsumerWidget {
  const CurrentBudgetMonthBar({
    required this.profileId,
    required this.shown,
    super.key,
  });

  final int profileId;

  /// 'yyyy-MM' open on the tab.
  final String shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final setting = ref.watch(currentBudgetMonthSettingProvider);
    final now = DateTime.now();
    final thisMonth = BudgetMonth.of(now);
    if (shown == BudgetMonth.resolve(now, setting)) {
      return Text(
        context.l10n.budgetsNewEntriesHere,
        style: Theme.of(context).textTheme.bodySmall,
      );
    }
    final isNext = shown == BudgetMonth.shift(thisMonth, 1);
    if (!isNext && shown != thisMonth) return const SizedBox.shrink();
    return TextButton.icon(
      onPressed: () => saveCurrentBudgetMonth(
        context,
        ref,
        profileId,
        // This calendar month is what dates give anyway.
        isNext ? shown : null,
      ),
      icon: const Icon(Icons.push_pin_outlined),
      label: Text(context.l10n.budgetsUseForNewEntries),
    );
  }
}

/// Preferences entry for the "current budget month" of the active profile.
class CurrentBudgetMonthTile extends ConsumerWidget {
  const CurrentBudgetMonthTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileId = ref.watch(activeProfileIdProvider);
    if (profileId == null) return const SizedBox.shrink();
    final l = context.l10n;
    final setting = ref.watch(currentBudgetMonthSettingProvider);
    final next = BudgetMonth.shift(BudgetMonth.of(DateTime.now()), 1);
    const automatic = '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        Text(
          l.budgetsCurrentMonthTitle,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        Text(
          l.budgetsCurrentMonthHelp,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        DropdownButton<String>(
          key: const ValueKey('current-budget-month'),
          isExpanded: true,
          value: setting ?? automatic,
          items: [
            DropdownMenuItem(
              value: automatic,
              child: Text(l.budgetsCurrentMonthAutomatic),
            ),
            for (final key in <String>{next, ?setting})
              DropdownMenuItem(
                value: key,
                child: Text(budgetMonthLabel(l, key)),
              ),
          ],
          onChanged: (v) {
            if (v == null) return;
            saveCurrentBudgetMonth(
              context,
              ref,
              profileId,
              v == automatic ? null : v,
            );
          },
        ),
      ],
    );
  }
}
