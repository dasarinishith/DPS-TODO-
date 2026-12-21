import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum TaskPriority {
  low('Low'),
  medium('Medium'),
  high('High');

  const TaskPriority(this.label);
  final String label;

  Color color(BuildContext context) {
    switch (this) {
      case TaskPriority.high:
        return context.clrDanger;
      case TaskPriority.medium:
        return context.clrWarning;
      case TaskPriority.low:
        return context.clrTextMuted;
    }
  }

  // Static fallback for non-BuildContext usage (e.g. notification service)
  Color get staticColor {
    switch (this) {
      case TaskPriority.high:
        return AppColors.danger;
      case TaskPriority.medium:
        return AppColors.warning;
      case TaskPriority.low:
        return AppColors.textMuted;
    }
  }
}

enum TaskCategory {
  personal('Personal'),
  business('Business');

  const TaskCategory(this.label);
  final String label;
}

enum TaskRecurrence {
  none('No repeat'),
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly');

  const TaskRecurrence(this.label);
  final String label;
}

enum TaskReminder {
  none('No reminder'),
  atTime('At time of task'),
  tenMinBefore('10 minutes before'),
  thirtyMinBefore('30 minutes before'),
  oneHourBefore('1 hour before');

  const TaskReminder(this.label);
  final String label;

  Duration get leadDuration {
    switch (this) {
      case TaskReminder.none:
      case TaskReminder.atTime:
        return Duration.zero;
      case TaskReminder.tenMinBefore:
        return const Duration(minutes: 10);
      case TaskReminder.thirtyMinBefore:
        return const Duration(minutes: 30);
      case TaskReminder.oneHourBefore:
        return const Duration(hours: 1);
    }
  }
}

enum NotificationScope {
  allTasks('All tasks'),
  onlyMarked('Only selected tasks');

  const NotificationScope(this.label);
  final String label;
}

enum ThemePreference {
  system('System default'),
  light('Light'),
  dark('Dark');

  const ThemePreference(this.label);
  final String label;
}

class TaskHistoryEntry {
  const TaskHistoryEntry({
    required this.timestamp,
    required this.action,
  });

  final DateTime timestamp;
  final String action;

  Map<String, dynamic> toJson() => {
        'timestamp': timestamp.toIso8601String(),
        'action': action,
      };

  factory TaskHistoryEntry.fromJson(Map<String, dynamic> json) {
    return TaskHistoryEntry(
      timestamp: DateTime.parse(json['timestamp'] as String),
      action: json['action'] as String,
    );
  }
}

DateTime dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class TodoTask {
  const TodoTask({
    required this.id,
    required this.title,
    required this.dueDate,
    required this.originalDueDate,
    required this.priority,
    required this.category,
    this.isCompleted = false,
    this.completedAt,
    this.description = '',
    this.reminder = TaskReminder.none,
    this.recurrence = TaskRecurrence.none,
    this.history = const [],
  });

  final String id;
  final String title;

  /// Full datetime including time of day.
  final DateTime dueDate;
  final DateTime originalDueDate;
  final TaskPriority priority;
  final TaskCategory category;
  final bool isCompleted;
  final DateTime? completedAt;
  final String description;
  final TaskReminder reminder;
  final TaskRecurrence recurrence;
  final List<TaskHistoryEntry> history;

  /// Stable notification identifier derived from the task ID.
  /// Uses the hash of the first 8 hex chars so it fits in a 32-bit int.
  int get notificationId {
    // Take the first 8 characters of the id string and fold into an int.
    final seed = id.length > 8 ? id.substring(0, 8) : id;
    return seed.codeUnits.fold(0, (prev, c) => (prev * 31 + c) & 0x7FFFFFFF);
  }

  bool isDueToday(DateTime now) => isSameDay(dueDate, now);

  bool isOverdue(DateTime now) {
    if (isCompleted) return false;
    return dateOnly(dueDate).isBefore(dateOnly(now));
  }

  bool isFromYesterday(DateTime now) {
    if (isCompleted) return false;
    final yesterday = dateOnly(now).subtract(const Duration(days: 1));
    return isSameDay(dueDate, yesterday);
  }

  bool get wasCarriedForward => !isSameDay(dueDate, originalDueDate);

  bool get hasReminder => reminder != TaskReminder.none;

  TodoTask copyWith({
    String? id,
    String? title,
    DateTime? dueDate,
    DateTime? originalDueDate,
    TaskPriority? priority,
    TaskCategory? category,
    bool? isCompleted,
    DateTime? completedAt,
    bool clearCompletedAt = false,
    String? description,
    TaskReminder? reminder,
    TaskRecurrence? recurrence,
    List<TaskHistoryEntry>? history,
  }) {
    return TodoTask(
      id: id ?? this.id,
      title: title ?? this.title,
      dueDate: dueDate ?? this.dueDate,
      originalDueDate: originalDueDate ?? this.originalDueDate,
      priority: priority ?? this.priority,
      category: category ?? this.category,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: clearCompletedAt ? null : (completedAt ?? this.completedAt),
      description: description ?? this.description,
      reminder: reminder ?? this.reminder,
      recurrence: recurrence ?? this.recurrence,
      history: history ?? this.history,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'dueDate': dueDate.toIso8601String(),
        'originalDueDate': originalDueDate.toIso8601String(),
        'priority': priority.name,
        'category': category.name,
        'isCompleted': isCompleted,
        'completedAt': completedAt?.toIso8601String(),
        'description': description,
        'reminder': reminder.name,
        'recurrence': recurrence.name,
        'history': history.map((e) => e.toJson()).toList(),
      };

  factory TodoTask.fromJson(Map<String, dynamic> json) {
    return TodoTask(
      id: json['id'] as String,
      title: json['title'] as String,
      dueDate: DateTime.parse(json['dueDate'] as String),
      originalDueDate: DateTime.parse(json['originalDueDate'] as String),
      priority: TaskPriority.values.byName(json['priority'] as String),
      category: TaskCategory.values.byName(json['category'] as String),
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: json['completedAt'] != null
          ? DateTime.parse(json['completedAt'] as String)
          : null,
      description: json['description'] as String? ?? '',
      reminder: TaskReminder.values.byName(
        json['reminder'] as String? ?? TaskReminder.none.name,
      ),
      recurrence: TaskRecurrence.values.byName(
        json['recurrence'] as String? ?? TaskRecurrence.none.name,
      ),
      history: (json['history'] as List<dynamic>? ?? [])
          .map((e) => TaskHistoryEntry.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }
}
