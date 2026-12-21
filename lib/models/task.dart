import 'dart:math';

import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

final Random _secureRandom = Random.secure();

/// Generates a globally unique RFC 4122 UUID v4 task identifier using a
/// cryptographically secure random number generator so IDs cannot collide
/// across devices.
String generateTaskId() {
  final bytes = List<int>.generate(16, (_) => _secureRandom.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40; // version 4
  bytes[8] = (bytes[8] & 0x3f) | 0x80; // variant 1
  String hex(int b) => b.toRadixString(16).padLeft(2, '0');
  return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
      '${hex(bytes[4])}${hex(bytes[5])}-'
      '${hex(bytes[6])}${hex(bytes[7])}-'
      '${hex(bytes[8])}${hex(bytes[9])}-'
      '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}'
      '${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
}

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

T enumByNameOrDefault<T extends Enum>(
  List<T> values,
  String? name,
  T fallback,
) {
  if (name == null) return fallback;
  for (final value in values) {
    if (value.name == name) return value;
  }
  return fallback;
}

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
    this.isAlarm = false,
    this.recurrence = TaskRecurrence.none,
    this.history = const [],
    int? notificationId,
    this.nextOccurrenceId,
    this.recurrenceAnchorDay,
    this.createdAt,
    this.updatedAt,
    this.deletedAt,
  }) : _notificationId = notificationId;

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
  final bool isAlarm;
  final TaskRecurrence recurrence;
  final List<TaskHistoryEntry> history;
  final int? _notificationId;

  /// ID of the next recurring occurrence generated when this task was completed.
  final String? nextOccurrenceId;

  /// Intended day of month (1-31) for monthly recurring tasks so month-end
  /// dates (e.g. Jan 31 -> Feb 28 -> Mar 31) do not permanently drift.
  final int? recurrenceAnchorDay;

  /// Sync metadata (ISO-8601 timestamps persisted locally and remotely).
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final DateTime? deletedAt;

  /// Non-null creation timestamp with legacy fallback.
  DateTime get effectiveCreatedAt => createdAt ?? originalDueDate;

  /// Non-null last-modified timestamp with legacy fallback.
  DateTime get effectiveUpdatedAt => updatedAt ?? completedAt ?? originalDueDate;

  bool get isDeleted => deletedAt != null;

  /// Maximum valid positive 32-bit signed integer for platform notification IDs.
  static const int maxNotificationId = 0x7FFFFFFF;

  /// Whether this task has an explicitly assigned persisted notification ID.
  bool get hasAssignedNotificationId =>
      _notificationId != null &&
      _notificationId > 0 &&
      _notificationId <= maxNotificationId;

  /// Stable positive 32-bit notification identifier.
  /// Returns the persisted unique ID when assigned, otherwise falls back to
  /// the legacy hash (used only before [TaskStore] assigns a unique ID).
  int get notificationId {
    final assigned = _notificationId;
    if (assigned != null && assigned > 0 && assigned <= maxNotificationId) {
      return assigned;
    }
    return legacyNotificationId(id);
  }

  /// Legacy 8-character hash kept only as a fallback for unassigned tasks and
  /// to recognize old IDs during migration.
  static int legacyNotificationId(String id) {
    final seed = id.length > 8 ? id.substring(0, 8) : id;
    final hash = seed.codeUnits.fold(0, (prev, c) => (prev * 31 + c) & 0x7FFFFFFF);
    return hash == 0 ? 1 : hash;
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
    bool? isAlarm,
    TaskRecurrence? recurrence,
    List<TaskHistoryEntry>? history,
    int? notificationId,
    String? nextOccurrenceId,
    bool clearNextOccurrenceId = false,
    int? recurrenceAnchorDay,
    bool clearRecurrenceAnchorDay = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? deletedAt,
    bool clearDeletedAt = false,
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
      isAlarm: isAlarm ?? this.isAlarm,
      recurrence: recurrence ?? this.recurrence,
      history: history ?? this.history,
      notificationId: notificationId ?? _notificationId,
      nextOccurrenceId: clearNextOccurrenceId
          ? null
          : (nextOccurrenceId ?? this.nextOccurrenceId),
      recurrenceAnchorDay: clearRecurrenceAnchorDay
          ? null
          : (recurrenceAnchorDay ?? this.recurrenceAnchorDay),
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: clearDeletedAt ? null : (deletedAt ?? this.deletedAt),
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
        if (isAlarm) 'isAlarm': true,
        'recurrence': recurrence.name,
        'history': history.map((e) => e.toJson()).toList(),
        if (_notificationId != null) 'notificationId': _notificationId,
        if (nextOccurrenceId != null) 'nextOccurrenceId': nextOccurrenceId,
        if (recurrenceAnchorDay != null)
          'recurrenceAnchorDay': recurrenceAnchorDay,
        if (createdAt != null) 'createdAt': createdAt!.toIso8601String(),
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
        if (deletedAt != null) 'deletedAt': deletedAt!.toIso8601String(),
      };

  /// Serializes this task for remote Google Sheets sync (omitting local-only
  /// notification IDs and always encoding sync timestamps in explicit UTC
  /// ISO-8601 with trailing `Z` so Google Sheets timezone differences cannot
  /// make older records appear newer).
  Map<String, dynamic> toSyncJson() => {
        'id': id,
        'title': title,
        'description': description,
        'dueDate': dueDate.toIso8601String(),
        'originalDueDate': originalDueDate.toIso8601String(),
        'priority': priority.name,
        'category': category.name,
        'reminder': reminder.name,
        'isAlarm': isAlarm,
        'recurrence': recurrence.name,
        'isCompleted': isCompleted,
        'completedAt': completedAt?.toIso8601String(),
        'history': history.map((e) => e.toJson()).toList(),
        'createdAt': effectiveCreatedAt.toUtc().toIso8601String(),
        'updatedAt': effectiveUpdatedAt.toUtc().toIso8601String(),
        'deletedAt': deletedAt?.toUtc().toIso8601String(),
        'nextOccurrenceId': nextOccurrenceId,
        'recurrenceAnchorDay': recurrenceAnchorDay,
      };

  factory TodoTask.fromJson(Map<String, dynamic> json) {
    final rawNotifId = json['notificationId'];
    final parsedNotifId = rawNotifId is num ? rawNotifId.toInt() : null;
    final validNotifId = (parsedNotifId != null &&
            parsedNotifId > 0 &&
            parsedNotifId <= maxNotificationId)
        ? parsedNotifId
        : null;

    final rawAnchorDay = json['recurrenceAnchorDay'];
    final parsedAnchorDay = rawAnchorDay is num ? rawAnchorDay.toInt() : null;
    final validAnchorDay =
        (parsedAnchorDay != null && parsedAnchorDay >= 1 && parsedAnchorDay <= 31)
            ? parsedAnchorDay
            : null;

    final historyList = <TaskHistoryEntry>[];
    final rawHistory = json['history'];
    if (rawHistory is List) {
      for (final entry in rawHistory) {
        if (entry is Map<String, dynamic>) {
          final ts = entry['timestamp'];
          final action = entry['action'];
          if (ts is String && action is String) {
            final parsedTs = DateTime.tryParse(ts);
            if (parsedTs != null) {
              historyList.add(TaskHistoryEntry(timestamp: parsedTs, action: action));
            }
          }
        }
      }
    }

    return TodoTask(
      id: json['id'] as String,
      title: json['title'] as String,
      dueDate: DateTime.parse(json['dueDate'] as String),
      originalDueDate: DateTime.parse(json['originalDueDate'] as String),
      priority: enumByNameOrDefault(
        TaskPriority.values,
        json['priority'] as String?,
        TaskPriority.medium,
      ),
      category: enumByNameOrDefault(
        TaskCategory.values,
        json['category'] as String?,
        TaskCategory.personal,
      ),
      isCompleted: json['isCompleted'] as bool? ?? false,
      completedAt: json['completedAt'] is String
          ? DateTime.tryParse(json['completedAt'] as String)
          : null,
      description: json['description'] as String? ?? '',
      reminder: enumByNameOrDefault(
        TaskReminder.values,
        json['reminder'] as String?,
        TaskReminder.none,
      ),
      isAlarm: json['isAlarm'] as bool? ?? false,
      recurrence: enumByNameOrDefault(
        TaskRecurrence.values,
        json['recurrence'] as String?,
        TaskRecurrence.none,
      ),
      history: historyList,
      notificationId: validNotifId,
      nextOccurrenceId: json['nextOccurrenceId'] as String?,
      recurrenceAnchorDay: validAnchorDay,
      createdAt: json['createdAt'] is String
          ? DateTime.tryParse(json['createdAt'] as String)?.toLocal()
          : null,
      updatedAt: json['updatedAt'] is String
          ? DateTime.tryParse(json['updatedAt'] as String)?.toLocal()
          : null,
      deletedAt: json['deletedAt'] is String
          ? DateTime.tryParse(json['deletedAt'] as String)?.toLocal()
          : null,
    );
  }
}
