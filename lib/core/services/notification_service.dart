import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Abstraction for scheduling optional daily review and weekly exam reminders.
abstract interface class NotificationService {
  Future<void> initialize();

  Future<void> scheduleDailyReview({required int hour, required int minute});

  Future<void> cancelDailyReview();

  Future<void> scheduleWeeklyExamReminder();

  Future<void> cancelWeeklyExamReminder();
}

/// Local Android notification service using `flutter_local_notifications` v23+.
class LocalNotificationService implements NotificationService {
  LocalNotificationService({FlutterLocalNotificationsPlugin? plugin})
    : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;
  bool _initialized = false;

  static const int _dailyReviewId = 1001;
  static const int _weeklyExamId = 1002;

  static const NotificationDetails _channelDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      'deutschflow_reminders',
      'Study Reminders',
      channelDescription:
          'Optional daily Leitner review and weekly mini-exam reminders.',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
  );

  @override
  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    try {
      const settings = InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      );
      await _plugin.initialize(settings: settings);
      _initialized = true;
    } catch (_) {
      // Safe fallback when notifications are unsupported (e.g., tests/desktop).
    }
  }

  Future<void> _requestAndroidPermissionIfSupported() async {
    try {
      final androidPlugin = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      await androidPlugin?.requestNotificationsPermission();
    } catch (_) {
      // Ignore permission request failures on non-Android environments.
    }
  }

  @override
  Future<void> scheduleDailyReview({
    required int hour,
    required int minute,
  }) async {
    try {
      await initialize();
      await _requestAndroidPermissionIfSupported();
      final scheduled = _nextInstanceOfTime(hour: hour, minute: minute);
      await _plugin.zonedSchedule(
        id: _dailyReviewId,
        title: 'Zeit für Deutsch! ✨',
        body: 'Your daily Leitner cards are ready for a quick review.',
        scheduledDate: scheduled,
        notificationDetails: _channelDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    } catch (_) {
      // Never crash offline study flows if scheduling is denied by OS.
    }
  }

  @override
  Future<void> cancelDailyReview() async {
    try {
      await _plugin.cancel(id: _dailyReviewId);
    } catch (_) {
      // Ignore cancellation errors.
    }
  }

  @override
  Future<void> scheduleWeeklyExamReminder() async {
    try {
      await initialize();
      await _requestAndroidPermissionIfSupported();
      final now = tz.TZDateTime.now(tz.local);
      var scheduled = tz.TZDateTime(tz.local, now.year, now.month, now.day, 18);
      while (scheduled.weekday != DateTime.sunday || !scheduled.isAfter(now)) {
        scheduled = scheduled.add(const Duration(days: 1));
      }
      await _plugin.zonedSchedule(
        id: _weeklyExamId,
        title: 'Mini-Goethe Weekly Exam',
        body: 'Check your progress across Lesen, Hören, Schreiben & Sprechen.',
        scheduledDate: scheduled,
        notificationDetails: _channelDetails,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
      );
    } catch (_) {
      // Never crash if OS blocks scheduling.
    }
  }

  @override
  Future<void> cancelWeeklyExamReminder() async {
    try {
      await _plugin.cancel(id: _weeklyExamId);
    } catch (_) {
      // Ignore cancellation errors.
    }
  }

  tz.TZDateTime _nextInstanceOfTime({required int hour, required int minute}) {
    final now = tz.TZDateTime.now(tz.local);
    var scheduled = tz.TZDateTime(
      tz.local,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
