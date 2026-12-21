import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import '../services/notification_service.dart';
import '../services/sync_service.dart';

class ImportSummary {
  const ImportSummary({
    required this.added,
    required this.updated,
  });

  final int added;
  final int updated;

  int get total => added + updated;
}

class TaskStore extends ChangeNotifier {
  TaskStore({
    SharedPreferences? prefs,
    DateTime Function()? nowProvider,
    SyncService? syncService,
  }) : this._internal(prefs, nowProvider, syncService);

  TaskStore._internal(
    this._prefs,
    DateTime Function()? nowProvider,
    SyncService? syncService,
  )   : _nowProvider = nowProvider ?? DateTime.now,
        _syncService = syncService ?? SyncService(prefs: _prefs) {
    _syncService.addListener(_forwardSyncChange);
  }

  void _forwardSyncChange() {
    notifyListeners();
  }

  @override
  void dispose() {
    _syncService.removeListener(_forwardSyncChange);
    super.dispose();
  }

  // ── Persistence keys ────────────────────────────────────────────────────
  static const String _tasksKey = 'dps_todo_tasks_v1';
  static const String _tombstonesKey = 'dps_todo_tombstones_v1';
  static const String _tasksBackupKey = 'dps_todo_tasks_backup_raw';
  static const String _nextNotificationIdKey = 'dps_todo_next_notif_id';
  static const String _notifIdsMigratedKey = 'dps_todo_notif_ids_migrated_v2';
  static const String _notifPermissionPromptedKey =
      'dps_todo_notif_perm_prompted';
  static const String _defaultCategoryKey = 'dps_todo_default_category';
  static const String _defaultPriorityKey = 'dps_todo_default_priority';
  static const String _showCompletedHomeKey = 'dps_todo_show_completed_home';
  static const String _notificationsEnabledKey = 'dps_todo_notif_enabled';
  static const String _notificationScopeKey = 'dps_todo_notif_scope';
  static const String _defaultReminderTimeKey = 'dps_todo_notif_lead';
  static const String _themeKey = 'dps_todo_theme';
  static const String _userNameKey = 'dps_todo_username';
  static const String _cfDismissedDateKey = 'dps_todo_cf_dismissed';

  final SharedPreferences? _prefs;
  final DateTime Function() _nowProvider;
  final SyncService _syncService;

  // ── State ────────────────────────────────────────────────────────────────
  List<TodoTask> _tasks = [];
  Map<String, TodoTask> _tombstones = {};
  int _nextNotificationId = 1;
  TaskCategory _defaultCategory = TaskCategory.personal;
  TaskPriority _defaultPriority = TaskPriority.medium;
  bool _showCompletedOnHome = true;
  bool _notificationsEnabled = true;
  bool _notificationPermissionDenied = false;
  bool _notificationPermissionPrompted = false;
  NotificationScope _notificationScope = NotificationScope.allTasks;
  TaskReminder _defaultReminderTime = TaskReminder.tenMinBefore;
  ThemePreference _themePreference = ThemePreference.system;
  String _userName = '';
  String? _loadWarning;

  /// ISO date string (yyyy-MM-dd) of the last day the carry-forward prompt
  /// was dismissed by the user.
  String _cfDismissedDate = '';

  // ── Getters ──────────────────────────────────────────────────────────────
  DateTime get now => _nowProvider();
  SyncService get syncService => _syncService;
  List<TodoTask> get tasks => List.unmodifiable(_tasks);
  Map<String, TodoTask> get tombstones => Map.unmodifiable(_tombstones);
  TaskCategory get defaultCategory => _defaultCategory;
  TaskPriority get defaultPriority => _defaultPriority;
  bool get showCompletedOnHome => _showCompletedOnHome;
  bool get notificationsEnabled => _notificationsEnabled;
  bool get notificationPermissionDenied => _notificationPermissionDenied;
  bool get notificationPermissionPrompted => _notificationPermissionPrompted;
  NotificationScope get notificationScope => _notificationScope;
  TaskReminder get defaultReminderTime => _defaultReminderTime;
  ThemePreference get themePreference => _themePreference;
  String get userName => _userName;
  String? get loadWarning => _loadWarning;

  void clearLoadWarning() {
    if (_loadWarning == null) return;
    _loadWarning = null;
    notifyListeners();
  }

  /// Tomorrow's calendar date, relative to the store clock.
  DateTime get tomorrowDate => dateOnly(now).add(const Duration(days: 1));

  /// Whether the daily carry-forward prompt should be shown right now.
  ///
  /// True when unfinished tasks from before today exist AND the prompt has
  /// not already been dismissed (acted upon or kept) for the current day.
  bool get shouldShowCarryForwardPrompt {
    if (allOverdueTasks.isEmpty) return false;
    return _cfDismissedDate != _dateKey(now);
  }

