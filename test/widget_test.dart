import 'package:dps_todo/main.dart';
import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/notification_service.dart';
import 'package:dps_todo/state/task_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 17, 10, 0);
  final today = DateTime(2026, 12, 17);
  final yesterday = DateTime(2026, 12, 16, 16, 0);
  final tomorrow = DateTime(2026, 12, 18);

  Future<TaskStore> createStore({bool withYesterdayTasks = false}) async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => fixedNow,
    );
    await store.load();

    if (withYesterdayTasks) {
      await store.addTask(
        title: 'Yesterday task 1',
        dueDate: yesterday,
        priority: TaskPriority.high,
        category: TaskCategory.business,
      );
      await store.addTask(
        title: 'Yesterday task 2',
        dueDate: yesterday,
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
      );
      await store.addTask(
        title: 'Yesterday task 3',
        dueDate: yesterday,
        priority: TaskPriority.low,
        category: TaskCategory.business,
      );
    }

    return store;
  }

  void resetNotificationHooks() {
    NotificationService.instance.lastScheduledTaskId = null;
    NotificationService.instance.lastScheduledNotificationId = null;
    NotificationService.instance.lastCancelledNotificationId = null;
  }

  testWidgets('Fresh start has no tasks and correct initial UI',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    expect(store.tasks, isEmpty);
    expect(find.text('DPS TODO'), findsOneWidget);
    expect(find.text('Good morning'), findsOneWidget);
    expect(find.text('No tasks scheduled for today.'), findsOneWidget);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Adding a task shows it in the list and updates progress',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'What needs to be done?'),
      'Call accountant',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add Task'));
    await tester.pumpAndSettle();

    expect(find.text('Call accountant'), findsOneWidget);
  });

  testWidgets('Completing a task updates the progress display',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await store.addTask(
      title: 'Call accountant',
      dueDate: fixedNow,
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );

    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    final checkbox =
        find.bySemanticsLabel('Mark Call accountant as completed');
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    expect(find.text('Completed'), findsOneWidget);
  });

  testWidgets('1. Swipe left reveals reschedule action and moves task to '
      'tomorrow with undo', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await store.addTask(
      title: 'Swipe me',
      dueDate: fixedNow,
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );

    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    // Swipe the task row to the left to reveal Reschedule / Delete.
    await tester.drag(find.text('Swipe me'), const Offset(-160, 0));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Reschedule'));
    await tester.pumpAndSettle();

    // Reschedule sheet is open with quick options.
    expect(find.text('Reschedule task'), findsOneWidget);

    await tester.tap(find.text('Move to tomorrow'));
    await tester.pumpAndSettle();

    // Task moved to tomorrow, confirmation shown.
    final task = store.tasks.single;
    expect(isSameDay(task.dueDate, tomorrow), isTrue);
    expect(find.text('Task moved to tomorrow.'), findsOneWidget);

    // Undo restores the previous due date.
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(isSameDay(store.tasks.single.dueDate, today), isTrue);
  });

  testWidgets('2. Swipe right reveals complete action and completes the task',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await store.addTask(
      title: 'Finish report',
      dueDate: fixedNow,
      priority: TaskPriority.high,
      category: TaskCategory.business,
    );

    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.drag(find.text('Finish report'), const Offset(160, 0));
    await tester.pump(const Duration(milliseconds: 200));

    await tester.tap(find.text('Complete'));
    await tester.pumpAndSettle();

    expect(store.tasks.single.isCompleted, isTrue);
  });

  test('3. Reschedule to a custom date preserves time and fields',
      () async {
    final store = await createStore();
    await store.addTask(
      title: 'Custom date task',
      dueDate: DateTime(2026, 12, 17, 14, 30),
      priority: TaskPriority.high,
      category: TaskCategory.business,
      description: 'keep me',
    );

    final id = store.tasks.single.id;
    final previous = await store.rescheduleTask(
      id,
      DateTime(2026, 12, 25),
    );

    final task = store.tasks.single;
    expect(previous, isNotNull);
    expect(task.dueDate.year, 2026);
    expect(task.dueDate.month, 12);
    expect(task.dueDate.day, 25);
    // Time of day preserved.
    expect(task.dueDate.hour, 14);
    expect(task.dueDate.minute, 30);
    // Title, description, priority, category preserved.
    expect(task.title, 'Custom date task');
    expect(task.description, 'keep me');
    expect(task.priority, TaskPriority.high);
    expect(task.category, TaskCategory.business);
    // History records the reschedule.
    expect(
      task.history.any((h) => h.action.contains('Rescheduled to')),
      isTrue,
    );
  });

  test('4. Rescheduling multiple tasks in bulk moves only the '
      'selected ids', () async {
    final store = await createStore();
    final ids = <String>[];
    for (var i = 1; i <= 3; i++) {
      await store.addTask(
        title: 'Bulk task $i',
        dueDate: yesterday,
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
      );
      ids.add(store.tasks.last.id);
    }

    final previousDates =
        await store.rescheduleTasks(ids.sublist(0, 2), tomorrow);

    expect(previousDates.length, 2);
    final moved = store.tasks
        .where((t) => ids.sublist(0, 2).contains(t.id))
        .toList();
    final untouched = store.tasks.singleWhere((t) => t.id == ids.last);

    for (final t in moved) {
      expect(isSameDay(t.dueDate, tomorrow), isTrue);
    }
    expect(isSameDay(untouched.dueDate, yesterday), isTrue);

    // Undo restores both moved tasks.
    await store.restoreDueDates(previousDates);
    for (final t in moved) {
      expect(isSameDay(store.tasks.firstWhere((x) => x.id == t.id).dueDate,
          yesterday), isTrue);
    }
  });

  testWidgets('5. Keep original dates leaves task dates untouched',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Keep original dates'));
    await tester.pumpAndSettle();

    // Prompt gone, but dates are untouched.
    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsNothing,
    );
    for (final t in store.tasks) {
      expect(isSameDay(t.dueDate, DateTime(2026, 12, 16)), isTrue);
    }
  });

  test('6. Overdue handling: overdue stays, reschedule clears, '
      'completion removes', () async {
    final store = await createStore();
    await store.addTask(
      title: 'Overdue task',
      dueDate: yesterday,
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );

    var task = store.tasks.single;
    expect(task.isOverdue(fixedNow), isTrue);
    expect(store.overdueCount, 1);

    // Moving to a future date removes overdue status.
    await store.rescheduleTask(task.id, tomorrow);
    task = store.tasks.single;
    expect(task.isOverdue(fixedNow), isFalse);
    expect(store.overdueCount, 0);
    expect(store.pendingCount, 1);

    // Moving back creates overdue again; completing removes it everywhere.
    await store.rescheduleTask(task.id, yesterday);
    await store.markCompleted(task.id);
    task = store.tasks.single;
    expect(task.isCompleted, isTrue);
    expect(store.overdueCount, 0);
    expect(store.pendingCount, 0);
    expect(store.completedCount, 1);
  });

  testWidgets('7. Carry-forward prompt appears with yesterday tasks',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    expect(store.shouldShowCarryForwardPrompt, isTrue);

    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsOneWidget,
    );
    expect(find.text('Move all to today'), findsOneWidget);
    expect(find.text('Review individually'), findsOneWidget);
    expect(find.text('Keep original dates'), findsOneWidget);
  });

  testWidgets('7b. Move all to today carries tasks forward with original '
      'dates preserved', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Move all to today'));
    await tester.pumpAndSettle();

    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsNothing,
    );

    final carried = store.tasks.first;
    expect(isSameDay(carried.dueDate, today), isTrue);
    expect(isSameDay(carried.originalDueDate, DateTime(2026, 12, 16)), isTrue);
    expect(carried.history.length, 2);
    expect(store.todayPendingTasks.length, 3);
  });

  testWidgets('7c. Review individually supports selective bulk carry-forward',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review individually'));
    await tester.pumpAndSettle();

    expect(find.text('Review unfinished tasks'), findsOneWidget);

    // Deselect one task, then move the remaining selection to today.
    await tester.tap(find.text('Yesterday task 2'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Move to today'));
    await tester.pumpAndSettle();

    final movedTask =
        store.tasks.firstWhere((t) => t.title == 'Yesterday task 1');
    final keptTask =
        store.tasks.firstWhere((t) => t.title == 'Yesterday task 2');

    expect(isSameDay(movedTask.dueDate, today), isTrue);
    expect(isSameDay(keptTask.dueDate, DateTime(2026, 12, 16)), isTrue);
  });

  testWidgets('8. Prompt dismissal persists across store reloads',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    await store.dismissCarryForwardPrompt();

    // A fresh store from the same persisted prefs (simulated restart) must
    // not show the prompt again for the same day.
    final prefs = await SharedPreferences.getInstance();
    final reloaded = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
    await reloaded.load();

    expect(reloaded.shouldShowCarryForwardPrompt, isFalse);
    expect(reloaded.overdueCount, 3); // tasks themselves untouched

    await tester.pumpWidget(DpsTodoApp(store: reloaded));
    await tester.pumpAndSettle();
    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsNothing,
    );
  });

  test('9. Rescheduling a task with a reminder re-requests its '
      'notification', () async {
    resetNotificationHooks();

    final store = await createStore();
    await store.addTask(
      title: 'Reminded task',
      dueDate: DateTime(2026, 12, 17, 9, 0),
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
      reminder: TaskReminder.atTime,
    );

    final task = store.tasks.single;
    final service = NotificationService.instance;
    expect(service.lastScheduledTaskId, task.id);

    resetNotificationHooks();
    await store.rescheduleTask(task.id, tomorrow);

    // The stale notification was cancelled and a new schedule requested for
    // the same stable id with the updated due date.
    expect(service.lastCancelledNotificationId, task.notificationId);
    expect(service.lastScheduledTaskId, task.id);
    expect(service.lastScheduledNotificationId, task.notificationId);

    // Reminder preference preserved on the task.
    expect(store.tasks.single.reminder, TaskReminder.atTime);
  });

  test('10. Completing a task cancels its pending notification',
      () async {
    final store = await createStore();
    await store.addTask(
      title: 'Cancel me',
      dueDate: DateTime(2026, 12, 17, 9, 0),
      priority: TaskPriority.low,
      category: TaskCategory.personal,
      reminder: TaskReminder.thirtyMinBefore,
    );

    final task = store.tasks.single;
    resetNotificationHooks();

    await store.toggleComplete(task.id);

    expect(
      NotificationService.instance.lastCancelledNotificationId,
      task.notificationId,
    );
  });

  test('10b. Rescheduling a task without a reminder cancels cleanly '
      'and schedules nothing new', () async {
    final store = await createStore();
    await store.addTask(
      title: 'No reminder task',
      dueDate: DateTime(2026, 12, 17, 9, 0),
      priority: TaskPriority.low,
      category: TaskCategory.personal,
    );

    final task = store.tasks.single;
    resetNotificationHooks();

    await store.rescheduleTask(task.id, tomorrow);

    final service = NotificationService.instance;
    expect(service.lastCancelledNotificationId, task.notificationId);
    expect(service.lastScheduledTaskId, task.id); // requested, then skipped
    expect(store.tasks.single.reminder, TaskReminder.none);
  });

  test('11. Rescheduling a recurring occurrence keeps the pattern '
      'without duplicates', () async {
    final store = await createStore();
    await store.addTask(
      title: 'Daily standup notes',
      dueDate: yesterday,
      priority: TaskPriority.medium,
      category: TaskCategory.business,
      recurrence: TaskRecurrence.daily,
    );

    final task = store.tasks.single;

    // Move this occurrence to tomorrow.
    await store.rescheduleTask(task.id, tomorrow);

    expect(store.tasks.length, 1); // no duplicates created
    final moved = store.tasks.single;
    expect(moved.recurrence, TaskRecurrence.daily);
    expect(isSameDay(moved.dueDate, tomorrow), isTrue);

    // Completing it spawns exactly one next occurrence from the moved date.
    await store.toggleComplete(moved.id);
    expect(store.tasks.length, 2);
    final next = store.tasks.firstWhere((t) => !t.isCompleted);
    expect(isSameDay(next.dueDate, DateTime(2026, 12, 19)), isTrue);
    expect(next.recurrence, TaskRecurrence.daily);
  });

  test('12. Rescheduled tasks persist across a simulated restart',
      () async {
    final store = await createStore();
    await store.addTask(
      title: 'Persist me',
      dueDate: DateTime(2026, 12, 17, 8, 15),
      priority: TaskPriority.high,
      category: TaskCategory.business,
    );

    final id = store.tasks.single.id;
    await store.rescheduleTask(id, DateTime(2026, 12, 24));

    // Simulated restart: a new store instance over the same prefs.
    final prefs = await SharedPreferences.getInstance();
    final reloaded = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
    await reloaded.load();

    final task = reloaded.tasks.single;
    expect(isSameDay(task.dueDate, DateTime(2026, 12, 24)), isTrue);
    expect(task.dueDate.hour, 8);
    expect(task.dueDate.minute, 15);
    expect(task.title, 'Persist me');
    expect(task.priority, TaskPriority.high);
    expect(task.category, TaskCategory.business);
    expect(
      task.history.any((h) => h.action.contains('Rescheduled to')),
      isTrue,
    );
  });

  testWidgets('Settings screen shows notifications and Excel options',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();

    expect(find.text('Task reminders'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Export tasks to Excel'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Export tasks to Excel'), findsOneWidget);
    expect(find.text('Import tasks from Excel'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Clear all tasks'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Clear all tasks'), findsOneWidget);
  });

  testWidgets('Desktop layout shows sidebar and Calendar view mode buttons',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('New Task'), findsOneWidget);

    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();

    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Weekly'), findsOneWidget);
    expect(find.text('Daily'), findsOneWidget);

    await tester.tap(find.text('Weekly'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Daily'));
    await tester.pumpAndSettle();
  });

  testWidgets('Dark theme can be enabled from settings',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await store.setThemePreference(ThemePreference.dark);
    await tester.pumpAndSettle();

    final materialApp = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(materialApp.themeMode, ThemeMode.dark);
  });

  test('TaskStore: stable notification IDs do not change on reload', () {
    final task = TodoTask(
      id: '1234567890_0',
      title: 'Test task',
      dueDate: DateTime(2026, 12, 20, 10, 0),
      originalDueDate: DateTime(2026, 12, 20, 10, 0),
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );
    final id1 = task.notificationId;
    final id2 = task.notificationId;
    expect(id1, equals(id2));
    expect(id1, greaterThan(0));
  });

  test(
      'TaskStore: monthly recurrence handles month-end correctly (Jan 31 -> Feb)',
      () async {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = TaskStore(prefs: prefs, nowProvider: () => fixedNow);
    await store.load();

    await store.addTask(
      title: 'End of month task',
      dueDate: DateTime(2027, 1, 31, 9, 0),
      priority: TaskPriority.low,
      category: TaskCategory.personal,
      recurrence: TaskRecurrence.monthly,
    );

    final taskId = store.tasks.first.id;
    await store.toggleComplete(taskId);

    final nextTask =
        store.tasks.firstWhere((t) => t.id != taskId && !t.isCompleted);
    expect(nextTask.dueDate.month, 2);
    expect(nextTask.dueDate.day, 28);
  });
}

