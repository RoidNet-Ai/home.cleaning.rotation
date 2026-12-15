import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// One local daily reminder at the user's chosen time. No server, no account.
/// Inexact scheduling: no exact-alarm permission is requested.
abstract final class Reminder {
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static const _id = 1501;

  static Future<void> init() async {
    if (_ready || kIsWeb) return;
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
          ),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Reminder: init failed $e');
    }
  }

  static Future<bool> requestPermission() async {
    await init();
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      final granted = await android?.requestNotificationsPermission();
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      final iosGranted = await ios?.requestPermissions(
        alert: true,
        badge: false,
        sound: false,
      );
      return (granted ?? iosGranted ?? true);
    } catch (e) {
      debugPrint('Reminder: permission failed $e');
      return false;
    }
  }

  /// Schedule (or reschedule) the daily reminder. The wall-clock target is
  /// converted to UTC so no device-timezone database lookup is needed;
  /// matchDateTimeComponents.time then repeats daily at that UTC time.
  static Future<void> scheduleDaily({
    required int hour,
    required int minute,
    required String title,
    required String body,
  }) async {
    await init();
    if (!_ready) return;
    try {
      final now = DateTime.now();
      var target = DateTime(now.year, now.month, now.day, hour, minute);
      if (!target.isAfter(now)) target = target.add(const Duration(days: 1));
      final utc = target.toUtc();
      await _plugin.zonedSchedule(
        id: _id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime(
          tz.UTC,
          utc.year,
          utc.month,
          utc.day,
          utc.hour,
          utc.minute,
        ),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'daily_reminder',
            'Daily reminder',
            channelDescription: 'One gentle cleaning reminder a day',
            importance: Importance.defaultImportance,
            priority: Priority.defaultPriority,
          ),
          iOS: DarwinNotificationDetails(),
        ),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
      debugPrint('Reminder: scheduled $hour:$minute');
    } catch (e) {
      debugPrint('Reminder: schedule failed $e');
    }
  }

  static Future<void> cancel() async {
    await init();
    try {
      await _plugin.cancel(id: _id);
    } catch (_) {}
  }
}
