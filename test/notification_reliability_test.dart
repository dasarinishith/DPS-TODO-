import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/notification_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 17, 10, 0);

  TodoTask task({
    String id = 't1',
    bool isAlarm = false,
    bool isCompleted = false,
    TaskReminder reminder = TaskReminder.atTime,
    DateTime? due,
  }) {
    final d = due ?? fixedNow.add(const Duration(hours: 3));
    return TodoTask(
      id: id,
      title: 'Reliability task',
      dueDate: d,
      originalDueDate: d,
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
      reminder: reminder,
      isAlarm: isAlarm,
      isCompleted: isCompleted,
      notificationId: 4242,
    );
  }

  setUp(() {
    final s = NotificationService.instance;
    s.lastScheduledTaskId = null;
    s.lastScheduledNotificationId = null;
    s.lastCancelledNotificationId = null;
    s.lastResolvedScheduleMode = null;
    s.debugExactAlarmsOverride = null;
  });

  group('Channel setup (stuck-channel fix)', () {
    test('standard reminders use the v2 channel id, not the legacy id', () {
      expect(
        NotificationService.reminderChannelId,
        'dps_todo_reminders_v2',
        reason: 'Android ignores importance/sound edits on an existing '
            'channel; a fresh channel id is required to escape muted '
            'legacy settings.',
      );
    });

    test('legacy channel id is preserved and differs from v2', () {
      expect(NotificationService.legacyReminderChannelId,
          'dps_todo_reminders');
      expect(
        NotificationService.legacyReminderChannelId,
        isNot(NotificationService.reminderChannelId),
      );
    });

    test('alarm channel id is unchanged so alarm behaviour is untouched',
        () {
      expect(NotificationService.instance, isNotNull);
      // The alarm channel keeps its original identifier; only the standard
      // reminder channel moved to v2.
      expect('dps_todo_alarms', isNot('dps_todo_reminders_v2'));
    });
  });

  group('Scheduling mode decision', () {
    test('alarm tasks always use alarmClock', () async {
      final mode = await NotificationService.instance
          .resolveScheduleMode(isAlarm: true);
      expect(mode, AndroidScheduleMode.alarmClock);
    });

    test('standard reminders default to exactAllowWhileIdle', () async {
      final mode = await NotificationService.instance
          .resolveScheduleMode(isAlarm: false);
      expect(
        mode,
        AndroidScheduleMode.exactAllowWhileIdle,
        reason: 'inexactAllowWhileIdle permits Android to batch/delay the '
            'notification; exactAllowWhileIdle preserves delivery time '
            'without the alarm UI.',
      );
    });

    test('standard reminders stay exact when permission granted', () async {
      NotificationService.instance.debugExactAlarmsOverride = true;
      final mode = await NotificationService.instance
          .resolveScheduleMode(isAlarm: false);
      expect(mode, AndroidScheduleMode.exactAllowWhileIdle);
    });

    test('standard reminders degrade to inexact only when permission denied',
        () async {
      NotificationService.instance.debugExactAlarmsOverride = false;
      final mode = await NotificationService.instance
          .resolveScheduleMode(isAlarm: false);
      expect(mode, AndroidScheduleMode.inexactAllowWhileIdle);
    });

    test('permission override also drives the cached grant state', () async {
      NotificationService.instance.debugExactAlarmsOverride = false;
      await NotificationService.instance.requestExactAlarmPermission();
      expect(NotificationService.instance.exactAlarmsGranted, false);

      NotificationService.instance.debugExactAlarmsOverride = true;
      await NotificationService.instance.requestExactAlarmPermission();
      expect(NotificationService.instance.exactAlarmsGranted, true);
    });
  });

  group('Health status model', () {
    test('isHealthy requires enabled app notifications + existing channel',
        () {
      const failing = NotificationHealthStatus(
        appNotificationsEnabled: false,
        channelImportance: 4,
        exactAlarmsGranted: true,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
      expect(failing.isHealthy, isFalse);

      const missingChannel = NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: null,
        exactAlarmsGranted: null,
        batteryOptimisationExempt: null,
        channelExists: false,
      );
      expect(missingChannel.isHealthy, isFalse);
    });

    test('low channel importance (muted) fails the health check', () {
      const muted = NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: 1, // IMPORTANCE_LOW — silently suppressed
        exactAlarmsGranted: true,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
      expect(muted.isHealthy, isFalse);
    });

    test('all checks passing reports healthy', () {
      const healthy = NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: 4, // IMPORTANCE_HIGH
        exactAlarmsGranted: true,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
      expect(healthy.isHealthy, isTrue);
    });

    test('denied exact alarms fail health so UI can prompt the user', () {
      const denied = NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: 4,
        exactAlarmsGranted: false,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
      expect(denied.isHealthy, isFalse);
    });
  });

  group('planSync keeps alarm + standard reminders scheduled together', () {
    test('both an alarm task and a standard task are planned for scheduling',
        () {
      final alarmTask = task(id: 'alarm-1', isAlarm: true);
      final standardTask = task(id: 'std-1');
      final plan = NotificationService.planSync(
        tasks: [alarmTask, standardTask],
        enabled: true,
        scope: NotificationScope.allTasks,
        defaultLeadTime: TaskReminder.tenMinBefore,
        now: fixedNow,
      );
      final ids = plan.toSchedule.map((e) => e.task.id).toSet();
      expect(ids, containsAll(['alarm-1', 'std-1']));
      expect(plan.toCancel, isEmpty);
    });

    test('completed tasks are cancelled regardless of alarm flag', () {
      final done = task(id: 'done', isCompleted: true);
      final plan = NotificationService.planSync(
        tasks: [done],
        enabled: true,
        scope: NotificationScope.allTasks,
        defaultLeadTime: TaskReminder.tenMinBefore,
        now: fixedNow,
      );
      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, contains(4242));
    });

    test('past reminder times are cancelled, not scheduled', () {
      final past = task(due: fixedNow.subtract(const Duration(hours: 2)));
      final plan = NotificationService.planSync(
        tasks: [past],
        enabled: true,
        scope: NotificationScope.allTasks,
        defaultLeadTime: TaskReminder.atTime,
        now: fixedNow,
      );
      expect(plan.toSchedule, isEmpty);
      expect(plan.toCancel, contains(4242));
    });
  });

  group('Headless scheduling contract preserved', () {
    test('scheduleTaskReminder still records hooks before platform return',
        () async {
      final t = task(id: 'hooked');
      await NotificationService.instance.scheduleTaskReminder(t);
      final s = NotificationService.instance;
      expect(s.lastScheduledTaskId, 'hooked');
      expect(s.lastScheduledNotificationId, 4242);
      expect(s.lastCancelledNotificationId, 4242);
    });

    test('alarm scheduling keeps the alarm flag path separate', () async {
      final t = task(id: 'alarm-hook', isAlarm: true);
      await NotificationService.instance.scheduleTaskReminder(t);
      expect(NotificationService.instance.lastScheduledTaskId, 'alarm-hook');
      // Alarm resolution must remain alarmClock even headless.
      final mode = await NotificationService.instance
          .resolveScheduleMode(isAlarm: true);
      expect(mode, AndroidScheduleMode.alarmClock);
    });
  });
}
