import 'dart:convert';
import 'dart:typed_data';

import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/excel_service.dart';
import 'package:dps_todo/services/notification_service.dart';
import 'package:dps_todo/state/task_store.dart';
import 'package:dps_todo/widgets/add_task_sheet.dart';
import 'package:excel/excel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 17, 10, 0);

  void resetServiceHooks() {
    final s = NotificationService.instance;
    s.lastScheduledTaskId = null;
    s.lastScheduledNotificationId = null;
    s.lastCancelledNotificationId = null;
    s.lastSyncedScheduledIds = const [];
    s.lastSyncedCancelledIds = const [];
    s.syncCallCount = 0;
    s.cancelAllCallCount = 0;
  }

  group('Item 1: Unique persisted 32-bit notification IDs', () {
    test('tasks created in the same microsecond get distinct persisted IDs',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      for (var i = 0; i < 20; i++) {
        await store.addTask(
          title: 'Task $i',
          dueDate: fixedNow.add(Duration(hours: i + 1)),
          priority: TaskPriority.medium,
          category: TaskCategory.personal,
        );
      }

      final ids = store.tasks.map((t) => t.notificationId).toList();
      expect(ids.toSet().length, 20);
      for (final id in ids) {
        expect(id, greaterThan(0));
        expect(id, lessThanOrEqualTo(TodoTask.maxNotificationId));
      }

      // Reloading preserves the exact assigned notification IDs.
      final reloaded = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await reloaded.load();
      expect(reloaded.tasks.map((t) => t.notificationId).toList(), ids);
    });

    test('migration assigns unique IDs to legacy tasks and cancels old once',
        () async {
      resetServiceHooks();
      final legacyTasks = List.generate(5, (i) {
        return {
          'id': '${fixedNow.microsecondsSinceEpoch}_$i',
          'title': 'Legacy $i',
          'dueDate': fixedNow.add(Duration(hours: i + 1)).toIso8601String(),
          'originalDueDate':
              fixedNow.add(Duration(hours: i + 1)).toIso8601String(),
          'priority': 'medium',
          'category': 'personal',
          'isCompleted': false,
          'description': '',
          'reminder': 'atTime',
          'recurrence': 'none',
          'history': <dynamic>[],
        };
      });

      SharedPreferences.setMockInitialValues({
        'dps_todo_tasks_v1': jsonEncode(legacyTasks),
      });
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      final ids = store.tasks.map((t) => t.notificationId).toSet();
      expect(ids.length, 5);
      expect(NotificationService.instance.cancelAllCallCount, 1);

      // Second load after migration must NOT cancelAll again.
      final reloaded = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await reloaded.load();
      expect(NotificationService.instance.cancelAllCallCount, 1);
      expect(
        reloaded.tasks.map((t) => t.notificationId).toSet(),
        ids,
      );
    });
  });

  group('Item 3: Imported tasks sync notifications immediately', () {
    test('importTasks calls syncAllTasks without waiting for restart',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      resetServiceHooks();
      final imported = [
        TodoTask(
          id: 'imp_1',
          title: 'Imported task',
          dueDate: fixedNow.add(const Duration(hours: 3)),
          originalDueDate: fixedNow.add(const Duration(hours: 3)),
          priority: TaskPriority.high,
          category: TaskCategory.business,
          reminder: TaskReminder.tenMinBefore,
        ),
      ];

      await store.importTasks(imported);

      final service = NotificationService.instance;
      expect(service.syncCallCount, 1);
      expect(
        service.lastSyncedScheduledIds,
        contains(store.tasks.single.notificationId),
      );
    });
  });

  group('Item 4: Recurring tasks do not create duplicate next occurrences', () {
    test('complete -> reopen -> complete creates only one next occurrence',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      await store.addTask(
        title: 'Weekly review',
        dueDate: DateTime(2026, 12, 17, 15, 0),
        priority: TaskPriority.medium,
        category: TaskCategory.business,
        recurrence: TaskRecurrence.weekly,
      );

      final id = store.tasks.single.id;

      await store.toggleComplete(id);
      expect(store.tasks.length, 2);
      final firstGeneratedId =
          store.tasks.firstWhere((t) => t.id == id).nextOccurrenceId;
      expect(firstGeneratedId, isNotNull);

      // Reopen and complete again.
      await store.toggleComplete(id);
      await store.toggleComplete(id);
      expect(store.tasks.length, 2);

      // Link persists across reload.
      final reloaded = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await reloaded.load();
      await reloaded.toggleComplete(id); // reopen
      await reloaded.toggleComplete(id); // complete again
      expect(reloaded.tasks.length, 2);
    });
  });

  group('Item 5: Monthly recurrence anchor day prevents drift', () {
    test('Jan 31 -> Feb 28 -> Mar 31 -> Apr 30 -> May 31 and Dec 31 -> Jan 31',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      await store.addTask(
        title: 'Month-end bill',
        dueDate: DateTime(2027, 1, 31, 9, 0),
        priority: TaskPriority.high,
        category: TaskCategory.personal,
        recurrence: TaskRecurrence.monthly,
      );

      var currentId = store.tasks.single.id;
      final expected = <DateTime>[
        DateTime(2027, 2, 28, 9, 0),
        DateTime(2027, 3, 31, 9, 0),
        DateTime(2027, 4, 30, 9, 0),
        DateTime(2027, 5, 31, 9, 0),
        DateTime(2027, 6, 30, 9, 0),
        DateTime(2027, 7, 31, 9, 0),
        DateTime(2027, 8, 31, 9, 0),
        DateTime(2027, 9, 30, 9, 0),
        DateTime(2027, 10, 31, 9, 0),
        DateTime(2027, 11, 30, 9, 0),
        DateTime(2027, 12, 31, 9, 0),
        DateTime(2028, 1, 31, 9, 0),
        DateTime(2028, 2, 29, 9, 0), // leap year!
        DateTime(2028, 3, 31, 9, 0),
      ];

      for (final date in expected) {
        await store.toggleComplete(currentId);
        final next = store.tasks.firstWhere((t) => !t.isCompleted);
        expect(next.dueDate, date);
        expect(next.recurrenceAnchorDay, 31);
        currentId = next.id;
      }
    });
  });

  group('Item 6: Safe load on corrupted JSON and unknown enums', () {
    test('bad JSON is backed up before reset and sets loadWarning', () async {
      const corrupt = '{not valid json!!!';
      SharedPreferences.setMockInitialValues({
        'dps_todo_tasks_v1': corrupt,
      });
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      expect(store.tasks, isEmpty);
      expect(store.loadWarning, isNotNull);
      expect(prefs.getString('dps_todo_tasks_backup_raw'), corrupt);
    });

    test('unknown enum names fall back safely without crashing', () async {
      final rawTasks = jsonEncode([
        {
          'id': 't1',
          'title': 'Future task',
          'dueDate': fixedNow.toIso8601String(),
          'originalDueDate': fixedNow.toIso8601String(),
          'priority': 'ultra_urgent',
          'category': 'space_travel',
          'reminder': 'twoDaysBefore',
          'recurrence': 'yearly',
        },
      ]);
      SharedPreferences.setMockInitialValues({
        'dps_todo_tasks_v1': rawTasks,
        'dps_todo_default_category': 'unknown_cat',
        'dps_todo_default_priority': 'unknown_prio',
        'dps_todo_notif_scope': 'unknown_scope',
        'dps_todo_notif_lead': 'unknown_lead',
        'dps_todo_theme': 'neon',
      });
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      expect(store.tasks.length, 1);
      expect(store.tasks.single.priority, TaskPriority.medium);
      expect(store.tasks.single.category, TaskCategory.personal);
      expect(store.tasks.single.reminder, TaskReminder.none);
      expect(store.tasks.single.recurrence, TaskRecurrence.none);
      expect(store.defaultCategory, TaskCategory.personal);
      expect(store.defaultPriority, TaskPriority.medium);
      expect(store.notificationScope, NotificationScope.allTasks);
      expect(store.defaultReminderTime, TaskReminder.tenMinBefore);
      expect(store.themePreference, ThemePreference.system);
      expect(store.loadWarning, isNotNull);
      expect(prefs.getString('dps_todo_tasks_backup_raw'), rawTasks);
    });
  });

  group('Item 7: Excel export/import round-trip, legacy files, bad dates', () {
    test('re-importing an export updates matches without duplicating',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      await store.addTask(
        title: 'Original task',
        dueDate: DateTime(2026, 12, 20, 14, 30),
        priority: TaskPriority.high,
        category: TaskCategory.business,
        description: 'notes',
        reminder: TaskReminder.tenMinBefore,
      );

      final exportedBytes = ExcelService.encodeTasksToBytes(store.tasks);
      final parsed = ExcelService.parseExcelBytes(exportedBytes, fixedNow);
      expect(parsed.skippedRows, isEmpty);
      expect(parsed.tasks.length, 1);
      expect(parsed.tasks.single.id, store.tasks.single.id);

      final summary = await store.importTasks(parsed.tasks);
      expect(summary.added, 0);
      expect(summary.updated, 1);
      expect(store.tasks.length, 1);
    });

    test('imports legacy file without Task ID, native date/time cells, and '
        'skips unreadable dates', () {
      final excel = Excel.createExcel();
      final sheetName = excel.getDefaultSheet()!;
      final sheet = excel[sheetName];

      // Older 10-column header (no Task ID).
      sheet.appendRow([
        TextCellValue('Title'),
        TextCellValue('Due Date'),
        TextCellValue('Time'),
        TextCellValue('Priority'),
        TextCellValue('Category'),
        TextCellValue('Status'),
        TextCellValue('Description'),
        TextCellValue('Reminder'),
        TextCellValue('Repeat'),
        TextCellValue('Original Due Date'),
      ]);

      // Valid row with native DateCellValue and TimeCellValue.
      sheet.appendRow([
        TextCellValue('Native date row'),
        const DateCellValue(year: 2027, month: 1, day: 15),
        const TimeCellValue(hour: 16, minute: 45),
        TextCellValue('High'),
        TextCellValue('Business'),
        TextCellValue('Pending'),
        TextCellValue('desc'),
        TextCellValue('10 minutes before'),
        TextCellValue('Weekly'),
        const DateCellValue(year: 2027, month: 1, day: 10),
      ]);

      // Invalid row with unreadable date — must be skipped, not turned into today.
      sheet.appendRow([
        TextCellValue('Bad date row'),
        TextCellValue('not-a-real-date'),
        TextCellValue('09:00'),
        TextCellValue('Low'),
        TextCellValue('Personal'),
        TextCellValue('Pending'),
        TextCellValue(''),
        TextCellValue('No reminder'),
        TextCellValue('No repeat'),
        TextCellValue(''),
      ]);

      final bytes = Uint8List.fromList(excel.encode()!);
      final result = ExcelService.parseExcelBytes(bytes, fixedNow);

      expect(result.tasks.length, 1);
      expect(result.tasks.single.title, 'Native date row');
      expect(result.tasks.single.dueDate, DateTime(2027, 1, 15, 16, 45));
      expect(result.tasks.single.originalDueDate, DateTime(2027, 1, 10, 16, 45));
      expect(result.tasks.single.recurrence, TaskRecurrence.weekly);

      expect(result.skippedRows.length, 1);
      expect(result.skippedRows.single.rowNumber, 3);
      expect(result.skippedRows.single.reason, contains('not-a-real-date'));
    });
  });

  group('Item 8: Late-night default date/time rollover', () {
    test('between 11 pm and midnight rolls date to tomorrow when today', () {
      final lateNight = DateTime(2026, 12, 17, 23, 30);
      final result = defaultNewTaskDateTime(now: lateNight);
      expect(result.date, DateTime(2026, 12, 18));
      expect(result.time, const TimeOfDay(hour: 0, minute: 0));
    });

    test('between 11 pm and midnight keeps selected date when not today', () {
      final lateNight = DateTime(2026, 12, 17, 23, 30);
      final futureDate = DateTime(2026, 12, 25);
      final result = defaultNewTaskDateTime(
        now: lateNight,
        initialDate: futureDate,
      );
      expect(result.date, DateTime(2026, 12, 25));
      expect(result.time, const TimeOfDay(hour: 0, minute: 0));
    });

    test('during daytime stays on today and picks next hour', () {
      final result = defaultNewTaskDateTime(now: DateTime(2026, 12, 17, 10, 20));
      expect(result.date, DateTime(2026, 12, 17));
      expect(result.time, const TimeOfDay(hour: 11, minute: 0));
    });
  });

  group('Item 11: iOS 64 pending notification cap and refill', () {
    test('planSync selects only the soonest 64 reminders and cancels overflow',
        () {
      final tasks = List.generate(70, (i) {
        final due = fixedNow.add(Duration(hours: 70 - i)); // intentionally unsorted
        return TodoTask(
          id: 't_$i',
          title: 'Task $i',
          dueDate: due,
          originalDueDate: due,
          priority: TaskPriority.medium,
          category: TaskCategory.personal,
          reminder: TaskReminder.atTime,
          notificationId: i + 1,
        );
      });

      final plan = NotificationService.planSync(
        tasks: tasks,
        enabled: true,
        scope: NotificationScope.allTasks,
        defaultLeadTime: TaskReminder.tenMinBefore,
        now: fixedNow,
        maxPending: NotificationService.maxIosPendingNotifications,
      );

      expect(plan.toSchedule.length, 64);
      expect(plan.toCancel.length, 6);

      // Scheduled list must be strictly sorted ascending and strictly before
      // the cancelled overflow tasks.
      for (var i = 1; i < plan.toSchedule.length; i++) {
        expect(
          plan.toSchedule[i - 1].notifyAt.isBefore(plan.toSchedule[i].notifyAt),
          isTrue,
        );
      }
      final latestScheduled = plan.toSchedule.last.notifyAt;
      final cancelledTasks =
          tasks.where((t) => plan.toCancel.contains(t.notificationId));
      for (final cancelled in cancelledTasks) {
        expect(cancelled.dueDate.isAfter(latestScheduled), isTrue);
      }
    });

    test('refreshNotifications refills window on resume', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
      await store.load();

      await store.addTask(
        title: 'Soon task',
        dueDate: fixedNow.add(const Duration(hours: 2)),
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
        reminder: TaskReminder.atTime,
      );

      resetServiceHooks();
      await store.refreshNotifications();
      expect(NotificationService.instance.syncCallCount, 1);
      expect(
        NotificationService.instance.lastSyncedScheduledIds,
        contains(store.tasks.single.notificationId),
      );
    });
  });
}
