import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:shared_preferences/shared_preferences.dart';

import '../domain/notification_models.dart';
import '../domain/notification_sound.dart';

/// Thin seam over the notification plugin so logic is testable.
abstract class NotificationGateway {
  Future<void> init();

  /// Asks for POST_NOTIFICATIONS (Android 13+). Returns whether granted.
  Future<bool> requestPermission();

  /// Calls [onTap] with the payload of a tapped notification, including the
  /// one that started the app.
  Future<void> listenForTaps(void Function(String payload) onTap);

  /// Schedules (inexact, no exact-alarm permission). Same id replaces.
  /// With [repeatDaily] it fires every day at the time of day of [when].
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.recurring,
    bool repeatDaily = false,
    String? payload,
  });

  Future<void> cancel(int id);
  Future<void> cancelAll();

  Future<void> show({
    required int id,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.budget,
  });
}

/// Real implementation backed by flutter_local_notifications.
class LocalNotificationGateway implements NotificationGateway {
  LocalNotificationGateway([
    FlutterLocalNotificationsPlugin? plugin,
    this._prefs,
  ]) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Source of the user's chosen sounds (default sound when null).
  final SharedPreferences? _prefs;
  bool _initialised = false;
  bool _launchChecked = false;
  void Function(String payload)? _onTap;

  void _tapped(String? payload) {
    if (payload != null) _onTap?.call(payload);
  }

  @override
  Future<void> listenForTaps(void Function(String payload) onTap) async {
    _onTap = onTap;
    await init();
    if (_launchChecked) return;
    _launchChecked = true;
    final launch = await _plugin.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _tapped(launch!.notificationResponse?.payload);
    }
  }

  @override
  Future<void> init() async {
    if (_initialised) return;
    tzdata.initializeTimeZones();
    try {
      final info = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(info.identifier));
    } catch (_) {
      // Fall back to UTC-based tz.local; times may be offset on odd devices.
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('ic_stat_mybudget'),
      ),
      onDidReceiveNotificationResponse: (r) => _tapped(r.payload),
    );
    _initialised = true;
  }

  NotificationDetails _details(NotificationKind kind) {
    final budget = kind == NotificationKind.budget;
    final sounds = _prefs == null
        ? const NotificationSounds()
        : NotificationSounds.load(_prefs);
    final daily = kind == NotificationKind.dailyExpense;
    final sound = budget ? sounds.budget : sounds.reminders;
    // Its own channel, so Android settings can control it separately.
    final (baseId, name, description) = budget
        ? (
            NotificationChannels.budget,
            NotificationChannels.budgetName,
            NotificationChannels.budgetDescription,
          )
        : daily
        ? (
            NotificationChannels.dailyExpense,
            NotificationChannels.dailyExpenseName,
            NotificationChannels.dailyExpenseDescription,
          )
        : (
            NotificationChannels.reminders,
            NotificationChannels.remindersName,
            NotificationChannels.remindersDescription,
          );
    return NotificationDetails(
      android: AndroidNotificationDetails(
        // A channel's sound is fixed once created, so each sound choice
        // uses its own channel id.
        '$baseId${sound.channelSuffix}',
        name,
        channelDescription: description,
        importance: Importance.high,
        priority: Priority.high,
        playSound: !sound.isSilent,
        sound: (sound.isDefault || sound.isSilent)
            ? null
            : UriAndroidNotificationSound(sound.uri!),
      ),
    );
  }

  @override
  Future<bool> requestPermission() async {
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android == null) return true;
    return await android.requestNotificationsPermission() ?? false;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.recurring,
    bool repeatDaily = false,
    String? payload,
  }) async {
    await init();
    await _plugin.zonedSchedule(
      id: id,
      scheduledDate: tz.TZDateTime.from(when, tz.local),
      notificationDetails: _details(kind),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      title: title,
      body: body,
      payload: payload,
      matchDateTimeComponents: repeatDaily ? DateTimeComponents.time : null,
    );
  }

  @override
  Future<void> cancel(int id) async {
    await init();
    await _plugin.cancel(id: id);
  }

  @override
  Future<void> cancelAll() async {
    await init();
    await _plugin.cancelAll();
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.budget,
  }) async {
    await init();
    await _plugin.show(
      id: id,
      title: title,
      body: body,
      notificationDetails: _details(kind),
    );
  }
}

/// In-memory fake for tests.
class FakeNotificationGateway implements NotificationGateway {
  FakeNotificationGateway({this.permissionGranted = true});

  bool permissionGranted;
  int initCalls = 0;
  int permissionRequests = 0;
  int scheduleCalls = 0;
  int cancelCalls = 0;
  int cancelAllCalls = 0;

  /// Currently pending scheduled notifications by id.
  final Map<int, PlannedNotification> scheduled = {};

  /// Everything shown immediately, in order.
  final List<PlannedNotification> shown = [];

  /// Ids scheduled to repeat every day, and the payload of each id.
  final Set<int> dailyIds = {};
  final Map<int, String?> payloads = {};

  /// Set by [listenForTaps]; call it to simulate a tap.
  void Function(String payload)? onTap;

  @override
  Future<void> listenForTaps(void Function(String payload) onTap) async {
    this.onTap = onTap;
  }

  @override
  Future<void> init() async => initCalls++;

  @override
  Future<bool> requestPermission() async {
    permissionRequests++;
    return permissionGranted;
  }

  @override
  Future<void> schedule({
    required int id,
    required DateTime when,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.recurring,
    bool repeatDaily = false,
    String? payload,
  }) async {
    scheduleCalls++;
    payloads[id] = payload;
    repeatDaily ? dailyIds.add(id) : dailyIds.remove(id);
    scheduled[id] = PlannedNotification(
      id: id,
      when: when,
      title: title,
      body: body,
      kind: kind,
    );
  }

  @override
  Future<void> cancel(int id) async {
    cancelCalls++;
    scheduled.remove(id);
    dailyIds.remove(id);
  }

  @override
  Future<void> cancelAll() async {
    cancelAllCalls++;
    scheduled.clear();
    dailyIds.clear();
  }

  @override
  Future<void> show({
    required int id,
    required String title,
    required String body,
    NotificationKind kind = NotificationKind.budget,
  }) async {
    shown.add(
      PlannedNotification(
        id: id,
        when: DateTime.now(),
        title: title,
        body: body,
        kind: kind,
      ),
    );
  }
}
