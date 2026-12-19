import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/task.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(tzInfo.identifier));

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
      );
      await _plugin.initialize(settings);
      _initialized = true;
    } catch (_) {
      // Safe no-op in headless/test environments
    }
  }

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    if (!_initialized) return false;

    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        return granted ?? true;
      }
      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final granted = await ios.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        return granted ?? true;
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> syncAllTasks({
    required List<TodoTask> tasks,
    required bool enabled,
    required NotificationScope scope,
    required TaskReminder defaultLeadTime,
  }) async {
    if (kIsWeb || !_initialized) return;

    try {
      await _plugin.cancelAll();
      if (!enabled) return;

      final now = DateTime.now();
      var notifId = 100;

      for (final task in tasks) {
        if (task.isCompleted) continue;

        final TaskReminder effectiveReminder;
        if (scope == NotificationScope.onlyMarked) {
          if (task.reminder == TaskReminder.none) continue;
          effectiveReminder = task.reminder;
        } else {
          effectiveReminder = task.reminder != TaskReminder.none
              ? task.reminder
              : (defaultLeadTime == TaskReminder.none
                  ? TaskReminder.atTime
                  : defaultLeadTime);
        }

        final notifyAt = task.dueDate.subtract(effectiveReminder.leadDuration);
        if (!notifyAt.isAfter(now)) continue;

        final scheduledTz = tz.TZDateTime.from(notifyAt, tz.local);
        final timeStr = DateFormat('h:mm a').format(task.dueDate);

        const androidDetails = AndroidNotificationDetails(
          'dps_todo_reminders',
          'Task Reminders',
          channelDescription: 'Scheduled reminders for DPS TODO tasks',
          importance: Importance.high,
          priority: Priority.high,
        );
        const darwinDetails = DarwinNotificationDetails();
        const details = NotificationDetails(
          android: androidDetails,
          iOS: darwinDetails,
          macOS: darwinDetails,
        );

        await _plugin.zonedSchedule(
          notifId++,
          task.title,
          '${task.category.label} · Due at $timeStr',
          scheduledTz,
          details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        );
      }
    } catch (_) {
      // Ignore scheduling errors in unsupported environments
    }
  }
}
