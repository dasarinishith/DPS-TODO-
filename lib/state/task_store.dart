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

  static const String _tasksKey = 'dps_todo_tasks_v1';
  static const String _defaultCategoryKey = 'dps_todo_default_category';
  static const String _defaultPriorityKey = 'dps_todo_default_priority';
  static const String _showCompletedHomeKey = 'dps_todo_show_completed_home';
  static const String _notificationsEnabledKey = 'dps_todo_notif_enabled';
  static const String _notificationScopeKey = 'dps_todo_notif_scope';
  static const String _defaultReminderTimeKey = 'dps_todo_notif_lead';

  final SharedPreferences? _prefs;
  final DateTime Function() _nowProvider;

  List<TodoTask> _tasks = [];
  TaskCategory _defaultCategory = TaskCategory.personal;
  TaskPriority _defaultPriority = TaskPriority.medium;
  bool _showCompletedOnHome = true;
  bool _notificationsEnabled = true;
  NotificationScope _notificationScope = NotificationScope.allTasks;
  TaskReminder _defaultReminderTime = TaskReminder.tenMinBefore;

  DateTime get now => _nowProvider();
  List<TodoTask> get tasks => List.unmodifiable(_tasks);
  TaskCategory get defaultCategory => _defaultCategory;
  TaskPriority get defaultPriority => _defaultPriority;
  bool get showCompletedOnHome => _showCompletedOnHome;
  bool get notificationsEnabled => _notificationsEnabled;
  NotificationScope get notificationScope => _notificationScope;
  TaskReminder get defaultReminderTime => _defaultReminderTime;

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

    _tasks[index] = updated.copyWith(history: history);
    await _persistTasks();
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

    if (nextCompleted && task.recurrence != TaskRecurrence.none) {
      final nextDate = _nextRecurrenceDate(task.dueDate, task.recurrence);
      final dateFmt = DateFormat('MMM d, yyyy').format(nextDate);
      _tasks.add(
        TodoTask(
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
        ),
      );
    }

    await _persistTasks();
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    _tasks.removeWhere((t) => t.id == id);
    await _persistTasks();
    notifyListeners();
  }

  Future<void> keepForToday(String id) async {
    final current = now;
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final task = _tasks[index];
    final updatedDue = DateTime(
      current.year,
      current.month,
      current.day,
      task.dueDate.hour,
      task.dueDate.minute,
    );
    final dateFmt = DateFormat('MMM d, yyyy').format(updatedDue);
    final history = List<TaskHistoryEntry>.from(task.history)
      ..add(
        TaskHistoryEntry(
          timestamp: current,
          action: 'Carried forward to $dateFmt',
        ),
      );

    _tasks[index] = task.copyWith(
      dueDate: updatedDue,
      history: history,
    );
    await _persistTasks();
    notifyListeners();
  }

  Future<void> keepAllYesterdayForToday() async {
    final ids = yesterdayUnfinishedTasks.map((t) => t.id).toList();
    for (final id in ids) {
      await keepForToday(id);
    }
  }

  Future<void> rescheduleTask(String id, DateTime newDate) async {
    final current = now;
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;

    final task = _tasks[index];
    final updatedDue = DateTime(
      newDate.year,
      newDate.month,
      newDate.day,
      task.dueDate.hour,
      task.dueDate.minute,
    );
    final dateFmt = DateFormat('MMM d, yyyy').format(updatedDue);
    final history = List<TaskHistoryEntry>.from(task.history)
      ..add(
        TaskHistoryEntry(
          timestamp: current,
          action: 'Rescheduled to $dateFmt',
        ),
      );

    _tasks[index] = task.copyWith(
      dueDate: updatedDue,
      history: history,
    );
    await _persistTasks();
    notifyListeners();
  }

  Future<void> rescheduleAllYesterday(DateTime newDate) async {
    final ids = yesterdayUnfinishedTasks.map((t) => t.id).toList();
    for (final id in ids) {
      await rescheduleTask(id, newDate);
    }
  }

  Future<void> markCompleted(String id) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1 || _tasks[index].isCompleted) return;
    await toggleComplete(id);
  }

  Future<void> markAllYesterdayCompleted() async {
    final ids = yesterdayUnfinishedTasks.map((t) => t.id).toList();
    for (final id in ids) {
      await markCompleted(id);
    }
  }

  Future<void> clearCompleted() async {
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
    _tasks = [];
    await _persistTasks();
    notifyListeners();
  }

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
    await _syncNotifications();
  }

  DateTime _nextRecurrenceDate(DateTime date, TaskRecurrence recurrence) {
    switch (recurrence) {
      case TaskRecurrence.none:
        return date;
      case TaskRecurrence.daily:
        return date.add(const Duration(days: 1));
      case TaskRecurrence.weekly:
        return date.add(const Duration(days: 7));
      case TaskRecurrence.monthly:
        return DateTime(
          date.year,
          date.month + 1,
          date.day,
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
