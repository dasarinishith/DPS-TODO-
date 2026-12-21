import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';
import '../services/notification_service.dart';

class TaskStore extends ChangeNotifier {
  TaskStore({
    SharedPreferences? prefs,
    DateTime Function()? nowProvider,
  }) : this._internal(prefs, nowProvider);

  TaskStore._internal(this._prefs, DateTime Function()? nowProvider)
      : _nowProvider = nowProvider ?? DateTime.now;

  // ── Persistence keys ────────────────────────────────────────────────────
  static const String _tasksKey = 'dps_todo_tasks_v1';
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

  // ── State ────────────────────────────────────────────────────────────────
  List<TodoTask> _tasks = [];
  TaskCategory _defaultCategory = TaskCategory.personal;
  TaskPriority _defaultPriority = TaskPriority.medium;
  bool _showCompletedOnHome = true;
  bool _notificationsEnabled = true;
  NotificationScope _notificationScope = NotificationScope.allTasks;
  TaskReminder _defaultReminderTime = TaskReminder.tenMinBefore;
  ThemePreference _themePreference = ThemePreference.system;
  String _userName = '';

  /// ISO date string (yyyy-MM-dd) of the last day the carry-forward prompt
  /// was dismissed by the user.
  String _cfDismissedDate = '';

  // ── Getters ──────────────────────────────────────────────────────────────
  DateTime get now => _nowProvider();
  List<TodoTask> get tasks => List.unmodifiable(_tasks);
  TaskCategory get defaultCategory => _defaultCategory;
  TaskPriority get defaultPriority => _defaultPriority;
  bool get showCompletedOnHome => _showCompletedOnHome;
  bool get notificationsEnabled => _notificationsEnabled;
  NotificationScope get notificationScope => _notificationScope;
  TaskReminder get defaultReminderTime => _defaultReminderTime;
  ThemePreference get themePreference => _themePreference;
  String get userName => _userName;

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
      final catName = prefs.getString(_defaultCategoryKey);
      if (catName != null) {
        _defaultCategory = TaskCategory.values.byName(catName);
      }
      final prioName = prefs.getString(_defaultPriorityKey);
      if (prioName != null) {
        _defaultPriority = TaskPriority.values.byName(prioName);
      }
      _showCompletedOnHome = prefs.getBool(_showCompletedHomeKey) ?? true;
      _notificationsEnabled = prefs.getBool(_notificationsEnabledKey) ?? true;
      final scopeName = prefs.getString(_notificationScopeKey);
      if (scopeName != null) {
        _notificationScope = NotificationScope.values.byName(scopeName);
      }
      final leadName = prefs.getString(_defaultReminderTimeKey);
      if (leadName != null) {
        _defaultReminderTime = TaskReminder.values.byName(leadName);
      }
      final themeName = prefs.getString(_themeKey);
      if (themeName != null) {
        _themePreference = ThemePreference.values.byName(themeName);
      }
      _userName = prefs.getString(_userNameKey) ?? '';
      _cfDismissedDate = prefs.getString(_cfDismissedDateKey) ?? '';

