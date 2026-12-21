import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../models/task.dart';

enum SyncStatus {
  unconfigured('Not configured'),
  idle('Up to date'),
  syncing('Syncing…'),
  offline('Offline'),
  error('Sync error');

  const SyncStatus(this.label);
  final String label;
}

/// Abstract secret storage so tests can inject an in-memory implementation
/// while production uses [FlutterSecureStorage].
abstract class SyncTokenStore {
  Future<String?> read();
  Future<void> write(String token);
  Future<void> delete();
}

class SecureSyncTokenStore implements SyncTokenStore {
  const SecureSyncTokenStore();
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'dps_todo_sheets_sync_token';

  @override
  Future<String?> read() => _storage.read(key: _tokenKey);

  @override
  Future<void> write(String token) =>
      _storage.write(key: _tokenKey, value: token);

  @override
  Future<void> delete() => _storage.delete(key: _tokenKey);
}

class SyncResult {
  const SyncResult({
    required this.ok,
    this.pushed = 0,
    this.pulled = 0,
    this.conflicts = 0,
    this.errorMessage,
  });

  final bool ok;
  final int pushed;
  final int pulled;
  final int conflicts;
  final String? errorMessage;
}

/// HTTP POST transport returning decoded JSON. Injectable for unit tests.
typedef SyncTransport =
    Future<Map<String, dynamic>> Function(
      Uri uri,
      Map<String, dynamic> payload,
    );

/// Handles Google Apps Script Web App sync with persistent offline queue,
/// batched pushes, cursor-based pulls, exponential backoff retries, and
/// explicit POST -> GET redirect handling.
class SyncService extends ChangeNotifier {
  SyncService({
    SharedPreferences? prefs,
    SyncTokenStore? tokenStore,
    SyncTransport? transport,
    Future<void> Function(Duration)? delayFn,
    this.batchSize = 100,
    this.pullLimit = 500,
    this.maxRetries = 3,
  }) : _prefs = prefs,
       _tokenStore = tokenStore ?? const SecureSyncTokenStore(),
       _transport = transport ?? _defaultHttpTransport,
       _delayFn = delayFn ?? Future<void>.delayed;

  static const String _urlKey = 'dps_todo_sync_url';
  static const String _cursorKey = 'dps_todo_sync_cursor';
  static const String _lastSyncedKey = 'dps_todo_sync_last_at';
  static const String _queueKey = 'dps_todo_sync_queue_v1';

  /// Build-time defaults supplied via `--dart-define` or
  /// `--dart-define-from-file=sync_config.json` so secrets are never committed.
  static const String _envSyncUrl = String.fromEnvironment('DPS_SYNC_URL');
  static const String _envSyncToken = String.fromEnvironment('DPS_SYNC_TOKEN');
  static const Set<String> _appsScriptHosts = {
    'script.google.com',
    'script.googleusercontent.com',
  };

  final SharedPreferences? _prefs;
  final SyncTokenStore _tokenStore;
  final SyncTransport _transport;
  final Future<void> Function(Duration) _delayFn;
  final int batchSize;
  final int pullLimit;
  final int maxRetries;

  String _webAppUrl = '';
  String? _cachedToken;
  int _lastCursor = 0;
  DateTime? _lastSyncedAt;
  final Set<String> _pendingIds = <String>{};
  SyncStatus _status = SyncStatus.unconfigured;
  String? _lastError;
  bool _inFlight = false;
  Future<SyncResult>? _inFlightFuture;
  bool _loaded = false;

  // ── Getters ──────────────────────────────────────────────────────────────
  String get webAppUrl => _webAppUrl;
  bool get hasToken => _cachedToken != null && _cachedToken!.trim().isNotEmpty;
  bool get isConfigured => isValidWebAppUrl(_webAppUrl) && hasToken;
  int get lastCursor => _lastCursor;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  int get pendingCount => _pendingIds.length;
  Set<String> get pendingIds => Set.unmodifiable(_pendingIds);
  SyncStatus get status => _status;
  String? get lastError => _lastError;
  bool get isSyncing => _inFlight;

