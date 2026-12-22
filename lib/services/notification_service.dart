import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:intl/intl.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../models/task.dart';

// ── Health status ─────────────────────────────────────────────────────────

/// Result of checking whether the device is properly configured to deliver
/// standard (non-alarm) notifications reliably.
class NotificationHealthStatus {
  const NotificationHealthStatus({
    required this.appNotificationsEnabled,
    required this.channelImportance,
    required this.exactAlarmsGranted,
    required this.batteryOptimisationExempt,
    required this.channelExists,
  });

  /// Whether the user has not blocked all notifications for this app.
  final bool appNotificationsEnabled;

  /// Importance level reported by Android for the standard reminder channel.
  /// Null when the channel does not exist or platform is non-Android.
  final int? channelImportance;

  /// Whether the app holds the exact-alarm permission (Android 12+).
  /// Null when the check is not applicable (older Android / non-Android).
  final bool? exactAlarmsGranted;

  /// Whether the app is exempt from Android battery optimisation (Doze).
  /// Null when not determinable.
  final bool? batteryOptimisationExempt;

  /// Whether the standard reminder channel currently exists on this device.
  final bool channelExists;

  /// True when every checked condition passes.
  bool get isHealthy =>
      appNotificationsEnabled &&
      channelExists &&
      (channelImportance == null || channelImportance! >= 3) && // ≥ IMPORTANCE_DEFAULT
      (exactAlarmsGranted == null || exactAlarmsGranted!) &&
      (batteryOptimisationExempt == null || batteryOptimisationExempt!);

  @override
  String toString() => 'NotificationHealthStatus('
      'appEnabled=$appNotificationsEnabled, '
      'channelImportance=$channelImportance, '
      'exactAlarms=$exactAlarmsGranted, '
      'batteryExempt=$batteryOptimisationExempt, '
      'channelExists=$channelExists)';
}

// ── Service ───────────────────────────────────────────────────────────────