  ThemeMode get themeMode {
    switch (_themePreference) {
      case ThemePreference.light:
        return ThemeMode.light;
      case ThemePreference.dark:
        return ThemeMode.dark;
      case ThemePreference.system:
        return ThemeMode.system;
    }
  }

  // ── Load ─────────────────────────────────────────────────────────────────

  Future<void> load() async {
    final prefs = _prefs;
    if (prefs != null) {
      _defaultCategory = enumByNameOrDefault(
        TaskCategory.values,
        prefs.getString(_defaultCategoryKey),
        TaskCategory.personal,
      );
      _defaultPriority = enumByNameOrDefault(
        TaskPriority.values,
        prefs.getString(_defaultPriorityKey),
        TaskPriority.medium,
      );
      _showCompletedOnHome = prefs.getBool(_showCompletedHomeKey) ?? true;
      _notificationsEnabled = prefs.getBool(_notificationsEnabledKey) ?? true;
      _notificationPermissionPrompted =
          prefs.getBool(_notifPermissionPromptedKey) ?? false;
      _notificationScope = enumByNameOrDefault(
        NotificationScope.values,
        prefs.getString(_notificationScopeKey),
        NotificationScope.allTasks,
      );
      _defaultReminderTime = enumByNameOrDefault(
        TaskReminder.values,
        prefs.getString(_defaultReminderTimeKey),
        TaskReminder.tenMinBefore,
      );
      _themePreference = enumByNameOrDefault(
        ThemePreference.values,
        prefs.getString(_themeKey),
        ThemePreference.system,
      );
      _userName = prefs.getString(_userNameKey) ?? '';
      _cfDismissedDate = prefs.getString(_cfDismissedDateKey) ?? '';
      final savedNextId = prefs.getInt(_nextNotificationIdKey);
      _nextNotificationId =
          (savedNextId != null && savedNextId > 0) ? savedNextId : 1;
      final notifIdsMigrated = prefs.getBool(_notifIdsMigratedKey) ?? false;

      final rawTasks = prefs.getString(_tasksKey);
      if (rawTasks != null) {
        final parsed = <TodoTask>[];
        var hadCorruption = false;
        var skippedCount = 0;
        var usedEnumFallback = false;

        try {
          final decoded = jsonDecode(rawTasks);
          if (decoded is! List) {
            hadCorruption = true;
          } else {
            for (final item in decoded) {
              if (item is! Map<String, dynamic>) {
                hadCorruption = true;
                skippedCount++;
                continue;
              }
              if (_hasUnknownEnum(item)) {
                usedEnumFallback = true;
              }
              try {
                parsed.add(TodoTask.fromJson(item));
              } catch (_) {
                hadCorruption = true;
                skippedCount++;
              }
            }
          }
        } catch (_) {
          hadCorruption = true;
        }

        // Back up raw data before modifying anything if any corruption occurred.
        if (hadCorruption || usedEnumFallback) {
          await prefs.setString(_tasksBackupKey, rawTasks);
          if (hadCorruption && parsed.isEmpty) {
            _loadWarning =
                'Saved task data was corrupted and could not be read. '
                'A raw backup was saved before resetting your task list.';
          } else if (hadCorruption) {
            _loadWarning =
                '$skippedCount unreadable '
                '${skippedCount == 1 ? 'task was' : 'tasks were'} skipped. '
                'A backup of your previous data was saved.';
          } else {
            _loadWarning =
                'Some saved task settings were unrecognized and reset to '
                'defaults. A backup of your previous data was saved.';
          }
        }

        // Ensure every task has a unique, persisted positive 32-bit notification ID
        // and migrated createdAt/updatedAt sync timestamps.
        final usedIds = <int>{};
        var idsChanged = false;
        var syncMetaChanged = false;
        final normalized = <TodoTask>[];
        for (final task in parsed) {
          var currentTask = task;
          if (currentTask.createdAt == null || currentTask.updatedAt == null) {
            currentTask = currentTask.copyWith(
              createdAt: currentTask.createdAt ?? currentTask.originalDueDate,
              updatedAt: currentTask.updatedAt ??
                  currentTask.completedAt ??
                  currentTask.originalDueDate,
            );
            syncMetaChanged = true;
          }
          if (currentTask.hasAssignedNotificationId &&
              usedIds.add(currentTask.notificationId)) {
            if (currentTask.notificationId >= _nextNotificationId &&
                currentTask.notificationId < TodoTask.maxNotificationId) {
              _nextNotificationId = currentTask.notificationId + 1;
            }
            normalized.add(currentTask);
          } else {
            final freshId = _allocateNotificationId(usedIds);
            normalized.add(currentTask.copyWith(notificationId: freshId));
            idsChanged = true;
          }
        }

        _tasks = normalized;
        _tombstones = _loadTombstones(prefs);

        if (hadCorruption || idsChanged || syncMetaChanged) {
          await _persistTasks();
        }

        if (!notifIdsMigrated) {
          if (_tasks.isNotEmpty) {
            await NotificationService.instance.cancelAll();
          }
          await prefs.setBool(_notifIdsMigratedKey, true);
        }

        await _syncService.loadConfig();
        await _syncNotifications();
        notifyListeners();
        return;
      }

      if (!notifIdsMigrated) {
        await prefs.setBool(_notifIdsMigratedKey, true);
      }
      _tombstones = _loadTombstones(prefs);
      await _syncService.loadConfig();
    }

    _tasks = [];
    await _persistTasks();
    notifyListeners();
  }

