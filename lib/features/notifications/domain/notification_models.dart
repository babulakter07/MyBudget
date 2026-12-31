/// Stable Android channel ids/names (defined here, used by the real gateway).
class NotificationChannels {
  const NotificationChannels._();

  static const reminders = 'mybudget_reminders';
  static const remindersName = 'Bill & debt reminders';
  static const remindersDescription =
      'Upcoming recurring bills and debt due dates';
  static const dailyExpense = 'mybudget_daily_expense';
  static const dailyExpenseName = 'Daily expense reminder';
  static const dailyExpenseDescription = 'A daily nudge to add your expenses';
  static const budget = 'mybudget_budget_alerts';
  static const budgetName = 'Budget alerts';
  static const budgetDescription = 'Warnings when spending nears the budget';
}

enum NotificationKind {
  recurring,
  debt,
  loan,
  card,
  fdr,
  dps,
  budget,
  dailyExpense,
  test,
}

/// Payload of a notification whose tap should open the Add screen.
const addExpensePayload = 'add_expense';

/// Fixed id of the daily expense reminder, so a new time replaces the old one.
final dailyExpenseNotificationId = stableNotificationId('daily-expense');

/// The next time the clock shows [minutes] after midnight, strictly after
/// [now].
DateTime nextDailyTime(DateTime now, int minutes) {
  DateTime on(int day) =>
      DateTime(now.year, now.month, day, minutes ~/ 60, minutes % 60);
  final today = on(now.day);
  return today.isAfter(now) ? today : on(now.day + 1);
}

/// When a reminder fires relative to the due date.
enum NotificationPhase { upcoming, today, expired }

/// One notification to be scheduled (or shown now).
class PlannedNotification {
  const PlannedNotification({
    required this.id,
    required this.when,
    required this.title,
    required this.body,
    required this.kind,
    this.key = '',
    this.phase = NotificationPhase.today,
    this.dueDate = '',
    this.enabled = true,
    this.catchUp = false,
  });

  final int id;
  final DateTime when;
  final String title;
  final String body;
  final NotificationKind kind;

  /// Stable per-notification key (source|entity|due date|phase); the user's
  /// "turned off" choices are stored by this key.
  final String key;
  final NotificationPhase phase;

  /// 'yyyy-MM-dd' of the due / expiry date this reminder is about.
  final String dueDate;

  /// False when the user switched this single reminder off.
  final bool enabled;

  /// True when the planned time already passed earlier today: show it now
  /// (once) instead of dropping it.
  final bool catchUp;

  @override
  bool operator ==(Object other) =>
      other is PlannedNotification &&
      other.id == id &&
      other.when == when &&
      other.title == title &&
      other.body == body &&
      other.kind == kind &&
      other.key == key &&
      other.phase == phase &&
      other.enabled == enabled;

  @override
  int get hashCode =>
      Object.hash(id, when, title, body, kind, key, phase, enabled);

  @override
  String toString() => 'PlannedNotification($id, $when, $title)';
}

/// Stable positive 31-bit id from [key] (FNV-1a). Same key => same id, so
/// rescheduling is idempotent.
int stableNotificationId(String key) {
  var hash = 0x811c9dc5;
  for (final unit in key.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  return hash & 0x7fffffff;
}

/// Key for one reminder: source, entity, due date and phase.
String reminderKey(
  String source,
  int entityId,
  String dueDate,
  NotificationPhase phase,
) => '$source|$entityId|$dueDate|${phase.name}';

/// Id for a scheduled reminder: kind + entity + date.
int reminderNotificationId(String kind, int entityId, String dateKey) =>
    stableNotificationId('$kind|$entityId|$dateKey');