/// Centralised notification service.
///
/// Design decisions:
///
/// **Channel versioning** — Android ignores `createNotificationChannel` calls
/// that try to change importance/sound/vibration after the user has seen the
/// channel for the first time.  The original `dps_todo_reminders` channel
/// may therefore be stuck at a muted/low-importance state on existing
/// devices.  We now use `dps_todo_reminders_v2` and delete the legacy channel
/// on first run.
///
/// **Scheduling mode for standard reminders** — `inexactAllowWhileIdle` lets
/// Android batch and delay notifications by minutes to hours under Doze.
/// We use `exactAllowWhileIdle` for standard reminders instead — it fires
/// on time, requires `SCHEDULE_EXACT_ALARM` (already in the manifest), and
/// does not show a persistent full-screen alarm UI (that is reserved for
/// `alarmClock` mode, which is used only for the alarm path).  When the
/// permission is explicitly denied on Android 13+ we fall back gracefully to
/// `inexactAllowWhileIdle` and log a warning.
///
/// **Alarm path** — `alarmClock` mode + alarm channel unchanged.
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool _permissionGranted = false;
  bool _permissionChecked = false;

  /// Cached result of the exact-alarm permission check.  Null until checked.
  bool? _exactAlarmsGranted;

  /// Test seam: when non-null, permission checks return this value without
  /// touching platform channels.  Never set in production code paths.
  bool? debugExactAlarmsOverride;

  /// Whether exact-alarm permission was checked since init.
  bool get exactAlarmPermissionChecked => _exactAlarmsGranted != null;

  /// Whether exact-alarm permission is currently granted (Android 12+).
  /// Null when the check has not run or is not applicable.
  bool? get exactAlarmsGranted => _exactAlarmsGranted;

  /// iOS keeps only 64 pending local notifications per app.
  static const int maxIosPendingNotifications = 64;

  bool get permissionChecked => _permissionChecked;
  bool get permissionGranted => _permissionGranted;
  bool get permissionDenied => _permissionChecked && !_permissionGranted;

  // ── Test / debug hooks ───────────────────────────────────────────────────
  String? lastScheduledTaskId;
  int? lastScheduledNotificationId;
  int? lastCancelledNotificationId;
  List<int> lastSyncedScheduledIds = const [];
  List<int> lastSyncedCancelledIds = const [];
  int syncCallCount = 0;
  int cancelAllCallCount = 0;

  /// Scheduling mode that was resolved for the most recent standard reminder.
  /// Populated during tests so callers can assert which mode was chosen.
  AndroidScheduleMode? lastResolvedScheduleMode;

  // ── Channel identifiers ──────────────────────────────────────────────────

  /// Current (v2) standard reminder channel.
  static const String reminderChannelId = 'dps_todo_reminders_v2';
  static const String reminderChannelName = 'Task Reminders';
  static const String _reminderChannelDesc =
      'Scheduled reminders for DPS TODO tasks';

  /// Legacy channel — deleted on first run to clear stuck muted settings.
  static const String legacyReminderChannelId = 'dps_todo_reminders';

  /// Alarm channel — unchanged.
  static const String _alarmChannelId = 'dps_todo_alarms';
  static const String _alarmChannelName = 'Task Alarms';
  static const String _alarmChannelDesc =
      'Loud ringing alarms for important DPS TODO tasks';

  // ── Initialisation ───────────────────────────────────────────────────────

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      tz.initializeTimeZones();
      try {
        final tzId = await FlutterTimezone.getLocalTimezone();
        tz.setLocalLocation(tz.getLocation(tzId.identifier));
      } catch (_) {
        // Platform channel unavailable — keep UTC fallback.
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

      // Pre-flight: the platform interface must be initialised (it is not in
      // headless tests). Calling initialize/zonedSchedule without it can
      // leave a never-completing future, so bail out instead of awaiting.
      if (!_isPlatformInterfaceReady) {
        _initialized = false;
        return;
      }

      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: _onNotificationTap,
        onDidReceiveBackgroundNotificationResponse:
            notificationBackgroundTapHandler,
      );

      await _setupAndroidChannels();
      await _checkExactAlarmPermission();

      _initialized = true;
      _log('Initialized. exactAlarms=$_exactAlarmsGranted');
    } catch (e, st) {
      _log('Init error: $e\n$st', alwaysLog: false);
    }
  }

  Future<void> _setupAndroidChannels() async {
    final android = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;

    // Delete the old channel so Android uses fresh settings on v2.
    // createNotificationChannel on an existing channel is a no-op for
    // importance/sound changes, so we cannot fix it without deleting first.
    try {
      await android.deleteNotificationChannel(
        channelId: legacyReminderChannelId,
      );
      _log('Deleted legacy channel $legacyReminderChannelId');
    } catch (_) {/* channel may not exist — harmless */}

    // Standard reminder channel (v2): high importance + sound + vibration.
    const reminderChannel = AndroidNotificationChannel(
      reminderChannelId,
      reminderChannelName,
      description: _reminderChannelDesc,
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
      showBadge: true,
    );
    await android.createNotificationChannel(reminderChannel);

    // Alarm channel: max importance, alarm audio attributes, full-screen intent.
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

  /// Probes the exact-alarm permission and caches the result.
  Future<void> _checkExactAlarmPermission() async {
    if (kIsWeb) return;
    final override = debugExactAlarmsOverride;
    if (override != null) {
      _exactAlarmsGranted = override;
      return;
    }
    try {
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      final granted = await android.canScheduleExactNotifications();
      _exactAlarmsGranted = granted ?? true;
      _log('exactAlarms permission: $_exactAlarmsGranted');
    } catch (_) {
      // Platform unavailable (tests/web) or interface not initialised —
      // leave the cached state null so callers treat it as granted.
      _exactAlarmsGranted = null;
    }
  }

  /// Requests the exact-alarm permission on Android 12+ if it has not been
  /// granted.  On older Android / other platforms this is a no-op.
  Future<void> requestExactAlarmPermission() async {
    if (kIsWeb) return;
    final override = debugExactAlarmsOverride;
    if (override != null) {
      _exactAlarmsGranted = override;
      return;
    }
    try {
      await init();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      if (android == null) return;
      final already = await android.canScheduleExactNotifications();
      if (already == true) {
        _exactAlarmsGranted = true;
        return;
      }
      await android.requestExactAlarmsPermission();
      // Re-check after the request.
      final now = await android.canScheduleExactNotifications();
      _exactAlarmsGranted = now ?? false;
      _log('exactAlarms after request: $_exactAlarmsGranted');
    } catch (e) {
      _logError('requestExactAlarmPermission error: $e');
    }
  }

  /// Whether the plugin's platform interface singleton is initialised.
  /// Guards every platform await so unsupported environments (unit tests,
  /// web stubs) skip plugin calls instead of awaiting futures that may
  /// never complete.
  bool get _isPlatformInterfaceReady {
    try {
      // Accessing .instance throws LateInitializationError until a platform
      // implementation registers itself.
      FlutterLocalNotificationsPlatform.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Permission handling ──────────────────────────────────────────────────

  Future<bool> requestPermission() async {
    if (kIsWeb) return false;
    await init();
    if (!_initialized) return false;

    try {
      final android = await _resolveAndroidImpl();
      if (android != null) {
        final granted = await android.requestNotificationsPermission();
        _permissionChecked = true;
        _permissionGranted = granted ?? false;
        return _permissionGranted;
      }

      final ios = await _resolveIOSImpl();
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
      _log('Permission error: $e', alwaysLog: false);
      return false;
    }
  }

  // ── Health check ─────────────────────────────────────────────────────────

  /// Returns a [NotificationHealthStatus] that tells the UI which checks
  /// pass and which need the user's attention.
  Future<NotificationHealthStatus> checkHealth() async {
    if (kIsWeb) {
      return const NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: null,
        exactAlarmsGranted: null,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
    }

    await init();

    final android = await _resolveAndroidImpl();
    if (android == null) {
      // Non-Android (iOS/macOS/Windows) — simplified check.
      return NotificationHealthStatus(
        appNotificationsEnabled: _permissionGranted,
        channelImportance: null,
        exactAlarmsGranted: null,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
    }

    // 1. App-level notification permission.
    bool appEnabled = false;
    try {
      final granted = await android.requestNotificationsPermission();
      appEnabled = granted ?? false;
    } catch (_) {
      appEnabled = _permissionGranted;
    }

    // 2. Channel importance.
    int? channelImportance;
    bool channelExists = false;
    try {
      final channels = await android.getNotificationChannels();
      if (channels != null) {
        for (final ch in channels) {
          if (ch.id == reminderChannelId) {
            channelExists = true;
            // Importance: 5=URGENT, 4=HIGH, 3=DEFAULT, 2=LOW, 1=MIN, 0=NONE
            channelImportance = ch.importance.index;
            break;
          }
        }
      }
    } catch (_) {}

    // 3. Exact alarm permission.
    bool? exactAlarms;
    try {
      exactAlarms = await android.canScheduleExactNotifications();
      _exactAlarmsGranted = exactAlarms;
    } catch (_) {
      exactAlarms = _exactAlarmsGranted;
    }

    // 4. Battery optimisation exemption.
    // flutter_local_notifications does not expose this directly; we surface
    // null so the UI can offer a "open battery settings" button regardless.
    const bool? batteryExempt = null;

    return NotificationHealthStatus(
      appNotificationsEnabled: appEnabled,
      channelImportance: channelImportance,
      exactAlarmsGranted: exactAlarms,
      batteryOptimisationExempt: batteryExempt,
      channelExists: channelExists,
    );
  }

  // ── Platform resolver helpers (never throw, even in tests) ───────────────

  Future<AndroidFlutterLocalNotificationsPlugin?> _resolveAndroidImpl() async {
    try {
      return _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
    } catch (_) {
      return null;
    }
  }

  Future<IOSFlutterLocalNotificationsPlugin?> _resolveIOSImpl() async {
    try {
      return _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>();
    } catch (_) {
      return null;
    }
  }

  // ── Test notifications ───────────────────────────────────────────────────

  static const int _testNotificationId = 999999;
  static const int _testScheduledNotificationId = 999998;

  /// Shows a notification immediately (no scheduling).
  Future<void> showTestNotificationNow() async {
    if (kIsWeb || !_initialized) return;
    try {
      const details = NotificationDetails(
        android: AndroidNotificationDetails(
          reminderChannelId,
          reminderChannelName,
          channelDescription: _reminderChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          ticker: 'DPS TODO test',
          autoCancel: true,
        ),
        iOS: DarwinNotificationDetails(
          presentAlert: true,
          presentBadge: false,
          presentSound: true,
        ),
      );
      await _plugin.show(
        id: _testNotificationId,
        title: 'DPS TODO reminder test',
        body: 'If you see this, standard notifications are working.',
        notificationDetails: details,
        payload: 'dps_todo_test',
      );
      _log('Test notification shown immediately');
    } catch (e) {
      _logError('Test notification error: $e');
    }
  }

  /// Schedules a test notification to fire in one minute.
  Future<void> scheduleTestNotificationIn1Minute() async {
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: _testScheduledNotificationId);
    } catch (_) {}

    final fireAt = DateTime.now().add(const Duration(minutes: 1));
    try {
      await _scheduleAt(
        id: _testScheduledNotificationId,
        title: 'DPS TODO scheduled test',
        body: 'Scheduled 1 minute ago — reminder delivery is working.',
        scheduledTime: fireAt,
        isAlarm: false,
      );
      _log('Test notification scheduled for $fireAt');
    } catch (e) {
      _logError('Scheduled test notification error: $e');
    }
  }

  // ── Effective reminder resolution ────────────────────────────────────────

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

  // ── Per-task scheduling ──────────────────────────────────────────────────

  Future<void> scheduleTaskReminder(TodoTask task) async {
    lastScheduledTaskId = task.id;
    lastScheduledNotificationId = task.notificationId;
    // Record the cancel leg of the lifecycle even when the platform layer is
    // unavailable, so headless tests observe the full contract.
    await cancelTaskReminder(task.notificationId);
    if (kIsWeb || !_initialized) return;

    if (task.isCompleted) return;
    if (task.reminder == TaskReminder.none) return;

    final notifyAt = task.dueDate.subtract(task.reminder.leadDuration);
    if (!notifyAt.isAfter(DateTime.now())) {
      _log('Reminder is in the past, skipping (id=${task.notificationId})');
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

  Future<void> scheduleTaskReminderWithDefaults({
    required TodoTask task,
    required NotificationScope scope,
    required TaskReminder defaultLeadTime,
  }) async {
    lastScheduledTaskId = task.id;
    lastScheduledNotificationId = task.notificationId;
    // Cancel leg first — mirrors the live lifecycle and keeps the headless
    // hook contract observable in tests.
    await cancelTaskReminder(task.notificationId);
    if (kIsWeb || !_initialized) return;

    if (task.isCompleted) return;

    final effective = effectiveReminder(task, scope, defaultLeadTime);
    if (effective == TaskReminder.none) return;

    final notifyAt = task.dueDate.subtract(effective.leadDuration);
    if (!notifyAt.isAfter(DateTime.now())) {
      _log('Reminder resolves to past time, skipping (id=${task.notificationId})');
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

  Future<void> cancelTaskReminder(int notificationId) async {
    lastCancelledNotificationId = notificationId;
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancel(id: notificationId);
      _log('Cancelled #$notificationId');
    } catch (e) {
      _logError('Cancel error for #$notificationId: $e');
    }
  }

  Future<void> cancelAll() async {
    cancelAllCallCount++;
    if (kIsWeb || !_initialized) return;
    try {
      await _plugin.cancelAll();
      _log('Cancelled all');
    } catch (e) {
      _logError('cancelAll error: $e');
    }
  }

  // ── planSync (pure, testable) ────────────────────────────────────────────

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
      final prioCmp = b.task.priority.index.compareTo(a.task.priority.index);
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

  // ── Full sync ────────────────────────────────────────────────────────────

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
      _logError('syncAllTasks error: $e\n$st');
    }
  }

  // ── Internal helpers ─────────────────────────────────────────────────────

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

  /// Resolves the best available [AndroidScheduleMode] for a reminder.
  ///
  /// **Choice for standard reminders: `exactAllowWhileIdle`** (not
  /// `alarmClock`).
  /// - `alarmClock` is intended for hard alarms; it shows a persistent clock
  ///   icon in the status bar and takes over the screen UI metaphor.
  /// - `exactAllowWhileIdle` fires on the scheduled millisecond even during
  ///   Doze, without the alarm UI.  It requires `SCHEDULE_EXACT_ALARM`
  ///   (declared in the manifest) and the user granting exact-alarm
  ///   permission on Android 12+.
  /// - If permission is denied we fall back to `inexactAllowWhileIdle` and
  ///   log a warning so the failure is visible in release logs.
  Future<AndroidScheduleMode> resolveScheduleMode({
    required bool isAlarm,
  }) async {
    if (isAlarm) return AndroidScheduleMode.alarmClock;

    final override = debugExactAlarmsOverride;
    if (override != null) {
      return override
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle;
    }

    // Prefer cached value to avoid an IPC call per notification.
    final granted = _exactAlarmsGranted;
    if (granted == null) {
      // Permission state unknown — attempt a fresh check.
      await _checkExactAlarmPermission();
    }

    final canExact = _exactAlarmsGranted ?? true;
    if (canExact) {
      return AndroidScheduleMode.exactAllowWhileIdle;
    }

    // Exact alarm permission denied — fall back and warn.
    _logError(
      'exactAllowWhileIdle unavailable (permission denied). '
      'Falling back to inexactAllowWhileIdle — reminders may be delayed.',
    );
    return AndroidScheduleMode.inexactAllowWhileIdle;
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
      final scheduleMode = await resolveScheduleMode(isAlarm: isAlarm);
      lastResolvedScheduleMode = scheduleMode;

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
              reminderChannelId,
              reminderChannelName,
              channelDescription: _reminderChannelDesc,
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

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: scheduledTz,
        notificationDetails: details,
        androidScheduleMode: scheduleMode,
        payload: 'dps_todo_task',
      );

      _log(
        'Scheduled #$id '
        '(${isAlarm ? "alarm" : "reminder"} / $scheduleMode) at $scheduledTime',
      );
    } catch (e) {
      // Always log scheduling failures — but never include the task title in
      // release builds to avoid leaking task content to logcat.
      _logError('Schedule error for notification #$id: $e');
    }
  }

  static void _onNotificationTap(NotificationResponse response) {
    if (kDebugMode) {
      debugPrint(
        '[NotificationService] Tapped: id=${response.id} '
        'payload=${response.payload}',
      );
    }
  }

  // ── Logging ──────────────────────────────────────────────────────────────

  /// Debug-only log.  Pass [alwaysLog] true to also emit in release for
  /// serious non-sensitive failures (never include task content).
  void _log(String msg, {bool alwaysLog = true}) {
    if (kDebugMode || alwaysLog) {
      debugPrint('[NotificationService] $msg');
    }
  }

  void _logError(String msg) {
    // Always emit errors — msg must not contain task titles or personal data.
    debugPrint('[NotificationService] ERROR: $msg');
  }
}

/// Top-level handler required for background notification taps on Android.
@pragma('vm:entry-point')
void notificationBackgroundTapHandler(NotificationResponse response) {
  if (kDebugMode) {
    debugPrint(
      '[NotificationService] Background tap: id=${response.id}',
    );
  }
}