  Map<String, TodoTask> _loadTombstones(SharedPreferences prefs) {
    final raw = prefs.getString(_tombstonesKey);
    if (raw == null || raw.isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      final map = <String, TodoTask>{};
      for (final item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        try {
          final task = TodoTask.fromJson(item);
          if (task.deletedAt != null) {
            map[task.id] = task;
          }
        } catch (_) {}
      }
      return map;
    } catch (_) {
      return {};
    }
  }

  bool _hasUnknownEnum(Map<String, dynamic> json) {
    bool isUnknown<T extends Enum>(List<T> values, Object? raw) {
      if (raw == null) return false;
      if (raw is! String) return true;
      return !values.any((v) => v.name == raw);
    }

    return isUnknown(TaskPriority.values, json['priority']) ||
        isUnknown(TaskCategory.values, json['category']) ||
        isUnknown(TaskReminder.values, json['reminder']) ||
        isUnknown(TaskRecurrence.values, json['recurrence']);
  }

  // ── Computed views ───────────────────────────────────────────────────────

  List<TodoTask> get todayPendingTasks {
    final current = now;
    return _sortTasks(
      _tasks.where((t) => !t.isCompleted && t.isDueToday(current)).toList(),
    );
  }

  List<TodoTask> get todayCompletedTasks {
    final current = now;
    return _sortTasks(
      _tasks.where((t) => t.isCompleted && t.isDueToday(current)).toList(),
    );
  }

  List<TodoTask> get yesterdayUnfinishedTasks {
    final current = now;
    return _sortTasks(
      _tasks.where((t) => t.isFromYesterday(current)).toList(),
    );
  }

  List<TodoTask> get allOverdueTasks {
    final current = now;
    return _sortTasks(
      _tasks.where((t) => t.isOverdue(current)).toList(),
    );
  }

  List<TodoTask> get upcomingTasks {
    final current = now;
    final today = dateOnly(current);
    return _sortTasks(
      _tasks
          .where(
            (t) => !t.isCompleted && dateOnly(t.dueDate).isAfter(today),
          )
          .toList(),
    );
  }

  List<TodoTask> get pendingTasks {
    return _sortTasks(_tasks.where((t) => !t.isCompleted).toList());
  }

  List<TodoTask> get completedTasks {
    final list = _tasks.where((t) => t.isCompleted).toList()
      ..sort((a, b) => (b.completedAt ?? b.dueDate)
          .compareTo(a.completedAt ?? a.dueDate));
    return list;
  }

  List<TodoTask> tasksForDate(DateTime date) {
    return _sortTasks(
      _tasks.where((t) => isSameDay(t.dueDate, date)).toList(),
    );
  }

  int taskCountForDate(DateTime date) {
    return _tasks.where((t) => isSameDay(t.dueDate, date)).length;
  }

  int pendingCountForDate(DateTime date) {
    return _tasks
        .where((t) => !t.isCompleted && isSameDay(t.dueDate, date))
        .length;
  }

  // Insight stats
  int get totalTasks => _tasks.length;
  int get completedCount => _tasks.where((t) => t.isCompleted).length;
  int get pendingCount => _tasks.where((t) => !t.isCompleted).length;
  int get overdueCount => _tasks.where((t) => t.isOverdue(now)).length;

  // ── Mutations ────────────────────────────────────────────────────────────

