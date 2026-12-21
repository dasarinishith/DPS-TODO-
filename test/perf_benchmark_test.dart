// Performance benchmark for DPS TODO with a deterministic 5,000-task
// dataset. This is test-only instrumentation: it changes no app features,
// design, or persisted data formats. It prints `PERF|metric|ms` lines so
// before/after optimization timings can be compared mechanically.
//
// Run: flutter test test/perf_benchmark_test.dart

import 'dart:convert';

import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/excel_service.dart';
import 'package:dps_todo/services/notification_service.dart';
import 'package:dps_todo/state/task_store.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 17, 10, 0);
  const totalTasks = 5000;

  List<Map<String, dynamic>> seedTasks() {
    final tasks = <Map<String, dynamic>>[];
    var notifId = 1;
    DateTime dueFor(int i) {
      final bucket = i % 10;
      final hour = 8 + (i % 10);
      final minute = (i * 7) % 60;
      switch (bucket) {
        case 0:
        case 1:
        case 2: // ~30% due today
          return DateTime(2026, 12, 17, hour, minute);
        case 3:
        case 4:
        case 5: // ~30% overdue (yesterday and older)
          return DateTime(2026, 12, 16 - (i % 5), hour, minute);
        case 6:
        case 7: // ~20% upcoming
          return DateTime(2026, 12, 18 + (i % 45), hour, minute);
        case 8: // ~10% completed today
        case 9: // ~10% completed earlier
          return DateTime(2026, 12, (bucket == 8 ? 17 : 5) - (i % 3),
              hour, minute);
      }
      // Unreachable given bucket covers 0-9; satisfies non-null return.
      return DateTime(2026, 12, 17, hour, minute);
    }

    for (var i = 0; i < totalTasks; i++) {
      final due = dueFor(i);
      final completed = (i % 10) >= 8;
      final reminder = i % 10 == 0 ? 'atTime' : 'none';
      tasks.add({
        'id': 'seed-task-${i.toString().padLeft(6, '0')}',
        'title': 'Benchmark task number $i with a reasonably long title',
        'dueDate': due.toIso8601String(),
        'originalDueDate': due.toIso8601String(),
        'priority': ['low', 'medium', 'high'][i % 3],
        'category': i % 2 == 0 ? 'personal' : 'business',
        'isCompleted': completed,
        'completedAt': completed ? due.toIso8601String() : null,
        'description': 'Description text for benchmark task $i',
        'reminder': reminder,
        'recurrence': i % 25 == 0 ? 'daily' : 'none',
        'history': [
          {
            'timestamp': due.toIso8601String(),
            'action': 'Created for benchmark',
          },
          {
            'timestamp': due.toIso8601String(),
            'action': 'Second history entry to mirror real data',
          },
        ],
        'notificationId': notifId++,
        'createdAt': due.toIso8601String(),
        'updatedAt': due.toIso8601String(),
      });
    }
    return tasks;
  }

  Future<SharedPreferences> seedPrefs() async {
    final encoded = jsonEncode(seedTasks());
    SharedPreferences.setMockInitialValues({
      'dps_todo_tasks_v1': encoded,
      'dps_todo_next_notif_id': totalTasks + 1,
      'dps_todo_notif_ids_migrated_v2': true,
    });
    FlutterSecureStorage.setMockInitialValues({});
    return SharedPreferences.getInstance();
  }

  void report(String metric, Stopwatch sw) {
    // ignore: avoid_print
    print('PERF|$metric|${sw.elapsedMilliseconds}');
  }

  test('benchmark: startup load, getters, mutations, excel, notifications',
      () async {
    final service = NotificationService.instance;
    final prefs = await seedPrefs();

    // ── Startup: store.load over 5,000 persisted tasks ────────────────────
    var sw = Stopwatch()..start();
    final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
    await store.load();
    sw.stop();
    report('load_5000', sw);
    expect(store.tasks.length, totalTasks);
    final syncAfterLoad = service.syncCallCount;

    // ── Derived getters: what every screen build does today ──────────────
    sw = Stopwatch()..start();
    for (var iter = 0; iter < 5; iter++) {
      store.todayPendingTasks;
      store.todayCompletedTasks;
      store.allOverdueTasks;
      store.upcomingTasks;
      store.pendingTasks;
      store.completedTasks;
      store.totalTasks;
      store.completedCount;
      store.pendingCount;
      store.overdueCount;
      // Calendar month grid: 42 cells x (count + pending count).
      final base = DateTime(2026, 12, 1);
      for (var d = 0; d < 42; d++) {
        store.taskCountForDate(base.add(Duration(days: d)));
        store.pendingCountForDate(base.add(Duration(days: d)));
      }
      // Insights: 7 days of per-day lists.
      for (var d = 0; d < 7; d++) {
        store.tasksForDate(fixedNow.subtract(Duration(days: 6 - d)));
      }
    }
    sw.stop();
    report('getters_suite_x5', sw);

    // ── Single-task save: add ──────────────────────────────────────────────
    var syncBefore = service.syncCallCount;
    sw = Stopwatch()..start();
    await store.addTask(
      title: 'Perf add task',
      dueDate: fixedNow.add(const Duration(hours: 2)),
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );
    sw.stop();
    report('add_task', sw);
    final syncDeltaAdd = service.syncCallCount - syncBefore;

    // ── Single-task save: complete toggle ─────────────────────────────────
    final toggleTarget = store.todayPendingTasks.first;
    syncBefore = service.syncCallCount;
    sw = Stopwatch()..start();
    await store.toggleComplete(toggleTarget.id);
    sw.stop();
    report('toggle_complete', sw);
    final syncDeltaToggle = service.syncCallCount - syncBefore;

    // ── Bulk reschedule: 100 overdue tasks to tomorrow ─────────────────────
    final bulkIds =
        store.allOverdueTasks.take(100).map((t) => t.id).toList();
    syncBefore = service.syncCallCount;
    sw = Stopwatch()..start();
    final previousDates =
        await store.rescheduleTasks(bulkIds, DateTime(2026, 12, 18));
    sw.stop();
    report('bulk_reschedule_100', sw);
    expect(previousDates.length, 100);
    final syncDeltaBulk = service.syncCallCount - syncBefore;

    // ── Undo restore of the same 100 tasks ────────────────────────────────
    syncBefore = service.syncCallCount;
    sw = Stopwatch()..start();
    await store.restoreDueDates(previousDates);
    sw.stop();
    report('bulk_restore_100', sw);
    final syncDeltaRestore = service.syncCallCount - syncBefore;

    // ── Excel export encode for all tasks ─────────────────────────────────
    sw = Stopwatch()..start();
    final bytes = ExcelService.encodeTasksToBytes(store.tasks);
    sw.stop();
    report('excel_encode_5000', sw);
    expect(bytes.isNotEmpty, isTrue);

    // ── Excel import parse of the same workbook ────────────────────────────
    sw = Stopwatch()..start();
    final parsed = ExcelService.parseExcelBytes(bytes, fixedNow);
    sw.stop();
    report('excel_parse_5000', sw);
    expect(parsed.tasks.length, totalTasks + 1);

    // ── Single-task delete ────────────────────────────────────────────────
    syncBefore = service.syncCallCount;
    sw = Stopwatch()..start();
    await store.deleteTask(store.todayPendingTasks.first.id);
    sw.stop();
    report('delete_task', sw);
    final syncDeltaDelete = service.syncCallCount - syncBefore;

    // ignore: avoid_print
    print(
      'PERF|sync_counts|'
      'afterLoad=$syncAfterLoad,add=$syncDeltaAdd,toggle=$syncDeltaToggle,'
      'bulk100=$syncDeltaBulk,restore100=$syncDeltaRestore,'
      'delete=$syncDeltaDelete',
    );
  }, timeout: const Timeout(Duration(minutes: 10)));
}
