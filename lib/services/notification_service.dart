// Local reminders: medicines, next INR test, appointments.
//
// Fully on-device. Uses inexact alarms (no SCHEDULE_EXACT_ALARM permission
// needed); reminders may arrive a few minutes late. Time zone is fixed to
// Asia/Kolkata because the target population is in India.
// Notification text is deliberately generic ("CardioConnect reminder") on the
// lock screen to avoid exposing health details.

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../core/i18n.dart';
import '../domain/models.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  Future<void> init() async {
    if (_ready) return;
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata'));
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    _ready = true;
  }

  Future<bool> requestPermission() async {
    final impl = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    return await impl?.requestNotificationsPermission() ?? false;
  }

  NotificationDetails get _details => const NotificationDetails(
        android: AndroidNotificationDetails(
          'cc_reminders',
          'Reminders',
          channelDescription: 'Medicine, INR test and appointment reminders',
          importance: Importance.high,
          priority: Priority.high,
          visibility: NotificationVisibility.private,
        ),
      );

  Future<void> cancelAll() => _plugin.cancelAll();

  /// Rebuilds all reminders for a patient. Call after login and after any
  /// clinician change to medicines/plan/appointments.
  Future<void> rescheduleForPatient({
    required Strings t,
    required List<Medication> medications,
    required DateTime? nextInrDate,
    required List<Appointment> appointments,
    required bool remindersConsented,
  }) async {
    await init();
    await _plugin.cancelAll();
    if (!remindersConsented) return;
    var id = 1;

    for (final m in medications.where((m) => m.isActive)) {
      for (final hhmm in m.reminderTimes) {
        final parts = hhmm.split(':');
        final h = int.tryParse(parts[0]) ?? 8;
        final min = parts.length > 1 ? int.tryParse(parts[1]) ?? 0 : 0;
        await _plugin.zonedSchedule(
          id++,
          t.get('notif.title'),
          t.get('notif.medicine', {'name': m.name}),
          _nextInstanceOf(h, min),
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          matchDateTimeComponents: DateTimeComponents.time,
        );
      }
    }

    if (nextInrDate != null) {
      // Evening before and morning of the test.
      final day = tz.TZDateTime(tz.local, nextInrDate.year, nextInrDate.month, nextInrDate.day);
      for (final when in [
        day.subtract(const Duration(hours: 5)), // 19:00 previous day
        day.add(const Duration(hours: 7)), // 07:00 same day
      ]) {
        if (when.isAfter(tz.TZDateTime.now(tz.local))) {
          await _plugin.zonedSchedule(
            id++,
            t.get('notif.title'),
            t.get('notif.inr'),
            when,
            _details,
            androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
            uiLocalNotificationDateInterpretation:
                UILocalNotificationDateInterpretation.absoluteTime,
          );
        }
      }
    }

    for (final a in appointments) {
      final when = tz.TZDateTime.from(a.dateTime, tz.local)
          .subtract(const Duration(hours: 18));
      if (when.isAfter(tz.TZDateTime.now(tz.local))) {
        await _plugin.zonedSchedule(
          id++,
          t.get('notif.title'),
          t.get('notif.appointment'),
          when,
          _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
      }
    }
  }

  tz.TZDateTime _nextInstanceOf(int hour, int minute) {
    final now = tz.TZDateTime.now(tz.local);
    var s = tz.TZDateTime(tz.local, now.year, now.month, now.day, hour, minute);
    if (!s.isAfter(now)) s = s.add(const Duration(days: 1));
    return s;
  }
}