  Future<void> addTask({
    required String title,
    required DateTime dueDate,
    required TaskPriority priority,
    required TaskCategory category,
    String description = '',
    TaskReminder reminder = TaskReminder.none,
    TaskRecurrence recurrence = TaskRecurrence.none,
  }) async {
    final current = now;
    final dateFmt = DateFormat('MMM d, yyyy').format(dueDate);
    final usedIds = _usedNotificationIds();
    final task = TodoTask(
      id: generateTaskId(),
      title: title.trim(),
      dueDate: dueDate,
      originalDueDate: dueDate,
      priority: priority,
      category: category,
      description: description.trim(),
      reminder: reminder,
      recurrence: recurrence,
      notificationId: _allocateNotificationId(usedIds),
      recurrenceAnchorDay:
          recurrence == TaskRecurrence.monthly ? dueDate.day : null,
      createdAt: current,
      updatedAt: current,
      history: [
        TaskHistoryEntry(
          timestamp: current,
          action: 'Created for $dateFmt',
        ),
      ],
    );
    _tasks = [..._tasks, task];
    await _persistTasks();
    await _queueAndSync([task.id]);

    if (_notificationsEnabled) {
      await _scheduleReminderFor(task);
      await _syncNotifications();
    }
    notifyListeners();
  }

  Future<void> updateTask(TodoTask updated) async {
    final index = _tasks.indexWhere((t) => t.id == updated.id);
    if (index == -1) return;

    final existing = _tasks[index];
    final history = List<TaskHistoryEntry>.from(updated.history);
    if (!isSameDay(existing.dueDate, updated.dueDate)) {
      final dateFmt = DateFormat('MMM d, yyyy').format(updated.dueDate);
      history.add(
        TaskHistoryEntry(
          timestamp: now,
          action: 'Rescheduled to $dateFmt',
        ),
      );
    }

    final anchorDay = updated.recurrence == TaskRecurrence.monthly
        ? (existing.recurrence == TaskRecurrence.monthly &&
                isSameDay(existing.dueDate, updated.dueDate)
            ? (updated.recurrenceAnchorDay ??
                existing.recurrenceAnchorDay ??
                updated.dueDate.day)
            : updated.dueDate.day)
        : null;

    final saved = updated.copyWith(
      history: history,
      notificationId: existing.notificationId,
      recurrenceAnchorDay: anchorDay,
      clearRecurrenceAnchorDay: updated.recurrence != TaskRecurrence.monthly,
      createdAt: existing.createdAt ?? existing.originalDueDate,
      updatedAt: now,
    );
    _tasks[index] = saved;
    await _persistTasks();
    await _queueAndSync([saved.id]);

    await NotificationService.instance
        .cancelTaskReminder(saved.notificationId);
    if (_notificationsEnabled && !saved.isCompleted) {
      await _scheduleReminderFor(saved);
    }
    await _syncNotifications();
    notifyListeners();
  }

  Future<void> toggleComplete(String id) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final task = _tasks[index];
    final current = now;
    final nextCompleted = !task.isCompleted;
    final history = List<TaskHistoryEntry>.from(task.history)
      ..add(
        TaskHistoryEntry(
          timestamp: current,
          action: nextCompleted ? 'Marked completed' : 'Reopened',
        ),
      );

    String? generatedNextId = task.nextOccurrenceId;

    if (nextCompleted &&
        task.recurrence != TaskRecurrence.none &&
        task.nextOccurrenceId == null) {
      final anchorDay = task.recurrence == TaskRecurrence.monthly
          ? (task.recurrenceAnchorDay ?? task.originalDueDate.day)
          : null;
      final nextDate = _nextRecurrenceDate(
        task.dueDate,
        task.recurrence,
        anchorDay: anchorDay,
      );
      final dateFmt = DateFormat('MMM d, yyyy').format(nextDate);
      final usedIds = _usedNotificationIds();
      final recId = generateTaskId();
      final recTask = TodoTask(
        id: recId,
        title: task.title,
        dueDate: nextDate,
        originalDueDate: nextDate,
        priority: task.priority,
        category: task.category,
        description: task.description,
        reminder: task.reminder,
        recurrence: task.recurrence,
        notificationId: _allocateNotificationId(usedIds),
        recurrenceAnchorDay: anchorDay,
        createdAt: current,
        updatedAt: current,
        history: [
          TaskHistoryEntry(
            timestamp: current,
            action: 'Scheduled (${task.recurrence.label}) for $dateFmt',
          ),
        ],
      );
      generatedNextId = recId;
      _tasks.add(recTask);
      if (_notificationsEnabled) {
        await _scheduleReminderFor(recTask);
      }
    }

    _tasks[index] = task.copyWith(
      isCompleted: nextCompleted,
      completedAt: nextCompleted ? current : null,
      clearCompletedAt: !nextCompleted,
      history: history,
      nextOccurrenceId: generatedNextId,
      createdAt: task.createdAt ?? task.originalDueDate,
      updatedAt: current,
    );