  static bool isValidWebAppUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        uri.host == 'script.google.com' &&
        (uri.port == 443) &&
        uri.userInfo.isEmpty &&
        !uri.hasQuery &&
        !uri.hasFragment;
  }

  Future<void> loadConfig() async {
    if (_loaded) return;
    _loaded = true;
    final prefs = _prefs;
    if (prefs != null) {
      _webAppUrl = prefs.getString(_urlKey) ?? '';
      _lastCursor = prefs.getInt(_cursorKey) ?? 0;
      final lastIso = prefs.getString(_lastSyncedKey);
      _lastSyncedAt = lastIso != null ? DateTime.tryParse(lastIso) : null;
      final rawQueue = prefs.getStringList(_queueKey) ?? const [];
      _pendingIds
        ..clear()
        ..addAll(rawQueue.where((id) => id.isNotEmpty));
    }
    try {
      _cachedToken = await _tokenStore.read();
    } catch (_) {
      _cachedToken = null;
    }

    // Fall back to build-time defaults when nothing is saved locally yet.
    if (_webAppUrl.trim().isEmpty && _envSyncUrl.trim().isNotEmpty) {
      _webAppUrl = _envSyncUrl.trim();
    }
    if ((_cachedToken == null || _cachedToken!.trim().isEmpty) &&
        _envSyncToken.trim().isNotEmpty) {
      _cachedToken = _envSyncToken.trim();
    }

    _status = isConfigured ? SyncStatus.idle : SyncStatus.unconfigured;
    notifyListeners();
  }

  Future<void> configure({
    required String url,
    String? token,
    Iterable<String>? initialTaskIds,
  }) async {
    final trimmedUrl = url.trim();
    if (trimmedUrl.isNotEmpty && !isValidWebAppUrl(trimmedUrl)) {
      throw const FormatException(
        'Enter a valid HTTPS Google Apps Script URL.',
      );
    }
    _webAppUrl = trimmedUrl;
    await _prefs?.setString(_urlKey, trimmedUrl);

    if (token != null) {
      final trimmedToken = token.trim();
      if (trimmedToken.isEmpty) {
        _cachedToken = null;
        await _tokenStore.delete();
      } else {
        _cachedToken = trimmedToken;
        await _tokenStore.write(trimmedToken);
      }
    }

    if (isConfigured) {
      if (_lastCursor == 0 && initialTaskIds != null) {
        await enqueueAll(initialTaskIds);
      }
      _status = SyncStatus.idle;
      _lastError = null;
    } else {
      _status = SyncStatus.unconfigured;
    }
    notifyListeners();
  }

  Future<void> enqueue(String id) async {
    if (id.isEmpty) return;
    if (_pendingIds.add(id)) {
      await _persistQueue();
      notifyListeners();
    }
  }

  Future<void> enqueueAll(Iterable<String> ids) async {
    var changed = false;
    for (final id in ids) {
      if (id.isNotEmpty && _pendingIds.add(id)) {
        changed = true;
      }
    }
    if (changed) {
      await _persistQueue();
      notifyListeners();
    }
  }

  Future<void> _persistQueue() async {
    await _prefs?.setStringList(_queueKey, _pendingIds.toList());
  }

  Future<void> _persistCursor() async {
    await _prefs?.setInt(_cursorKey, _lastCursor);
  }

  Future<void> _markSyncedNow(DateTime when) async {
    _lastSyncedAt = when;
    await _prefs?.setString(_lastSyncedKey, when.toIso8601String());
  }

  /// Sends a lightweight `ping` request to verify URL + token.
  Future<SyncResult> testConnection() async {
    await loadConfig();
    if (!isConfigured) {
      return const SyncResult(
        ok: false,
        errorMessage: 'Enter both the Web App URL and secret token first.',
      );
    }

    final uri = Uri.tryParse(_webAppUrl);
    if (uri == null || !isValidWebAppUrl(_webAppUrl)) {
      return const SyncResult(
        ok: false,
        errorMessage: 'Enter a valid HTTPS Google Apps Script URL.',
      );
    }

    try {
      final response = await _transport(uri, {
        'action': 'ping',
        'token': _cachedToken,
      });
      if (response['ok'] == true) {
        return const SyncResult(ok: true);
      }
      return const SyncResult(
        ok: false,
        errorMessage: 'Connection rejected. Check your sync settings.',
      );
    } catch (e) {
      return SyncResult(ok: false, errorMessage: _friendlyError(e));
    }
  }

  /// Performs a full push (queued changes in batches) followed by cursor-based
  /// pull. Applies remote changes via [onApplyRemote]. Never wipes local data
  /// on bad or empty responses.
  Future<SyncResult> syncNow({
    required Map<String, TodoTask> Function() getLocalById,
    required Future<int> Function(List<TodoTask> remoteTasks) onApplyRemote,
    required DateTime Function() nowProvider,
  }) async {
    await loadConfig();
    if (!isConfigured) {
      _status = SyncStatus.unconfigured;
      notifyListeners();
      return const SyncResult(
        ok: false,
        errorMessage: 'Sync is not configured.',
      );
    }

    if (_inFlightFuture != null) {
      return _inFlightFuture!;
    }

    final future = _runSync(
      getLocalById: getLocalById,
      onApplyRemote: onApplyRemote,
      nowProvider: nowProvider,
    );
    _inFlightFuture = future;
    return future;
  }

  Future<SyncResult> _runSync({
    required Map<String, TodoTask> Function() getLocalById,
    required Future<int> Function(List<TodoTask> remoteTasks) onApplyRemote,
    required DateTime Function() nowProvider,
  }) async {
    final uri = Uri.tryParse(_webAppUrl);
    if (uri == null || !isValidWebAppUrl(_webAppUrl)) {
      _status = SyncStatus.error;
      _lastError = 'Enter a valid HTTPS Google Apps Script URL.';
      notifyListeners();
      return SyncResult(ok: false, errorMessage: _lastError);
    }

    _inFlight = true;
    _status = SyncStatus.syncing;
    _lastError = null;
    notifyListeners();

    var totalPushed = 0;
    var totalPulled = 0;
    var totalConflicts = 0;

    try {
      // Loop so any edit/delete queued while a push was in-flight is flushed
      // immediately instead of being dropped or waiting until next launch.
      var pass = 0;
      const maxPasses = 5;
      while (pass < maxPasses) {
        pass++;

        // First sync with existing local tasks: ensure all local records are queued.
        if (_lastCursor == 0 && _pendingIds.isEmpty) {
          final existing = getLocalById();
          if (existing.isNotEmpty) {
            _pendingIds.addAll(existing.keys);
            await _persistQueue();
          }
        }

        // 1. Push queued items in batches.
        final localSnapshot = getLocalById();
        final queueSnapshot = _pendingIds.toList();
        final toRemoveMissing = <String>[];
        final payloads = <TodoTask>[];
        for (final id in queueSnapshot) {
          final task = localSnapshot[id];
          if (task == null) {
            toRemoveMissing.add(id);
          } else {
            payloads.add(task);
          }
        }
        if (toRemoveMissing.isNotEmpty) {
          _pendingIds.removeAll(toRemoveMissing);
          await _persistQueue();
        }

        for (var i = 0; i < payloads.length; i += batchSize) {
          final end = (i + batchSize < payloads.length)
              ? i + batchSize
              : payloads.length;
          final batch = payloads.sublist(i, end);
          final pushedVersions = <String, DateTime>{
            for (final t in batch) t.id: t.effectiveUpdatedAt,
          };

          final response = await _postWithBackoff(uri, {
            'action': 'push',
            'token': _cachedToken,
            'tasks': batch.map((t) => t.toSyncJson()).toList(),
          });

          if (response['ok'] != true) {
            throw StateError(
              response['error']?.toString() ?? 'Server rejected push batch.',
            );
          }

          // Only remove an ID from the queue if it was NOT modified again
          // (e.g. deleted right after being created) while this push was in-flight.
          final latestLocal = getLocalById();
          final safeToRemove = <String>[];
          for (final entry in pushedVersions.entries) {
            final latest = latestLocal[entry.key];
            if (latest == null ||
                !latest.effectiveUpdatedAt.isAfter(entry.value)) {
              safeToRemove.add(entry.key);
            }
          }
          if (safeToRemove.isNotEmpty) {
            _pendingIds.removeAll(safeToRemove);
            await _persistQueue();
          }
          totalPushed += batch.length;

          // If server reported newer versions as conflicts, apply them.
          final rawConflicts = response['conflicts'];
          if (rawConflicts is List && rawConflicts.isNotEmpty) {
            final conflictTasks = _parseRemoteTasks(rawConflicts);
            if (conflictTasks.isNotEmpty) {
              totalConflicts += await onApplyRemote(conflictTasks);
            }
          }
        }

        // If new local changes (e.g. a delete) were queued during the push,
        // loop immediately to push them too before pulling.
        if (_pendingIds.isNotEmpty && pass < maxPasses) {
          continue;
        }

        // 2. Pull changes since cursor (paginated).
        var hasMore = true;
        var cursor = _lastCursor;
        while (hasMore) {
          final response = await _postWithBackoff(uri, {
            'action': 'pull',
            'token': _cachedToken,
            'sinceCursor': cursor,
            'limit': pullLimit,
          });

          if (response['ok'] != true) {
            throw StateError(
              response['error']?.toString() ?? 'Server rejected pull request.',
            );
          }

          final rawChanges = response['changes'];
          if (rawChanges is! List) {
            // Malformed response: do not advance cursor or wipe local data.
            throw const FormatException('Invalid pull response format.');
          }

          if (rawChanges.isNotEmpty) {
            final remoteTasks = _parseRemoteTasks(rawChanges);
            totalPulled += await onApplyRemote(remoteTasks);
          }

          final rawNextCursor = response['nextCursor'];
          if (rawNextCursor is num && rawNextCursor.toInt() >= cursor) {
            cursor = rawNextCursor.toInt();
          }
          hasMore = response['hasMore'] == true;
        }

        _lastCursor = cursor;
        await _persistCursor();

        if (_pendingIds.isEmpty) {
          break;
        }
      }

      await _markSyncedNow(nowProvider());
      _status = SyncStatus.idle;
      _lastError = null;
      return SyncResult(
        ok: true,
        pushed: totalPushed,
        pulled: totalPulled,
        conflicts: totalConflicts,
      );
    } catch (e) {
      final msg = _friendlyError(e);
      _lastError = msg;
      _status = _looksOffline(e) ? SyncStatus.offline : SyncStatus.error;
      return SyncResult(
        ok: false,
        pushed: totalPushed,
        pulled: totalPulled,
        conflicts: totalConflicts,
        errorMessage: msg,
      );
    } finally {
      _inFlight = false;
      _inFlightFuture = null;
      notifyListeners();
    }
  }

  Future<Map<String, dynamic>> _postWithBackoff(
    Uri uri,
    Map<String, dynamic> payload,
  ) async {
    Object? lastErr;
    for (var attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        return await _transport(uri, payload);
      } catch (e) {
        lastErr = e;
        if (attempt >= maxRetries) break;
        final seconds = (2 << attempt).clamp(2, 60);
        await _delayFn(Duration(seconds: seconds));
      }
    }
    throw lastErr ?? StateError('Sync request failed.');
  }

  List<TodoTask> _parseRemoteTasks(List<dynamic> rawList) {
    final parsed = <TodoTask>[];
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) continue;
      try {
        parsed.add(TodoTask.fromJson(item));
      } catch (_) {
        // Skip malformed individual remote rows without aborting or wiping data.
      }
    }
    return parsed;
  }

  bool _looksOffline(Object error) {
    final s = error.toString().toLowerCase();
    return s.contains('socketexception') ||
        s.contains('failed host lookup') ||
        s.contains('network') ||
        s.contains('timeout') ||
        s.contains('connection refused');
  }

  String _friendlyError(Object error) {
    if (_looksOffline(error)) {
      return 'Offline — changes are queued and will sync when back online.';
    }
    return 'Sync failed. Check your sync settings and try again.';
  }

  /// Default HTTP POST transport that:
  /// - Sends `Content-Type: text/plain;charset=utf-8` so web browsers avoid
  ///   CORS preflight OPTIONS requests against Google Apps Script.
  /// - Follows Apps Script's 301/302/303 redirect via GET (up to 5 hops).
  static Future<Map<String, dynamic>> _defaultHttpTransport(
    Uri uri,
    Map<String, dynamic> payload,
  ) async {
    if (!isValidWebAppUrl(uri.toString())) {
      throw const FormatException('Invalid sync endpoint.');
    }
    if (kIsWeb) {
      throw UnsupportedError(
        'Secure redirect validation is unavailable on this platform.',
      );
    }

    final client = http.Client();
    try {
      http.Response response;
      final request = http.Request('POST', uri)
        ..followRedirects = false
        ..headers['Content-Type'] = 'text/plain;charset=utf-8'
        ..body = jsonEncode(payload);

      var streamed = await client
          .send(request)
          .timeout(const Duration(seconds: 30));
      response = await http.Response.fromStream(streamed);

      var currentUri = uri;
      var redirects = 0;
      while (response.statusCode == 301 ||
          response.statusCode == 302 ||
          response.statusCode == 303 ||
          response.statusCode == 307 ||
          response.statusCode == 308) {
        if (response.statusCode == 307 || response.statusCode == 308) {
          throw const FormatException('Unexpected sync redirect.');
        }
        if (redirects >= 5) {
          throw const FormatException('Too many sync redirects.');
        }
        final location = response.headers['location'];
        if (location == null || location.isEmpty) {
          throw const FormatException('Invalid sync redirect.');
        }
        final nextUri = currentUri.resolve(location);
        if (nextUri.scheme != 'https' ||
            !_appsScriptHosts.contains(nextUri.host) ||
            nextUri.port != 443 ||
            nextUri.userInfo.isNotEmpty) {
          throw const FormatException('Invalid sync redirect.');
        }
        currentUri = nextUri;
        final redirectRequest = http.Request('GET', nextUri)
          ..followRedirects = false;
        streamed = await client
            .send(redirectRequest)
            .timeout(const Duration(seconds: 30));
        response = await http.Response.fromStream(streamed);
        redirects++;
      }

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw http.ClientException(
          'HTTP ${response.statusCode} from sync endpoint.',
          uri,
        );
      }

      final body = response.body.trim();
      if (body.isEmpty) {
        throw const FormatException('Empty response from sync endpoint.');
      }

      final decoded = jsonDecode(body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Expected JSON object from sync endpoint.');
      }
      return decoded;
    } finally {
      client.close();
    }
  }
}
