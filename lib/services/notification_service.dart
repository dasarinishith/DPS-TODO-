import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/task.dart';

/// Centralised notification service.
///
/// Key design decisions:
/// - Each task maps to a **stable** notification ID via [TodoTask.notificationId],
///   so we can cancel individual task notifications without affecting others.
/// - [syncAllTasks] cancels only the specific IDs it previously managed rather
///   than calling cancelAll(), which would wipe unrelated notifications.
/// - Timezone is initialised once and reused across all scheduling calls.
/// - All errors are caught and logged in debug mode; production is silent.
/// - The `last*` hook fields record the most recent scheduling/cancellation
///   requests so unit tests can verify lifecycle behaviour without a device.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionGranted = false;
  bool _permissionChecked = false;

  /// iOS keeps only 64 pending local notifications per app.
  static const int maxIosPendingNotifications = 64;

  /// Whether the platform permission check/request has actually run.
  bool get permissionChecked => _permissionChecked;

  /// Whether notification permission is currently granted.
  bool get permissionGranted => _permissionGranted;

  /// Whether notification permission was explicitly denied on a real platform.
  bool get permissionDenied => _permissionChecked && !_permissionGranted;

  // ── Test/debug hooks ─────────────────────────────────────────────────────
  /// Task id passed to the most recent [scheduleTaskReminder] call.
  String? lastScheduledTaskId;
  /// Notification id of the most recent successful schedule request target.
  int? lastScheduledNotificationId;
  /// Notification id of the most recent cancellation request.
  int? lastCancelledNotificationId;
  /// Notification IDs chosen for scheduling in the most recent [syncAllTasks].
  List<int> lastSyncedScheduledIds = const [];
  /// Notification IDs marked for cancellation in the most recent [syncAllTasks].
  List<int> lastSyncedCancelledIds = const [];
  /// Total number of [syncAllTasks] invocations (useful in tests).
  int syncCallCount = 0;
  /// Total number of [cancelAll] invocations (useful in tests).
  int cancelAllCallCount = 0;

  static const String _channelId = 'dps_todo_reminders';
  static const String _channelName = 'Task Reminders';
  static const String _channelDesc =
      'Scheduled reminders for DPS TODO tasks';

  static const String _alarmChannelId = 'dps_todo_alarms';
  static const String _alarmChannelName = 'Task Alarms';
  static const String _alarmChannelDesc =
      'Loud ringing alarms for important DPS TODO tasks';

  // ── Initialisation ──────────────────────────────────────────────────────

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
      final tzId = await FlutterTimezone.getLocalTimezone();
      try {
        tz.setLocalLocation(tz.getLocation(tzId.identifier));
      } catch (_) {
        tz.setLocalLocation(tz.UTC);
      }

      const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinInit = DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
        defaultPresentAlert: true,
        defaultPresentBadge: true,
        defaultPresentSound: true,
      );
      // Windows desktop notifications require app identity for the
      // notification registry (name, AUMID, and a stable GUID).
      const windowsInit = WindowsInitializationSettings(
        appName: 'DPS TODO',
        appUserModelId: 'com.dpstodo.dps_todo',
        guid: '8c4f2a51-9b3d-4e6a-b7f1-2d9c0a5e8b33',
      );
      const settings = InitializationSettings(
        android: androidInit,
        iOS: darwinInit,
        macOS: darwinInit,
        windows: windowsInit,
      );

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onNotificationTap,
        onDidReceiveBackgroundNotificationResponse:
            notificationBackgroundTapHandler,
      );

      await _ensureAndroidChannel();

      _initialized = true;
      if (kDebugMode) {
        debugPrint('[NotificationService] Initialized successfully.');
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[NotificationService] Init error: $e\n$st');
      }
    }
  }

  Future<void> _ensureAndroidChannel() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    const channel = AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: _channelDesc,
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );
    await android.createNotificationChannel(channel);

    const alarmChannel = AndroidNotificationChannel(
      _alarmChannelId,
      _alarmChannelName,
      description: _alarmChannelDesc,
      importance: Importance.max,
      playSound: true,
      enableVibration: true,
      audioAttributesUsage: AudioAttributesUsage.alarm,
    );
    await android.createNotificationChannel(alarmChannel);
  }

  // ── Permission handling ─────────────────────────────────────────────────

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    if (!_initialized) return false;

    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        _permissionChecked = true;
        _permissionGranted = granted ?? false;
        return _permissionGranted;
      }

      final ios = _plugin.resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin>();
      if (ios != null) {
        final granted = await ios.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
        _permissionChecked = true;
        _permissionGranted = granted ?? false;
        return _permissionGranted;
      }

      _permissionChecked = true;
      _permissionGranted = true;
      return true;
    } catch (e) {
      if (kDebugMode) debugPrint('[NotificationService] Permission error: $e');
      return false;
    }
  }

  // ── Effective reminder resolution ────────────────────────────────────────

  /// Resolves the reminder that applies to [task] given global preferences:
  /// an explicit task-level reminder wins; otherwise the global default lead
  /// time applies only when the scope covers all tasks.
  static TaskReminder effectiveReminder(
    TodoTask task,
    NotificationScope scope,
    TaskReminder defaultLeadTime,
  ) {
    if (task.reminder != TaskReminder.none) return task.reminder;
    if (scope == NotificationScope.onlyMarked) return TaskReminder.none;
    return defaultLeadTime == TaskReminder.none
        ? TaskReminder.atTime
        : defaultLeadTime;
  }

  // ── Per-task scheduling ─────────────────────────────────────────────────

  /// Schedules a notification for [task] according to its reminder setting.
  /// Cancels any existing notification for the same task ID first.
  Future<void> scheduleTaskReminder(TodoTask task) async {
    lastScheduledTaskId = task.id;
    lastScheduledNotificationId = task.notificationId;
    if (kIsWeb || !_initialized) return;

    await cancelTaskReminder(task.notificationId);
    if (task.isCompleted) return;
    if (task.reminder == TaskReminder.none) return;

    final notifyAt = task.dueDate.subtract(task.reminder.leadDuration);
    if (!notifyAt.isAfter(DateTime.now())) {
      if (kDebugMode) {
        debugPrint(
          '[NotificationService] Reminder for "${task.title}" is in the past, '
          'skipping.',
        );
      }
      return;
    }

    await _scheduleAt(
      id: task.notificationId,
      title: task.title,
      body: _buildBody(task),
      scheduledTime: notifyAt,
      isAlarm: task.isAlarm,
    );
  }

  /// Schedules a reminder for [task] honouring global scope/default reminder
  /// preferences in addition to the task-level reminder. Used by TaskStore so
  /// reschedules behave identically to a full notification sync.
  Future<void> scheduleTaskReminderWithDefaults({
    required TodoTask task,
    required NotificationScope scope,
    required TaskReminder defaultLeadTime,
  }) async {
    lastScheduledTaskId = task.id;
    lastScheduledNotificationId = task.notificationId;
    if (kIsWeb || !_initialized) return;

    await cancelTaskReminder(task.notificationId);
    if (task.isCompleted) return;

    final effective = effectiveReminder(task, scope, defaultLeadTime);
    if (effective == TaskReminder.none) return;

    final notifyAt = task.dueDate.subtract(effective.leadDuration);
    if (!notifyAt.isAfter(DateTime.now())) {
      if (kDebugMode) {
        debugPrint(
          '[NotificationService] Reminder for "${task.title}" resolves to a '
          'past time, skipping.',
        );
      }
      return;
    }

    await _scheduleAt(
      id: task.notificationId,
      title: task.title,
      body: _buildBody(task),
      scheduledTime: notifyAt,
      isAlarm: task.isAlarm,
    );
  }

  /// Cancels the pending notification for a single task.
  Future<void> cancelTaskReminder(int notificationId) async {
    lastCancelledNotificationId = notificationId;
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: notificationId);
      if (kDebugMode) {
        debugPrint(
          '[NotificationService] Cancelled notification #$notificationId',
        );
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[NotificationService] Cancel error: $e');
    }
  }

  /// Cancels all pending notifications managed by the plugin.
  /// Used once during migration from the legacy colliding hash IDs.
  Future<void> cancelAll() async {
    cancelAllCallCount++;
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancelAll();
      if (kDebugMode) {
        debugPrint('[NotificationService] Cancelled all pending notifications');
      }
    } catch (e) {
      if (kDebugMode) debugPrint('[NotificationService] cancelAll error: $e');
    }
  }

  /// Computes which tasks should be scheduled vs cancelled given [enabled],
  /// [scope], [defaultLeadTime], [now], and an optional [maxPending] cap
  /// (used for iOS's 64-notification limit).
  static ({
    List<({TodoTask task, DateTime notifyAt})> toSchedule,
    List<int> toCancel,
  }) planSync({
    required List<TodoTask> tasks,
    required bool enabled,
    required NotificationScope scope,
    required TaskReminder defaultLeadTime,
    required DateTime now,
    int? maxPending,
  }) {
    final candidates = <({TodoTask task, DateTime notifyAt})>[];
    final toCancel = <int>[];

    for (final task in tasks) {
      final effective = effectiveReminder(task, scope, defaultLeadTime);
      final shouldHaveNotification =
          enabled && !task.isCompleted && effective != TaskReminder.none;

      if (!shouldHaveNotification) {
        toCancel.add(task.notificationId);
        continue;
      }

      final notifyAt = task.dueDate.subtract(effective.leadDuration);
      if (!notifyAt.isAfter(now)) {
        toCancel.add(task.notificationId);
        continue;
      }

      candidates.add((task: task, notifyAt: notifyAt));
    }

    candidates.sort((a, b) {
      final timeCmp = a.notifyAt.compareTo(b.notifyAt);
      if (timeCmp != 0) return timeCmp;
      final prioCmp =
          b.task.priority.index.compareTo(a.task.priority.index);
      if (prioCmp != 0) return prioCmp;
      return a.task.notificationId.compareTo(b.task.notificationId);
    });

    if (maxPending != null && candidates.length > maxPending) {
      final overflow = candidates.sublist(maxPending);
      for (final item in overflow) {
        toCancel.add(item.task.notificationId);
      }
      return (
        toSchedule: candidates.sublist(0, maxPending),
        toCancel: toCancel,
      );
    }

    return (toSchedule: candidates, toCancel: toCancel);
  }

  // ── Full sync ───────────────────────────────────────────────────────────

  /// Reconciles all pending notifications with the current task list.
  /// Uses per-task IDs so only the relevant notifications change.
  /// On iOS, caps scheduled notifications to the soonest 64 and cancels any
  /// overflow so newer sooner reminders are never dropped.
  Future<void> syncAllTasks({
    required List<TodoTask> tasks,
    required bool enabled,
    required NotificationScope scope,
    required TaskReminder defaultLeadTime,
    DateTime? now,
    int? maxPendingNotifications,
  }) async {
    syncCallCount++;
    final effectiveCap = maxPendingNotifications ??
        (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? maxIosPendingNotifications
            : null);
    final plan = planSync(
      tasks: tasks,
      enabled: enabled,
      scope: scope,
      defaultLeadTime: defaultLeadTime,
      now: now ?? DateTime.now(),
      maxPending: effectiveCap,
    );
    lastSyncedScheduledIds =
        plan.toSchedule.map((e) => e.task.notificationId).toList();
    lastSyncedCancelledIds = List<int>.from(plan.toCancel);

    if (kIsWeb || !_initialized) return;

    try {
      for (final id in plan.toCancel) {
        await cancelTaskReminder(id);
      }
      for (final item in plan.toSchedule) {
        await _scheduleAt(
          id: item.task.notificationId,
          title: item.task.title,
          body: _buildBody(item.task),
          scheduledTime: item.notifyAt,
          isAlarm: item.task.isAlarm,
        );
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('[NotificationService] syncAllTasks error: $e\n$st');
      }
    }
  }

  // ── Internal helpers ────────────────────────────────────────────────────

  String _buildBody(TodoTask task) {
    final timeStr = DateFormat('h:mm a').format(task.dueDate);
    final parts = <String>[task.category.label, 'Due at $timeStr'];
    if (task.description.isNotEmpty) {
      final truncated = task.description.length > 60
          ? '${task.description.substring(0, 60)}…'
          : task.description;
      parts.add(truncated);
    }
    return parts.join(' · ');
  }

  Future<void> _scheduleAt({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    bool isAlarm = false,
  }) async {
    try {
      final scheduledTz = tz.TZDateTime.from(scheduledTime, tz.local);

      final androidDetails = isAlarm
          ? AndroidNotificationDetails(
              _alarmChannelId,
              _alarmChannelName,
              channelDescription: _alarmChannelDesc,
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.alarm,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              fullScreenIntent: true,
              autoCancel: true,
              additionalFlags: Int32List.fromList(const [4]), // FLAG_INSISTENT
              ticker: 'DPS TODO alarm',
              styleInformation: const BigTextStyleInformation(''),
            )
          : const AndroidNotificationDetails(
              _channelId,
              _channelName,
              channelDescription: _channelDesc,
              importance: Importance.high,
              priority: Priority.high,
              ticker: 'DPS TODO reminder',
              styleInformation: BigTextStyleInformation(''),
            );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );
      final details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
      );

      var scheduleMode = isAlarm
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle;
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android != null && !isAlarm) {
        try {
          final canExact = await android.canScheduleExactNotifications();
          if (canExact == true) {
            scheduleMode = AndroidScheduleMode.exactAllowWhileIdle;
          }
        } catch (_) {
          // Fall back cleanly to inexactAllowWhileIdle.
        }
      }

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledTz,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        payload: 'dps_todo_task',
      );

      if (kDebugMode) {
        debugPrint(
          '[NotificationService] Scheduled #$id "$title" at $scheduledTime',
        );
      }
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[NotificationService] Schedule error for #$id: $e');
      }
    }
  }

  static void _onNotificationTap(NotificationResponse response) {
    if (kDebugMode) {
      debugPrint(
        '[NotificationService] Notification tapped: id=${response.id}, '
        'payload=${response.payload}',
      );
    }
  }
}

/// Top-level handler required for background notification taps on Android.
@pragma('vm:entry-point')
void notificationBackgroundTapHandler(NotificationResponse response) {
  if (kDebugMode) {
    debugPrint(
      '[NotificationService] Background notification tapped: '
      'id=${response.id}',
    );
  }
}
