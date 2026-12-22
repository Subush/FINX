import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Safe notification wrapper for Pomodoro alerts and revision reminders.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const int _pomodoroOngoingId = 1001;
  static const int _pomodoroAlertId = 1002;
  static const int _revisionReminderId = 2001;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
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
        channelDescription: 'Reminders for topics due for spaced revision',
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      );
      await _plugin.show(
        id: _revisionReminderId,
        title: 'Revision due in FINX',
        body: '$dueCount topic${dueCount == 1 ? '' : 's'} scheduled for review today.',
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }
}
