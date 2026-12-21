import 'dart:convert';
import 'dart:io';

import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/notification_service.dart';
import 'package:dps_todo/services/sync_service.dart';
import 'package:dps_todo/state/task_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _InMemoryTokenStore implements SyncTokenStore {
  String? _token;

  @override
  Future<void> delete() async => _token = null;

  @override
  Future<String?> read() async => _token;

  @override
  Future<void> write(String token) async => _token = token;
}

void main() {
  final t0 = DateTime(2026, 12, 21, 10, 0);

  test('generateTaskId produces unique UUID v4 values', () {
    final ids = List.generate(1000, (_) => generateTaskId());
    expect(ids.toSet().length, 1000);
    final uuidV4 = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
    );
    for (final id in ids.take(20)) {
      expect(uuidV4.hasMatch(id), isTrue, reason: 'Invalid UUID v4: $id');
    }
  });

  test('load migrates existing tasks without createdAt/updatedAt', () async {
    final legacy = [
      {
        'id': 'legacy-1',
        'title': 'Old task',
        'dueDate': t0.toIso8601String(),
        'originalDueDate': t0.toIso8601String(),
        'priority': 'medium',
        'category': 'personal',
        'isCompleted': false,
        'description': '',
        'reminder': 'none',
        'recurrence': 'none',
        'history': <dynamic>[],
      },
    ];
    SharedPreferences.setMockInitialValues({
      'dps_todo_tasks_v1': jsonEncode(legacy),
    });
    final prefs = await SharedPreferences.getInstance();
    final sync = SyncService(
      prefs: prefs,
      tokenStore: _InMemoryTokenStore(),
      transport: (_, __) async => {'ok': true},
    );
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: sync,
    );
    await store.load();

    final migrated = store.tasks.single;
    expect(migrated.createdAt, t0);
    expect(migrated.updatedAt, t0);
  });

  test('offline edits stay queued and set status to offline', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tokenStore = _InMemoryTokenStore();
    final delays = <Duration>[];
    final sync = SyncService(
      prefs: prefs,
      tokenStore: tokenStore,
      delayFn: (d) async => delays.add(d),
      maxRetries: 2,
      transport: (_, __) async => throw const SocketException('No internet'),
    );
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: sync,
    );
    await store.load();

    await store.configureSync(
      url: 'https://script.google.com/macros/s/test/exec',
      token: 'secret',
    );
    await store.addTask(
      title: 'Offline note',
      dueDate: t0.add(const Duration(hours: 2)),
      priority: TaskPriority.high,
      category: TaskCategory.personal,
    );

    final result = await store.syncNow();
    expect(result.ok, isFalse);
    expect(sync.status, SyncStatus.offline);
    expect(sync.pendingCount, 1);
    expect(sync.pendingIds, contains(store.tasks.single.id));
    expect(delays, const [Duration(seconds: 2), Duration(seconds: 4)]);
    // Local task stays untouched.
    expect(store.tasks.length, 1);
  });

  test(
    'sync configuration accepts only HTTPS Google Apps Script URLs',
    () async {
      expect(
        SyncService.isValidWebAppUrl(
          'https://script.google.com/macros/s/deployment/exec',
        ),
        isTrue,
      );
      expect(
        SyncService.isValidWebAppUrl(
          'http://script.google.com/macros/s/deployment/exec',
        ),
        isFalse,
      );
      expect(
        SyncService.isValidWebAppUrl(
          'https://script.google.com.attacker.invalid/macros/s/deployment/exec',
        ),
        isFalse,
      );
      expect(
        SyncService.isValidWebAppUrl(
          'https://user@script.google.com/macros/s/deployment/exec',
        ),
        isFalse,
      );
      expect(
        SyncService.isValidWebAppUrl(
          'https://script.google.com/macros/s/deployment/exec?token=value',
        ),
        isFalse,
      );

      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final sync = SyncService(prefs: prefs, tokenStore: _InMemoryTokenStore());
      await sync.loadConfig();
      await expectLater(
        sync.configure(
          url: 'http://script.google.com/macros/s/deployment/exec',
        ),
        throwsFormatException,
      );
      expect(prefs.getString('dps_todo_sync_url'), isNull);
    },
  );

  test('sync errors do not expose the URL or token', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    const secret = 'private-test-token';
    const url = 'https://script.google.com/macros/s/private-deployment/exec';
    final sync = SyncService(
      prefs: prefs,
      tokenStore: _InMemoryTokenStore(),
      maxRetries: 0,
      transport: (_, __) async => throw Exception('$secret $url'),
    );
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: sync,
    );
    await store.load();
    await store.addTask(
      title: 'Private task title',
      dueDate: t0.add(const Duration(hours: 1)),
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );
    await store.configureSync(url: url, token: secret);

    final result = await store.syncNow();
    expect(result.ok, isFalse);
    expect(result.errorMessage, isNot(contains(secret)));
    expect(result.errorMessage, isNot(contains(url)));
    expect(result.errorMessage, isNot(contains('Private task title')));
  });

  test(
    'retries with exponential backoff and succeeds on third attempt',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final delays = <Duration>[];
      var attempts = 0;

      final sync = SyncService(
        prefs: prefs,
        tokenStore: _InMemoryTokenStore(),
        delayFn: (d) async => delays.add(d),
        maxRetries: 3,
        transport: (_, payload) async {
          if (payload['action'] == 'push') {
            attempts++;
            if (attempts < 3) {
              throw const SocketException('Temporary failure');
            }
            return {
              'ok': true,
              'applied': ['id'],
              'conflicts': [],
              'serverCursor': 1,
            };
          }
          return {'ok': true, 'changes': [], 'nextCursor': 1, 'hasMore': false};
        },
      );
      final store = TaskStore(
        prefs: prefs,
        nowProvider: () => t0,
        syncService: sync,
      );
      await store.load();

      await store.addTask(
        title: 'Retry me',
        dueDate: t0.add(const Duration(hours: 3)),
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
      );
      await store.configureSync(
        url: 'https://script.google.com/macros/s/test/exec',
        token: 'secret',
      );

      final result = await store.syncNow();
      expect(result.ok, isTrue);
      expect(attempts, 3);
      expect(delays, const [Duration(seconds: 2), Duration(seconds: 4)]);
      expect(sync.pendingCount, 0);
      expect(sync.lastCursor, 1);
    },
  );

  test('newest updatedAt wins conflict resolution', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: SyncService(
        prefs: prefs,
        tokenStore: _InMemoryTokenStore(),
        transport: (_, __) async => {'ok': true},
      ),
    );
    await store.load();

    await store.addTask(
      title: 'Local title',
      dueDate: t0.add(const Duration(hours: 1)),
      priority: TaskPriority.low,
      category: TaskCategory.personal,
    );
    final local = store.tasks.single;

    // Remote is older -> local wins and is re-queued.
    final olderRemote = local.copyWith(
      title: 'Stale remote title',
      updatedAt: t0.subtract(const Duration(minutes: 5)),
    );
    final appliedOlder = await store.applyRemoteTasks([olderRemote]);
    expect(appliedOlder, 0);
    expect(store.tasks.single.title, 'Local title');
    expect(store.syncService.pendingIds, contains(local.id));

    // Remote is newer -> remote wins and updates local.
    final newerRemote = local.copyWith(
      title: 'Newer remote title',
      priority: TaskPriority.high,
      updatedAt: t0.add(const Duration(minutes: 10)),
    );
    NotificationService.instance.syncCallCount = 0;
    final appliedNewer = await store.applyRemoteTasks([newerRemote]);
    expect(appliedNewer, 1);
    expect(store.tasks.single.title, 'Newer remote title');
    expect(store.tasks.single.priority, TaskPriority.high);
    expect(NotificationService.instance.syncCallCount, greaterThan(0));
  });

  test(
    'local and remote deletions create tombstones and cancel notifications',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = TaskStore(
        prefs: prefs,
        nowProvider: () => t0,
        syncService: SyncService(
          prefs: prefs,
          tokenStore: _InMemoryTokenStore(),
          transport: (_, __) async => {'ok': true},
        ),
      );
      await store.load();

      await store.addTask(
        title: 'Delete locally',
        dueDate: t0.add(const Duration(hours: 2)),
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
      );
      final localDelId = store.tasks.single.id;
      await store.deleteTask(localDelId);
      expect(store.tasks, isEmpty);
      expect(store.tombstones[localDelId]?.deletedAt, isNotNull);
      expect(store.syncService.pendingIds, contains(localDelId));

      // Add another task and delete it remotely.
      await store.addTask(
        title: 'Delete remotely',
        dueDate: t0.add(const Duration(hours: 4)),
        priority: TaskPriority.high,
        category: TaskCategory.business,
        reminder: TaskReminder.atTime,
      );
      final remoteDelTask = store.tasks.single;
      NotificationService.instance.lastCancelledNotificationId = null;

      await store.applyRemoteTasks([
        remoteDelTask.copyWith(
          deletedAt: t0.add(const Duration(minutes: 5)),
          updatedAt: t0.add(const Duration(minutes: 5)),
        ),
      ]);

      expect(store.tasks, isEmpty);
      expect(store.tombstones[remoteDelTask.id]?.deletedAt, isNotNull);
      expect(
        NotificationService.instance.lastCancelledNotificationId,
        remoteDelTask.notificationId,
      );
    },
  );

  test('bad or empty pull response never wipes local data', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final sync = SyncService(
      prefs: prefs,
      tokenStore: _InMemoryTokenStore(),
      maxRetries: 0,
      transport: (_, payload) async {
        if (payload['action'] == 'push') {
          return {
            'ok': true,
            'applied': [],
            'conflicts': [],
            'serverCursor': 0,
          };
        }
        // Malformed response: missing `changes` list.
        return {'ok': true, 'unexpected': 'payload'};
      },
    );
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: sync,
    );
    await store.load();

    await store.addTask(
      title: 'Keep me safe',
      dueDate: t0.add(const Duration(hours: 1)),
      priority: TaskPriority.medium,
      category: TaskCategory.personal,
    );
    await store.configureSync(
      url: 'https://script.google.com/macros/s/test/exec',
      token: 'secret',
    );

    final result = await store.syncNow();
    expect(result.ok, isFalse);
    expect(store.tasks.length, 1);
    expect(store.tasks.single.title, 'Keep me safe');
  });

  test('first sync with existing tasks pushes all in batches', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final pushedCounts = <int>[];
    final sync = SyncService(
      prefs: prefs,
      tokenStore: _InMemoryTokenStore(),
      batchSize: 2,
      transport: (_, payload) async {
        if (payload['action'] == 'push') {
          final tasks = payload['tasks'] as List<dynamic>;
          pushedCounts.add(tasks.length);
          return {
            'ok': true,
            'applied': [],
            'conflicts': [],
            'serverCursor': 5,
          };
        }
        return {'ok': true, 'changes': [], 'nextCursor': 5, 'hasMore': false};
      },
    );
    final store = TaskStore(
      prefs: prefs,
      nowProvider: () => t0,
      syncService: sync,
    );
    await store.load();

    for (var i = 0; i < 5; i++) {
      await store.addTask(
        title: 'Existing $i',
        dueDate: t0.add(Duration(hours: i + 1)),
        priority: TaskPriority.medium,
        category: TaskCategory.personal,
      );
    }

    await store.configureSync(
      url: 'https://script.google.com/macros/s/test/exec',
      token: 'secret',
    );
    final result = await store.syncNow();
    expect(result.ok, isTrue);
    expect(result.pushed, 5);
    expect(pushedCounts, const [2, 2, 1]);
    expect(sync.pendingCount, 0);
  });

  test(
    '5,000 tasks sync in batches and pull with pagination smoothly',
    () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      final serverRows = <Map<String, dynamic>>[];
      var pushBatches = 0;
      var pullPages = 0;

      final sync = SyncService(
        prefs: prefs,
        tokenStore: _InMemoryTokenStore(),
        batchSize: 100,
        pullLimit: 500,
        transport: (_, payload) async {
          if (payload['action'] == 'push') {
            pushBatches++;
            final tasks = (payload['tasks'] as List)
                .cast<Map<String, dynamic>>();
            serverRows.addAll(tasks);
            return {
              'ok': true,
              'applied': [],
              'conflicts': [],
              'serverCursor': serverRows.length,
            };
          }
          pullPages++;
          final since = payload['sinceCursor'] as int;
          final limit = payload['limit'] as int;
          final end = (since + limit < serverRows.length)
              ? since + limit
              : serverRows.length;
          final slice = since < serverRows.length
              ? serverRows.sublist(since, end)
              : [];
          return {
            'ok': true,
            'changes': slice,
            'nextCursor': end,
            'hasMore': end < serverRows.length,
          };
        },
      );

      final store = TaskStore(
        prefs: prefs,
        nowProvider: () => t0,
        syncService: sync,
      );
      await store.load();

      final bulk = List.generate(
        5000,
        (i) => TodoTask(
          id: 'bulk_$i',
          title: 'Task #$i',
          dueDate: t0.add(Duration(minutes: i)),
          originalDueDate: t0.add(Duration(minutes: i)),
          priority: TaskPriority.values[i % 3],
          category: TaskCategory.values[i % 2],
          createdAt: t0,
          updatedAt: t0,
        ),
      );
      await store.importTasks(bulk);
      await store.configureSync(
        url: 'https://script.google.com/macros/s/test/exec',
        token: 'secret',
      );

      final sw = Stopwatch()..start();
      final result = await store.syncNow();
      sw.stop();

      expect(result.ok, isTrue);
      expect(result.pushed, 5000);
      expect(pushBatches, 50);
      expect(pullPages, 10);
      expect(sync.pendingCount, 0);
      expect(sync.lastCursor, 5000);
      expect(store.tasks.length, 5000);
      // Sanity check: should finish in well under a few seconds in memory.
      expect(sw.elapsedMilliseconds, lessThan(10000));
    },
  );
}