    if (nextCompleted) {
      await NotificationService.instance
          .cancelTaskReminder(task.notificationId);
    } else if (_notificationsEnabled) {
      await _scheduleReminderFor(_tasks[index]);
    }

    await _persistTasks();
    final touchedIds = <String>[id];
    if (generatedNextId != null && generatedNextId != task.nextOccurrenceId) {
      touchedIds.add(generatedNextId);
    }
    await _queueAndSync(touchedIds);
    await _syncNotifications();
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    final task = _tasks.firstWhere(
      (t) => t.id == id,
      orElse: () => throw StateError('Task not found'),
    );
    final current = now;
    await NotificationService.instance
        .cancelTaskReminder(task.notificationId);
    _tasks.removeWhere((t) => t.id == id);
    _tombstones[id] = task.copyWith(
      deletedAt: current,
      updatedAt: current,
      createdAt: task.createdAt ?? task.originalDueDate,
    );
    await _persistTasks();
    await _persistTombstones();
    await _queueAndSync([id]);
    await _syncNotifications();
    notifyListeners();
  }

  // ── Rescheduling & carry-forward ─────────────────────────────────────────

  /// Reschedules a single task to [newDate], preserving its time of day and
  /// all other fields. Returns the previous due date so callers can offer an
  /// undo action, or null when nothing changed (missing task / same day).
  Future<DateTime?> rescheduleTask(String id, DateTime newDate) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return null;

    final task = _tasks[index];
    final target = DateTime(
      newDate.year,
      newDate.month,
      newDate.day,
      task.dueDate.hour,
      task.dueDate.minute,
    );

    // Prevent duplicate rescheduling when the day is unchanged.
    if (isSameDay(task.dueDate, target)) return null;

    final previousDue = task.dueDate;
    final dateFmt = DateFormat('MMM d, yyyy').format(target);
    final history = List<TaskHistoryEntry>.from(task.history)
      ..add(
        TaskHistoryEntry(
          timestamp: now,
          action: 'Rescheduled to $dateFmt',
        ),
      );

    final updated = task.copyWith(
      dueDate: target,
      history: history,
      createdAt: task.createdAt ?? task.originalDueDate,
      updatedAt: now,
    );
    _tasks[index] = updated;
    await _persistTasks();
    await _queueAndSync([updated.id]);

    // Notification lifecycle: cancel the stale reminder, then schedule a
    // fresh one honouring the new due date/time and existing reminder prefs.
    // Works even when notifications are disabled — cancelling is harmless and
    // scheduling is skipped.
    await NotificationService.instance
        .cancelTaskReminder(updated.notificationId);
    if (_notificationsEnabled && !updated.isCompleted) {
      await _scheduleReminderFor(updated);
    }
    await _syncNotifications();

    notifyListeners();
    return previousDue;
  }

  /// Reschedules several tasks to the same [newDate] in a single persisted
  /// update. Returns a map of task id -> previous due date for undo support.
  Future<Map<String, DateTime>> rescheduleTasks(
    List<String> ids,
    DateTime newDate,
  ) async {
    final previousDates = <String, DateTime>{};
    for (final id in ids) {
      final previous = await rescheduleTask(id, newDate);
      if (previous != null) {
        final task = _tasks.firstWhere((t) => t.id == id);
        previousDates[task.id] = previous;
      }
    }
    return previousDates;
  }

  /// Moves every unfinished task from before today onto today's date.
  /// Returns a map of task id -> previous due date for undo support.
  Future<Map<String, DateTime>> moveOverdueToToday() async {
    final ids = allOverdueTasks.map((t) => t.id).toList();
    return rescheduleTasks(ids, dateOnly(now));
  }

  /// Restores due dates captured from a previous reschedule operation.
  Future<void> restoreDueDates(Map<String, DateTime> dates) async {
    for (final entry in dates.entries) {
      await rescheduleTask(entry.key, entry.value);
    }
  }

  /// Marks today's carry-forward prompt as handled so it does not reappear
  /// until unfinished tasks exist on a later day.
  Future<void> dismissCarryForwardPrompt() async {
    _cfDismissedDate = _dateKey(now);
    await _prefs?.setString(_cfDismissedDateKey, _cfDismissedDate);
    notifyListeners();
  }

  Future<void> markCompleted(String id) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1 || _tasks[index].isCompleted) return;
    await toggleComplete(id);
  }

  Future<void> clearCompleted() async {
    final completed = _tasks.where((t) => t.isCompleted).toList();
    final current = now;
    final clearedIds = <String>[];
    for (final t in completed) {
      await NotificationService.instance
          .cancelTaskReminder(t.notificationId);
      _tombstones[t.id] = t.copyWith(
        deletedAt: current,
        updatedAt: current,
        createdAt: t.createdAt ?? t.originalDueDate,
      );
      clearedIds.add(t.id);
    }
    _tasks.removeWhere((t) => t.isCompleted);
    await _persistTasks();
    if (clearedIds.isNotEmpty) {
      await _persistTombstones();
      await _queueAndSync(clearedIds);
    }
    await _syncNotifications();
    notifyListeners();
  }

  Future<ImportSummary> importTasks(List<TodoTask> imported) async {
    if (imported.isEmpty) {
      return const ImportSummary(added: 0, updated: 0);
    }

    final updatedList = List<TodoTask>.from(_tasks);
    final indexById = <String, int>{
      for (var i = 0; i < updatedList.length; i++) updatedList[i].id: i,
    };
    final usedIds = _usedNotificationIds();
    final touchedIds = <String>[];
    final current = now;
    var added = 0;
    var updated = 0;

    for (final incoming in imported) {
      final existingIndex = indexById[incoming.id];
      if (existingIndex != null) {
        final existing = updatedList[existingIndex];
        updatedList[existingIndex] = incoming.copyWith(
          notificationId: existing.notificationId,
          nextOccurrenceId: incoming.nextOccurrenceId ??
              existing.nextOccurrenceId,
          recurrenceAnchorDay: incoming.recurrence == TaskRecurrence.monthly
              ? (incoming.recurrenceAnchorDay ??
                  existing.recurrenceAnchorDay ??
                  incoming.dueDate.day)
              : null,
          createdAt: existing.createdAt ?? incoming.createdAt ?? current,
          updatedAt: current,
          clearDeletedAt: true,
        );
        _tombstones.remove(incoming.id);
        touchedIds.add(incoming.id);
        updated++;
      } else {
        final freshNotifId = _allocateNotificationId(usedIds);
        indexById[incoming.id] = updatedList.length;
        updatedList.add(
          incoming.copyWith(
            notificationId: freshNotifId,
            recurrenceAnchorDay: incoming.recurrence == TaskRecurrence.monthly
                ? (incoming.recurrenceAnchorDay ?? incoming.dueDate.day)
                : null,
            createdAt: incoming.createdAt ?? current,
            updatedAt: current,
            clearDeletedAt: true,
          ),
        );
        _tombstones.remove(incoming.id);
        touchedIds.add(incoming.id);
        added++;
      }
    }

    _tasks = updatedList;
    await _persistTasks();
    await _persistTombstones();
    if (touchedIds.isNotEmpty) {
      await _queueAndSync(touchedIds);
    }
    await _syncNotifications();
    notifyListeners();
    return ImportSummary(added: added, updated: updated);
  }

  Future<void> clearAllTasks() async {
    final current = now;
    final clearedIds = <String>[];
    for (final t in _tasks) {
      await NotificationService.instance
          .cancelTaskReminder(t.notificationId);
      _tombstones[t.id] = t.copyWith(
        deletedAt: current,
        updatedAt: current,
        createdAt: t.createdAt ?? t.originalDueDate,
      );
      clearedIds.add(t.id);
    }
    _tasks = [];
    await _persistTasks();
    if (clearedIds.isNotEmpty) {
      await _persistTombstones();
      await _queueAndSync(clearedIds);
    }
    await _syncNotifications();
    notifyListeners();
  }

  // ── Google Sheets Sync integration ──────────────────────────────────────

  Map<String, TodoTask> _allLocalRecordsById() {
    final map = <String, TodoTask>{};
    for (final entry in _tombstones.entries) {
      map[entry.key] = entry.value;
    }
    for (final task in _tasks) {
      map[task.id] = task;
    }
    return map;
  }

  Future<void> _queueAndSync(Iterable<String> ids) async {
    await _syncService.enqueueAll(ids);
    if (_syncService.isConfigured) {
      // Fire-and-forget so local UI never waits on the network.
      unawaited(syncNow());
    }
  }

  /// Configures the Google Apps Script Web App URL and secret token.
  /// Enqueues all existing local tasks + tombstones on first sync.
  Future<void> configureSync({
    required String url,
    String? token,
  }) async {
    await _syncService.configure(
      url: url,
      token: token,
      initialTaskIds: _allLocalRecordsById().keys,
    );
  }

  Future<SyncResult> testSyncConnection() => _syncService.testConnection();

  /// Runs a push + pull sync cycle and reschedules notifications after any
  /// pulled changes. Never wipes local data on bad/empty responses.
  Future<SyncResult> syncNow() {
    return _syncService.syncNow(
      getLocalById: _allLocalRecordsById,
      onApplyRemote: applyRemoteTasks,
      nowProvider: _nowProvider,
    );
  }

  /// Applies pulled remote tasks using newest `updatedAt` wins conflict
  /// resolution. Returns the number of local records updated or inserted.
  Future<int> applyRemoteTasks(List<TodoTask> remoteTasks) async {
    if (remoteTasks.isEmpty) return 0;

    final updatedList = List<TodoTask>.from(_tasks);
    final activeIndexById = <String, int>{
      for (var i = 0; i < updatedList.length; i++) updatedList[i].id: i,
    };
    final usedIds = _usedNotificationIds();
    final idsToRequeue = <String>[];
    var changedCount = 0;

    for (final remote in remoteTasks) {
      final id = remote.id;
      if (id.isEmpty) continue;

      final activeIdx = activeIndexById[id];
      final localActive = activeIdx != null ? updatedList[activeIdx] : null;
      final localTombstone = _tombstones[id];
      final local = localActive ?? localTombstone;

      if (local != null) {
        final remoteTime = remote.effectiveUpdatedAt;
        final localTime = local.effectiveUpdatedAt;
        if (localTime.isAfter(remoteTime)) {
          // Local copy is newer: keep local and ensure it gets pushed.
          idsToRequeue.add(id);
          continue;
        }
        if (localTime.isAtSameMomentAs(remoteTime)) {
          continue;
        }
      }

      if (remote.deletedAt != null) {
        // Remote deletion wins.
        if (activeIdx != null) {
          final removed = updatedList[activeIdx];
          await NotificationService.instance
              .cancelTaskReminder(removed.notificationId);
          updatedList[activeIdx] = removed.copyWith(deletedAt: remote.deletedAt);
          activeIndexById.remove(id);
        }
        _tombstones[id] = remote.copyWith(
          createdAt: remote.createdAt ?? remote.originalDueDate,
          updatedAt: remote.effectiveUpdatedAt,
          deletedAt: remote.deletedAt,
        );
        changedCount++;
      } else {
        // Remote create/update wins.
        final notifId = localActive?.notificationId ??
            _allocateNotificationId(usedIds);
        final merged = remote.copyWith(
          notificationId: notifId,
          createdAt: remote.createdAt ?? remote.originalDueDate,
          updatedAt: remote.effectiveUpdatedAt,
          clearDeletedAt: true,
        );
        _tombstones.remove(id);
        if (activeIdx != null) {
          updatedList[activeIdx] = merged;
        } else {
          activeIndexById[id] = updatedList.length;
          updatedList.add(merged);
        }
        changedCount++;
      }
    }

    if (changedCount > 0) {
      _tasks = updatedList.where((t) => t.deletedAt == null).toList();
      await _persistTasks();
      await _persistTombstones();
      await _syncNotifications();
      notifyListeners();
    }

    if (idsToRequeue.isNotEmpty) {
      await _syncService.enqueueAll(idsToRequeue);
    }

    return changedCount;
  }

  /// Refreshes scheduled notifications (e.g. on app resume so iOS refills
  /// its 64-notification window).
  Future<void> refreshNotifications() async {
    await _syncNotifications();
  }

  /// Prompts for notification permission once on fresh install when reminders
  /// default to on.
  Future<void> ensureNotificationPermissionPrompted() async {
    if (!_notificationsEnabled || _notificationPermissionPrompted) return;
    _notificationPermissionPrompted = true;
    await _prefs?.setBool(_notifPermissionPromptedKey, true);
    final granted = await NotificationService.instance.requestPermission();
    if (NotificationService.instance.permissionChecked && !granted) {
      _notificationPermissionDenied = true;
      notifyListeners();
    }
  }

  // ── Settings mutations ───────────────────────────────────────────────────

  Future<void> setDefaultCategory(TaskCategory category) async {
    _defaultCategory = category;
    await _prefs?.setString(_defaultCategoryKey, category.name);
    notifyListeners();
  }

  Future<void> setDefaultPriority(TaskPriority priority) async {
    _defaultPriority = priority;
    await _prefs?.setString(_defaultPriorityKey, priority.name);
    notifyListeners();
  }

  Future<void> setShowCompletedOnHome(bool value) async {
    _showCompletedOnHome = value;
    await _prefs?.setBool(_showCompletedHomeKey, value);
    notifyListeners();
  }

  Future<void> setNotificationsEnabled(bool value) async {
    if (value) {
      _notificationPermissionPrompted = true;
      await _prefs?.setBool(_notifPermissionPromptedKey, true);
      final granted = await NotificationService.instance.requestPermission();
      if (NotificationService.instance.permissionChecked) {
        _notificationPermissionDenied = !granted;
        if (!granted) {
          _notificationsEnabled = false;
          await _prefs?.setBool(_notificationsEnabledKey, false);
          await _syncNotifications();
          notifyListeners();
          return;
        }
      }
    }
    _notificationsEnabled = value;
    await _prefs?.setBool(_notificationsEnabledKey, value);
    await _syncNotifications();
    notifyListeners();
  }

  Future<void> setNotificationScope(NotificationScope scope) async {
    _notificationScope = scope;
    await _prefs?.setString(_notificationScopeKey, scope.name);
    await _syncNotifications();
    notifyListeners();
  }

  Future<void> setDefaultReminderTime(TaskReminder reminder) async {
    _defaultReminderTime = reminder;
    await _prefs?.setString(_defaultReminderTimeKey, reminder.name);
    await _syncNotifications();
    notifyListeners();
  }

  Future<void> setThemePreference(ThemePreference pref) async {
    _themePreference = pref;
    await _prefs?.setString(_themeKey, pref.name);
    notifyListeners();
  }

  Future<void> setUserName(String name) async {
    _userName = name.trim();
    await _prefs?.setString(_userNameKey, _userName);
    notifyListeners();
  }

  // ── Internal ─────────────────────────────────────────────────────────────

  /// Schedules a reminder for [task] honouring both the task-level reminder
  /// and the global scope/default-reminder preferences. Past target times
  /// are skipped inside the service, so rescheduling into the past is safe.
  Future<void> _scheduleReminderFor(TodoTask task) {
    return NotificationService.instance.scheduleTaskReminderWithDefaults(
      task: task,
      scope: _notificationScope,
      defaultLeadTime: _defaultReminderTime,
    );
  }

  Future<void> _syncNotifications() {
    return NotificationService.instance.syncAllTasks(
      tasks: _tasks,
      enabled: _notificationsEnabled,
      scope: _notificationScope,
      defaultLeadTime: _defaultReminderTime,
      now: now,
    );
  }

  Set<int> _usedNotificationIds() {
    return _tasks
        .where((t) => t.hasAssignedNotificationId)
        .map((t) => t.notificationId)
        .toSet();
  }

  int _allocateNotificationId(Set<int> usedIds) {
    var candidate = _nextNotificationId;
    if (candidate <= 0 || candidate > TodoTask.maxNotificationId) {
      candidate = 1;
    }
    while (usedIds.contains(candidate)) {
      candidate++;
      if (candidate > TodoTask.maxNotificationId) {
        candidate = 1;
      }
    }
    usedIds.add(candidate);
    _nextNotificationId =
        candidate >= TodoTask.maxNotificationId ? 1 : candidate + 1;
    return candidate;
  }

  Future<void> _persistTasks() async {
    final prefs = _prefs;
    if (prefs != null) {
      final encoded = jsonEncode(_tasks.map((t) => t.toJson()).toList());
      await prefs.setString(_tasksKey, encoded);
      await prefs.setInt(_nextNotificationIdKey, _nextNotificationId);
    }
  }

  Future<void> _persistTombstones() async {
    final prefs = _prefs;
    if (prefs != null) {
      final encoded =
          jsonEncode(_tombstones.values.map((t) => t.toJson()).toList());
      await prefs.setString(_tombstonesKey, encoded);
    }
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  DateTime _nextRecurrenceDate(
    DateTime date,
    TaskRecurrence recurrence, {
    int? anchorDay,
  }) {
    switch (recurrence) {
      case TaskRecurrence.none:
        return date;
      case TaskRecurrence.daily:
        return date.add(const Duration(days: 1));
      case TaskRecurrence.weekly:
        return date.add(const Duration(days: 7));
      case TaskRecurrence.monthly:
        final targetMonth = date.month + 1;
        final targetYear = date.year + (targetMonth > 12 ? 1 : 0);
        final normalizedMonth = ((targetMonth - 1) % 12) + 1;
        final daysInTarget = DateTime(targetYear, normalizedMonth + 1, 0).day;
        final desiredDay = anchorDay ?? date.day;
        final safeDay = desiredDay.clamp(1, daysInTarget);
        return DateTime(
          targetYear,
          normalizedMonth,
          safeDay,
          date.hour,
          date.minute,
        );
    }
  }

  List<TodoTask> _sortTasks(List<TodoTask> list) {
    list.sort((a, b) {
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      final timeCmp = a.dueDate.compareTo(b.dueDate);
      if (timeCmp != 0) return timeCmp;
      return b.priority.index.compareTo(a.priority.index);
    });
    return list;
  }
}
