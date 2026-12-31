import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/budget_month.dart';
import '../../../shared/providers/core_providers.dart';
import '../../profiles/data/profile_providers.dart';
import '../data/insights_repository.dart';
import '../domain/insights_models.dart';

final insightsRepositoryProvider = Provider<InsightsRepository>(
  (ref) => InsightsRepository(ref.watch(appDatabaseProvider)),
);

/// Injectable clock ("today").
final insightsClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Month selected on the insights screen (day is always 1). Resets when the
/// active profile changes.
class InsightsMonthNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    ref.watch(activeProfileIdProvider);
    return BudgetMonth.currentFor(
      ref.read(insightsClockProvider)(),
      ref.watch(currentBudgetMonthSettingProvider),
    );
  }

  void previous() => state = DateTime(state.year, state.month - 1);

  /// No-op once the current month is reached.
  void next() {
    final cap = BudgetMonth.currentFor(
      ref.read(insightsClockProvider)(),
      ref.read(currentBudgetMonthSettingProvider),
    );
    final n = DateTime(state.year, state.month + 1);
    if (!n.isAfter(cap)) state = n;
  }

  void setMonth(DateTime m) => state = DateTime(m.year, m.month);
}

final insightsMonthProvider = NotifierProvider<InsightsMonthNotifier, DateTime>(
  InsightsMonthNotifier.new,
);

typedef InsightsKey = ({int year, int month});

/// Insights for any month of the active profile (reactive).
final insightsForMonthProvider = StreamProvider.family<Insights?, InsightsKey>((
  ref,
  key,
) {
  final profileId = ref.watch(activeProfileIdProvider);
  if (profileId == null) return Stream.value(null);
  ref.watch(currentBudgetMonthSettingProvider);
  final now = ref.read(insightsClockProvider)();
  return ref
      .watch(insightsRepositoryProvider)
      .watchInsights(profileId, key.year, key.month, now: now);
});

/// Insights for the month chosen on the screen.
final selectedInsightsProvider = Provider<AsyncValue<Insights?>>((ref) {
  final m = ref.watch(insightsMonthProvider);
  return ref.watch(insightsForMonthProvider((year: m.year, month: m.month)));
});

/// Insights for the current month (dashboard card).
final currentInsightsProvider = Provider<AsyncValue<Insights?>>((ref) {
  final month = BudgetMonth.currentFor(
    ref.watch(insightsClockProvider)(),
    ref.watch(currentBudgetMonthSettingProvider),
  );
  return ref.watch(
    insightsForMonthProvider((year: month.year, month: month.month)),
  );
});
