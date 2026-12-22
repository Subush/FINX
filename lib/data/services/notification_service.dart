import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

/// Offline-safe notification wrapper for Pomodoro alerts and scheduled revision reminders.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _tzReady = false;

  static const int _pomodoroOngoingId = 1001;
  static const int _pomodoroAlertId = 1002;
  static const int _revisionReminderId = 2001;
  static const int _dailyDigestId = 2002;

  /// Deterministic positive 31-bit notification ID from any stable string entity ID.
  static int stableIdForEntity(String entityId) {
    var hash = 0x811c9dc5;
    for (final code in entityId.codeUnits) {
      hash ^= code;
      hash = (hash * 0x01000193) & 0x7FFFFFFF;
    }
    // Keep entity reminders outside reserved system IDs (1000..2999).
    return 10000 + (hash % 2000000000);
  }

  void _ensureTimezones() {
    if (_tzReady) return;
    tz_data.initializeTimeZones();
    _tzReady = true;
  }

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      _ensureTimezones();
      const android = AndroidInitializationSettings('@mipmap/ic_launcher');
      const settings = InitializationSettings(android: android);
      await _plugin.initialize(settings: settings);
      final androidImpl = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
      await androidImpl?.requestNotificationsPermission();
      _initialized = true;
    } catch (_) {
      // Silently ignore in headless/test environments.
    }
  }

  Future<void> showPomodoroOngoing({required String title, required String body}) async {
    if (!_initialized) return;
    try {
      const androidDetails = AndroidNotificationDetails(
        'finx_pomodoro_ongoing',
        'FINX Pomodoro Timer',
        channelDescription: 'Ongoing study timer status',
        importance: Importance.low,
        priority: Priority.low,
        ongoing: true,
        onlyAlertOnce: true,
        showWhen: false,
      );
      await _plugin.show(
        id: _pomodoroOngoingId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }

  Future<void> cancelPomodoroOngoing() async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: _pomodoroOngoingId);
    } catch (_) {}
  }

  Future<void> showPomodoroFinished({required String title, required String body}) async {
    if (!_initialized) return;
    try {
      const androidDetails = AndroidNotificationDetails(
        'finx_pomodoro_alerts',
        'FINX Timer Alerts',
        channelDescription: 'Alerts when a Pomodoro or break finishes',
        importance: Importance.high,
        priority: Priority.high,
      );
      await _plugin.show(
        id: _pomodoroAlertId,
        title: title,
        body: body,
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }

  Future<void> showRevisionReminder({required int dueCount}) async {
    if (!_initialized || dueCount <= 0) return;
    try {
      const androidDetails = AndroidNotificationDetails(
        'finx_revision_reminders',
        'FINX Revision Reminders',
        channelDescription: 'Reminders for topics and PYQs due for spaced revision',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );
      await _plugin.show(
        id: _revisionReminderId,
        title: 'Revision due in FINX',
        body: '$dueCount item${dueCount == 1 ? '' : 's'} scheduled for review today.',
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }

  /// Schedules an offline revision notification using `zonedSchedule`.
  /// Falls back gracefully from exact to inexact alarms if Android 12+ exact alarm permission isn't granted.
  Future<void> scheduleRevisionNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledAt,
  }) async {
    if (!_initialized) return;
    try {
      _ensureTimezones();
      final target = tz.TZDateTime.from(scheduledAt.toUtc(), tz.UTC);
      if (target.isBefore(tz.TZDateTime.now(tz.UTC))) {
        return;
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'finx_revision_reminders',
          'FINX Revision Reminders',
          channelDescription: 'Reminders for topics and PYQs due for spaced revision',
          importance: Importance.high,
          priority: Priority.high,
        ),
      );
      try {
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: target,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        );
      } catch (_) {
        // Fallback if SCHEDULE_EXACT_ALARM isn't granted on Android 12+.
        await _plugin.zonedSchedule(
          id: id,
          title: title,
          body: body,
          scheduledDate: target,
          notificationDetails: details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {}
  }

  Future<void> cancelRevisionNotification(int id) async {
    if (!_initialized) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  Future<void> scheduleDailyDigest({
    required bool enabled,
    required int hour,
    required int minute,
    required int dueCount,
  }) async {
    if (!_initialized) return;
    try {
      if (!enabled) {
        await _plugin.cancel(id: _dailyDigestId);
        return;
      }
      _ensureTimezones();
      final now = DateTime.now();
      var next = DateTime(now.year, now.month, now.day, hour, minute);
      if (!next.isAfter(now)) {
        next = next.add(const Duration(days: 1));
      }
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          'finx_daily_digest',
          'FINX Daily Revision Digest',
          channelDescription: 'Daily summary reminder of due topics and PYQs',
          importance: Importance.defaultImportance,
          priority: Priority.defaultPriority,
        ),
      );
      final body = dueCount > 0
          ? '$dueCount item${dueCount == 1 ? '' : 's'} due for revision. Open FINX Planner.'
          : 'Review your study goals and plan today in FINX.';
      await _plugin.zonedSchedule(
        id: _dailyDigestId,
        title: 'FINX Daily Digest',
        body: body,
        scheduledDate: tz.TZDateTime.from(next.toUtc(), tz.UTC),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {}
  }
}