      final rawTasks = prefs.getString(_tasksKey);
      if (rawTasks != null) {
        final decoded = jsonDecode(rawTasks) as List<dynamic>;
        _tasks = decoded
            .map((e) => TodoTask.fromJson(e as Map<String, dynamic>))
            .toList();
        await _syncNotifications();
        notifyListeners();
        return;
      }
    }

    _tasks = [];
    await _persistTasks();
    notifyListeners();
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
    final task = TodoTask(
      id: '${current.microsecondsSinceEpoch}_${_tasks.length}',
      title: title.trim(),
      dueDate: dueDate,
      originalDueDate: dueDate,
      priority: priority,
      category: category,
      description: description.trim(),
      reminder: reminder,
      recurrence: recurrence,
      history: [
        TaskHistoryEntry(
          timestamp: current,
          action: 'Created for $dateFmt',
        ),
      ],
    );
    _tasks = [..._tasks, task];
    await _persistTasks();

    if (_notificationsEnabled) {
      await _scheduleReminderFor(task);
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

    final saved = updated.copyWith(history: history);
    _tasks[index] = saved;
    await _persistTasks();

    await NotificationService.instance
        .cancelTaskReminder(saved.notificationId);
    if (_notificationsEnabled && !saved.isCompleted) {
      await _scheduleReminderFor(saved);
    }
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

    _tasks[index] = task.copyWith(
      isCompleted: nextCompleted,
      completedAt: nextCompleted ? current : null,
      clearCompletedAt: !nextCompleted,
      history: history,
    );

    if (nextCompleted) {
      await NotificationService.instance
          .cancelTaskReminder(task.notificationId);
    } else if (_notificationsEnabled) {
      await _scheduleReminderFor(_tasks[index]);
    }

    if (nextCompleted && task.recurrence != TaskRecurrence.none) {
      final nextDate = _nextRecurrenceDate(task.dueDate, task.recurrence);
      final dateFmt = DateFormat('MMM d, yyyy').format(nextDate);
      final recTask = TodoTask(
        id: '${current.microsecondsSinceEpoch}_rec_${_tasks.length}',
        title: task.title,
        dueDate: nextDate,
        originalDueDate: nextDate,
        priority: task.priority,
        category: task.category,
        description: task.description,
        reminder: task.reminder,
        recurrence: task.recurrence,
        history: [
          TaskHistoryEntry(
            timestamp: current,
            action: 'Scheduled (${task.recurrence.label}) for $dateFmt',
          ),
        ],
      );
      _tasks.add(recTask);
      if (_notificationsEnabled) {
        await _scheduleReminderFor(recTask);
      }
    }

    await _persistTasks();
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    final task = _tasks.firstWhere(
      (t) => t.id == id,
      orElse: () => throw StateError('Task not found'),
    );
    await NotificationService.instance
        .cancelTaskReminder(task.notificationId);
    _tasks.removeWhere((t) => t.id == id);
    await _persistTasks();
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

    final updated = task.copyWith(dueDate: target, history: history);
    _tasks[index] = updated;
    await _persistTasks();

    // Notification lifecycle: cancel the stale reminder, then schedule a
    // fresh one honouring the new due date/time and existing reminder prefs.
    // Works even when notifications are disabled — cancelling is harmless and
    // scheduling is skipped.
    await NotificationService.instance
        .cancelTaskReminder(updated.notificationId);
    if (_notificationsEnabled && !updated.isCompleted) {
      await _scheduleReminderFor(updated);
    }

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
    for (final t in completed) {
      await NotificationService.instance
          .cancelTaskReminder(t.notificationId);
    }
    _tasks.removeWhere((t) => t.isCompleted);
    await _persistTasks();
    notifyListeners();
  }

  Future<void> importTasks(List<TodoTask> imported) async {
    if (imported.isEmpty) return;
    _tasks = [..._tasks, ...imported];
    await _persistTasks();
    notifyListeners();
  }

  Future<void> clearAllTasks() async {
    for (final t in _tasks) {
      await NotificationService.instance
          .cancelTaskReminder(t.notificationId);
    }
    _tasks = [];
    await _persistTasks();
    notifyListeners();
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
      await NotificationService.instance.requestPermission();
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
    );
  }

  Future<void> _persistTasks() async {
    final prefs = _prefs;
    if (prefs != null) {
      final encoded = jsonEncode(_tasks.map((t) => t.toJson()).toList());
      await prefs.setString(_tasksKey, encoded);
    }
  }

  String _dateKey(DateTime dt) =>
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';

  DateTime _nextRecurrenceDate(DateTime date, TaskRecurrence recurrence) {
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
        final safeDay = date.day.clamp(1, daysInTarget);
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
