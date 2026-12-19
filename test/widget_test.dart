import 'package:dps_todo/main.dart';
import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/state/task_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 17, 10, 0);

  Future<TaskStore> createStore({bool withYesterdayTasks = false}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => fixedNow,
    );
    await store.load();

    if (withYesterdayTasks) {
      final yesterday = DateTime(2026, 12, 16, 16, 0);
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

  testWidgets('Fresh start has no example data and passes a11y guidelines',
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
    expect(find.text('0/0 completed'), findsOneWidget);
    expect(find.text('No tasks scheduled for today.'), findsOneWidget);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Tasks'), findsOneWidget);
    expect(find.text('Calendar'), findsOneWidget);
    expect(find.text('Insights'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);

    final handle = tester.ensureSemantics();
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  });

  testWidgets(
      'Adding and completing a task updates progress and keeps it visible',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore();
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(FilledButton, 'Add Task'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Task name'),
      'Call accountant',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Add Task').last);
    await tester.pumpAndSettle();

    expect(find.text('Call accountant'), findsOneWidget);
    expect(find.text('0/1 completed'), findsOneWidget);

    final checkbox = find.bySemanticsLabel('Mark Call accountant as completed');
    await tester.tap(checkbox);
    await tester.pumpAndSettle();

    expect(find.text('1/1 completed'), findsOneWidget);
    expect(find.text('Completed (1)'), findsOneWidget);
    expect(find.text('Call accountant'), findsOneWidget);
  });

  testWidgets('Carry forward Keep for today preserves originalDueDate',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);

    final store = await createStore(withYesterdayTasks: true);
    await tester.pumpWidget(DpsTodoApp(store: store));
    await tester.pumpAndSettle();

    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Keep for today'));
    await tester.pumpAndSettle();

    expect(
      find.text('You have 3 unfinished tasks from yesterday.'),
      findsNothing,
    );
    expect(find.text('0/3 completed'), findsOneWidget);

    final carried = store.tasks.first;
    expect(isSameDay(carried.dueDate, fixedNow), isTrue);
    expect(
      isSameDay(carried.originalDueDate, DateTime(2026, 12, 16)),
      isTrue,
    );
    expect(carried.history.length, 2);
  });

  testWidgets('Settings shows Excel export/import options',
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
    expect(find.text('Remind for'), findsOneWidget);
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

  testWidgets('Desktop layout uses left sidebar and Calendar switches views',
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
}
