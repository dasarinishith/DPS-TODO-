/**
 * DPS TODO — Google Sheets Sync Web App (Google Apps Script)
 *
 * Setup:
 * 1. Open your Google Sheet -> Extensions -> Apps Script.
 * 2. Paste this entire file into Code.gs and save.
 * 3. Run the `setup()` function once from the editor toolbar (idempotent).
 * 4. Project Settings -> Script Properties -> Add:
 *      Key:   SYNC_TOKEN
 *      Value: <your long random secret token>
 * 5. Deploy -> New deployment -> Type: Web app
 *      Execute as: Me
 *      Who has access: Anyone
 * 6. Copy the generated Web App URL and paste it + your token into
 *    DPS TODO -> Settings -> Google Sheets Sync.
 *
 * Redeploying without changing the URL:
 *   Deploy -> Manage deployments -> Edit (pencil icon) -> Version: New version -> Deploy.
 */

var SHEET_TASKS = 'Tasks';
var SHEET_DELETED = 'Deleted';
var SHEET_SUMMARY = 'Summary';
var SHEET_META = 'Meta';
var SCHEMA_VERSION = 1;
var DEFAULT_PULL_LIMIT = 500;
var LOCK_TIMEOUT_MS = 30000;

var DELETED_HEADERS = ['id', 'deletedAt', 'updatedAt', 'serverSeq'];

var TASK_HEADERS = [
  'id',
  'title',
  'description',
  'dueDate',
  'originalDueDate',
  'priority',
  'category',
  'reminder',
  'recurrence',
  'isCompleted',
  'completedAt',
  'history',
  'createdAt',
  'updatedAt',
  'deletedAt',
  'nextOccurrenceId',
  'recurrenceAnchorDay',
  'serverSeq',
];

var MONTHLY_HEADERS = [
  'Title',
  'Due Date',
  'Priority',
  'Category',
  'Status',
  'Reminder',
  'Repeat',
  'Description',
  'Completed At',
  'Updated At',
];

/**
 * Idempotent setup — creates Tasks, Summary, Meta, and current month tab
 * only if they do not already exist. Never clears existing user data.
 */
function setup() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();

  // Tasks sheet
  var tasksSheet = ss.getSheetByName(SHEET_TASKS);
  if (!tasksSheet) {
    tasksSheet = ss.insertSheet(SHEET_TASKS);
    tasksSheet.getRange(1, 1, 1, TASK_HEADERS.length).setValues([TASK_HEADERS]);
    tasksSheet.setFrozenRows(1);
    tasksSheet.getRange(1, 1, 1, TASK_HEADERS.length)
      .setFontWeight('bold')
      .setBackground('#0F7C78')
      .setFontColor('#FFFFFF');
    // Force text columns to plain text format to prevent formula interpretation.
    tasksSheet.getRange('A:I').setNumberFormat('@');
    tasksSheet.getRange('K:Q').setNumberFormat('@');
  }

  // Hidden Deleted sheet stores tombstones so other devices still pull
  // deletions while the visible Tasks tab contains only active tasks.
  var deletedSheet = ss.getSheetByName(SHEET_DELETED);
  if (!deletedSheet) {
    deletedSheet = ss.insertSheet(SHEET_DELETED);
    deletedSheet.getRange(1, 1, 1, DELETED_HEADERS.length).setValues([DELETED_HEADERS]);
    deletedSheet.setFrozenRows(1);
    deletedSheet.hideSheet();
  }

  // Meta sheet
  var metaSheet = ss.getSheetByName(SHEET_META);
  if (!metaSheet) {
    metaSheet = ss.insertSheet(SHEET_META);
    var nowIso = new Date().toISOString();
    metaSheet.getRange(1, 1, 5, 2).setValues([
      ['key', 'value'],
      ['schemaVersion', String(SCHEMA_VERSION)],
      ['serverCursor', '0'],
      ['lastUpdatedAt', nowIso],
      ['setupAt', nowIso],
    ]);
    metaSheet.setFrozenRows(1);
    metaSheet.getRange(1, 1, 1, 2)
      .setFontWeight('bold')
      .setBackground('#0F7C78')
      .setFontColor('#FFFFFF');
  }

  // Summary sheet
  var summarySheet = ss.getSheetByName(SHEET_SUMMARY);
  if (!summarySheet) {
    summarySheet = ss.insertSheet(SHEET_SUMMARY);
    summarySheet.getRange(1, 1, 7, 2).setValues([
      ['Metric', 'Value'],
      ['Active Tasks', '=COUNTIFS(Tasks!A2:A,"<>",Tasks!O2:O,"")'],
      ['Completed Tasks', '=COUNTIFS(Tasks!A2:A,"<>",Tasks!O2:O,"",Tasks!J2:J,"true")'],
      ['Pending Tasks', '=COUNTIFS(Tasks!A2:A,"<>",Tasks!O2:O,"",Tasks!J2:J,"<>true")'],
      ['High Priority (Active)', '=COUNTIFS(Tasks!A2:A,"<>",Tasks!O2:O,"",Tasks!F2:F,"high")'],
      ['Deleted (Tombstones)', '=COUNTA(Deleted!A2:A)'],
      ['Server Cursor', '=INDEX(Meta!B:B, MATCH("serverCursor", Meta!A:A, 0))'],
    ]);
    summarySheet.setFrozenRows(1);
    summarySheet.getRange(1, 1, 1, 2)
      .setFontWeight('bold')
      .setBackground('#0F7C78')
      .setFontColor('#FFFFFF');
    summarySheet.autoResizeColumns(1, 2);
  }

  // Ensure current month read-only view tab exists.
  var currentMonthKey = Utilities.formatDate(
    new Date(),
    ss.getSpreadsheetTimeZone() || 'UTC',
    'yyyy-MM'
  );
  if (!ss.getSheetByName(currentMonthKey)) {
    _rebuildMonthlyTab_(ss, currentMonthKey, _readAllTasks_(tasksSheet));
  }

  // Migrate any legacy deleted rows still sitting in Tasks into hidden Deleted.
  _migrateLegacyDeletedRows_(ss, tasksSheet, deletedSheet);
}

function _migrateLegacyDeletedRows_(ss, tasksSheet, deletedSheet) {
  var lastRow = tasksSheet.getLastRow();
  if (lastRow < 2) return;
  var rows = tasksSheet.getRange(2, 1, lastRow - 1, TASK_HEADERS.length).getValues();
  var keepRows = [];
  var movedRows = [];
  var touchedMonths = {};
  var tz = ss.getSpreadsheetTimeZone() || 'UTC';

  for (var i = 0; i < rows.length; i++) {
    var row = rows[i];
    if (!String(row[0] || '')) continue;
    var deletedAtStr = _unsanitizeText_(row[14]);
    var monthKey = _monthKeyFromValue_(row[3], tz);
    if (monthKey) touchedMonths[monthKey] = true;

    if (deletedAtStr) {
      movedRows.push([
        _sanitizeText_(row[0]),
        _sanitizeText_(deletedAtStr),
        _sanitizeText_(_unsanitizeText_(row[13]) || deletedAtStr),
        Number(row[17] || 0),
      ]);
    } else {
      keepRows.push(row);
    }
  }

  if (movedRows.length > 0) {
    tasksSheet.getRange(2, 1, lastRow - 1, TASK_HEADERS.length).clearContent();
    if (keepRows.length > 0) {
      tasksSheet.getRange(2, 1, keepRows.length, TASK_HEADERS.length).setValues(keepRows);
    }
    var delStart = Math.max(deletedSheet.getLastRow() + 1, 2);
    deletedSheet.getRange(delStart, 1, movedRows.length, DELETED_HEADERS.length).setValues(movedRows);
  }

  var activeTasks = keepRows.map(_rowToTask_);
  var monthKeys = Object.keys(touchedMonths);
  for (var m = 0; m < monthKeys.length; m++) {
    _rebuildMonthlyTab_(ss, monthKeys[m], activeTasks);
  }
}

function doGet() {
  return _jsonResponse_({
    ok: false,
    error: 'Use POST with a valid sync token.',
  });
}

function doPost(e) {
  var body;
  try {
    var raw = e && e.postData && e.postData.contents ? e.postData.contents : '';
    body = JSON.parse(raw);
  } catch (err) {
    return _jsonResponse_({ ok: false, error: 'Invalid JSON payload.' });
  }

  if (!_isAuthorized_(body && body.token)) {
    return _jsonResponse_({ ok: false, error: 'Unauthorized.' });
  }

  var action = String((body && body.action) || '').toLowerCase();
  if (action === 'ping') {
    return _handlePing_();
  }
  if (action === 'push') {
    return _handlePush_(body.tasks);
  }
  if (action === 'pull') {
    return _handlePull_(body.sinceCursor, body.limit);
  }

  return _jsonResponse_({
    ok: false,
    error: 'Unknown action. Expected ping, push, or pull.',
  });
}

function _handlePing_() {
  var ss = SpreadsheetApp.getActiveSpreadsheet();
  var metaSheet = ss.getSheetByName(SHEET_META);
  if (!ss.getSheetByName(SHEET_TASKS) || !metaSheet) {
    setup();
    metaSheet = ss.getSheetByName(SHEET_META);
  }
  return _jsonResponse_({
    ok: true,
    schemaVersion: SCHEMA_VERSION,
    serverCursor: _getCursor_(metaSheet),
    serverTime: new Date().toISOString(),
  });
}

function _handlePush_(incomingTasks) {
  if (!Array.isArray(incomingTasks)) {
    return _jsonResponse_({ ok: false, error: 'tasks must be an array.' });
  }

  var lock = LockService.getScriptLock();
  lock.waitLock(LOCK_TIMEOUT_MS);
  try {
    var ss = SpreadsheetApp.getActiveSpreadsheet();
    if (!ss.getSheetByName(SHEET_TASKS) || !ss.getSheetByName(SHEET_META) || !ss.getSheetByName(SHEET_DELETED)) {
      setup();
    }

    var tasksSheet = ss.getSheetByName(SHEET_TASKS);
    var deletedSheet = ss.getSheetByName(SHEET_DELETED);
    var metaSheet = ss.getSheetByName(SHEET_META);
    var cursor = _getCursor_(metaSheet);

    var existingLastRow = tasksSheet.getLastRow();
    var rows = existingLastRow >= 2
      ? tasksSheet.getRange(2, 1, existingLastRow - 1, TASK_HEADERS.length).getValues()
      : [];

    var delLastRow = deletedSheet.getLastRow();
    var deletedRows = delLastRow >= 2
      ? deletedSheet.getRange(2, 1, delLastRow - 1, DELETED_HEADERS.length).getValues()
      : [];

    var rowIndexById = {};
    for (var i = 0; i < rows.length; i++) {
      var existingId = String(rows[i][0] || '');
      if (existingId) {
        rowIndexById[existingId] = i;
      }
    }

    var deletedIndexById = {};
    for (var d = 0; d < deletedRows.length; d++) {
      var delId = String(deletedRows[d][0] || '');
      if (delId) {
        deletedIndexById[delId] = d;
      }
    }

    var applied = [];
    var conflicts = [];
    var touchedMonths = {};
    var tasksDirty = false;
    var deletedDirty = false;

    for (var j = 0; j < incomingTasks.length; j++) {
      var incoming = incomingTasks[j];
      if (!incoming || !incoming.id) continue;

      var id = String(incoming.id);
      var incomingUpdatedAt = _parseMillis_(incoming.updatedAt);
      var isIncomingDelete = Boolean(incoming.deletedAt);

      var hasActive = rowIndexById.hasOwnProperty(id);
      var hasDeleted = deletedIndexById.hasOwnProperty(id);

      var existingUpdatedAt = 0;
      if (hasActive) {
        existingUpdatedAt = _parseMillis_(rows[rowIndexById[id]][13]);
      } else if (hasDeleted) {
        existingUpdatedAt = _parseMillis_(deletedRows[deletedIndexById[id]][2]);
      }

      if (hasActive || hasDeleted) {
        if (incomingUpdatedAt < existingUpdatedAt) {
          if (hasActive) {
            conflicts.push(_rowToTask_(rows[rowIndexById[id]]));
          } else {
            conflicts.push(_deletedRowToTask_(deletedRows[deletedIndexById[id]]));
          }
          continue;
        }
        if (incomingUpdatedAt === existingUpdatedAt) {
          // Equal updatedAt is an idempotent no-op.
          continue;
        }
      }

      if (isIncomingDelete) {
        if (hasActive) {
          var activeIdx = rowIndexById[id];
          var removedMonth = _monthKeyFromIso_(rows[activeIdx][3]);
          if (removedMonth) touchedMonths[removedMonth] = true;
          rows[activeIdx] = null; // mark for removal from visible Tasks sheet
          delete rowIndexById[id];
          tasksDirty = true;
        }
        var incomingDelMonth = _monthKeyFromIso_(incoming.dueDate);
        if (incomingDelMonth) touchedMonths[incomingDelMonth] = true;

        cursor += 1;
        var tombstoneRow = [
          _sanitizeText_(id),
          _sanitizeText_(incoming.deletedAt),
          _sanitizeText_(incoming.updatedAt || incoming.deletedAt),
          cursor,
        ];
        if (hasDeleted) {
          deletedRows[deletedIndexById[id]] = tombstoneRow;
        } else {
          deletedIndexById[id] = deletedRows.length;
          deletedRows.push(tombstoneRow);
        }
        deletedDirty = true;
        applied.push(id);
      } else {
        // Active create or update: remove any older tombstone if restoring.
        if (hasDeleted) {
          deletedRows[deletedIndexById[id]] = null;
          delete deletedIndexById[id];
          deletedDirty = true;
        }
        if (hasActive) {
          var idx = rowIndexById[id];
          var oldMonth = _monthKeyFromIso_(rows[idx][3]);
          if (oldMonth) touchedMonths[oldMonth] = true;
          cursor += 1;
          rows[idx] = _taskToRow_(incoming, cursor);
        } else {
          cursor += 1;
          rowIndexById[id] = rows.length;
          rows.push(_taskToRow_(incoming, cursor));
        }
        var newMonth = _monthKeyFromIso_(incoming.dueDate);
        if (newMonth) touchedMonths[newMonth] = true;
        tasksDirty = true;
        applied.push(id);
      }
    }

    var compactRows = [];
    if (tasksDirty) {
      for (var r = 0; r < rows.length; r++) {
        if (rows[r] !== null) compactRows.push(rows[r]);
      }
      if (existingLastRow >= 2) {
        tasksSheet.getRange(2, 1, existingLastRow - 1, TASK_HEADERS.length).clearContent();
      }
      if (compactRows.length > 0) {
        tasksSheet.getRange(2, 1, compactRows.length, TASK_HEADERS.length).setValues(compactRows);
      }
    } else {
      compactRows = rows;
    }

    if (deletedDirty) {
      var compactDeleted = [];
      for (var dr = 0; dr < deletedRows.length; dr++) {
        if (deletedRows[dr] !== null) compactDeleted.push(deletedRows[dr]);
      }
      if (delLastRow >= 2) {
        deletedSheet.getRange(2, 1, delLastRow - 1, DELETED_HEADERS.length).clearContent();
      }
      if (compactDeleted.length > 0) {
        deletedSheet.getRange(2, 1, compactDeleted.length, DELETED_HEADERS.length).setValues(compactDeleted);
      }
    }

    if (tasksDirty || deletedDirty) {
      _setMeta_(metaSheet, 'serverCursor', String(cursor));
      _setMeta_(metaSheet, 'lastUpdatedAt', new Date().toISOString());

      var monthKeys = Object.keys(touchedMonths);
      if (monthKeys.length > 0) {
        var allTaskObjects = compactRows.map(_rowToTask_);
        for (var m = 0; m < monthKeys.length; m++) {
          _rebuildMonthlyTab_(ss, monthKeys[m], allTaskObjects);
        }
      }
    }

    return _jsonResponse_({
      ok: true,
      applied: applied,
      conflicts: conflicts,
      serverCursor: cursor,
      serverTime: new Date().toISOString(),
    });
  } finally {
    lock.releaseLock();
  }
}

function _handlePull_(sinceCursorRaw, limitRaw) {
  var sinceCursor = Number(sinceCursorRaw || 0);
  if (!isFinite(sinceCursor) || sinceCursor < 0) sinceCursor = 0;

  var limit = Number(limitRaw || DEFAULT_PULL_LIMIT);
  if (!isFinite(limit) || limit < 1) limit = DEFAULT_PULL_LIMIT;
  if (limit > 1000) limit = 1000;

  var ss = SpreadsheetApp.getActiveSpreadsheet();
  if (!ss.getSheetByName(SHEET_TASKS) || !ss.getSheetByName(SHEET_META) || !ss.getSheetByName(SHEET_DELETED)) {
    setup();
  }

  var tasksSheet = ss.getSheetByName(SHEET_TASKS);
  var deletedSheet = ss.getSheetByName(SHEET_DELETED);
  var metaSheet = ss.getSheetByName(SHEET_META);
  var serverCursor = _getCursor_(metaSheet);

  var allTasks = _readAllTasks_(tasksSheet);
  var allDeleted = _readAllDeleted_(deletedSheet);
  var combined = allTasks.concat(allDeleted);
  var matching = [];
  for (var i = 0; i < combined.length; i++) {
    if (Number(combined[i].serverSeq || 0) > sinceCursor) {
      matching.push(combined[i]);
    }
  }

  matching.sort(function (a, b) {
    return Number(a.serverSeq || 0) - Number(b.serverSeq || 0);
  });

  var hasMore = matching.length > limit;
  var slice = hasMore ? matching.slice(0, limit) : matching;
  var nextCursor = slice.length > 0
    ? Number(slice[slice.length - 1].serverSeq || sinceCursor)
    : Math.max(sinceCursor, serverCursor);

  return _jsonResponse_({
    ok: true,
    changes: slice,
    nextCursor: nextCursor,
    hasMore: hasMore,
    serverCursor: serverCursor,
    serverTime: new Date().toISOString(),
  });
}

function _readAllTasks_(tasksSheet) {
  var lastRow = tasksSheet.getLastRow();
  if (lastRow < 2) return [];
  var values = tasksSheet.getRange(2, 1, lastRow - 1, TASK_HEADERS.length).getValues();
  var out = [];
  for (var i = 0; i < values.length; i++) {
    if (!String(values[i][0] || '')) continue;
    out.push(_rowToTask_(values[i]));
  }
  return out;
}

function _readAllDeleted_(deletedSheet) {
  var lastRow = deletedSheet.getLastRow();
  if (lastRow < 2) return [];
  var values = deletedSheet.getRange(2, 1, lastRow - 1, DELETED_HEADERS.length).getValues();
  var out = [];
  for (var i = 0; i < values.length; i++) {
    if (!String(values[i][0] || '')) continue;
    out.push(_deletedRowToTask_(values[i]));
  }
  return out;
}

function _deletedRowToTask_(row) {
  var deletedAt = _unsanitizeText_(row[1]);
  var updatedAt = _unsanitizeText_(row[2]) || deletedAt;
  return {
    id: _unsanitizeText_(row[0]),
    title: '',
    description: '',
    dueDate: updatedAt,
    originalDueDate: updatedAt,
    priority: 'medium',
    category: 'personal',
    reminder: 'none',
    recurrence: 'none',
    isCompleted: false,
    completedAt: null,
    history: [],
    createdAt: updatedAt,
    updatedAt: updatedAt,
    deletedAt: deletedAt,
    nextOccurrenceId: null,
    recurrenceAnchorDay: null,
    serverSeq: Number(row[3] || 0),
  };
}

function _rebuildMonthlyTab_(ss, monthKey, allTasks) {
  var sheet = ss.getSheetByName(monthKey);
  if (!sheet) {
    sheet = ss.insertSheet(monthKey);
  } else {
    sheet.clearContents();
  }

  var rows = [MONTHLY_HEADERS];
  for (var i = 0; i < allTasks.length; i++) {
    var t = allTasks[i];
    if (t.deletedAt) continue;
    if (_monthKeyFromIso_(t.dueDate) !== monthKey) continue;
    rows.push([
      _sanitizeText_(t.title),
      _sanitizeText_(t.dueDate),
      _sanitizeText_(t.priority),
      _sanitizeText_(t.category),
      t.isCompleted ? 'Completed' : 'Pending',
      _sanitizeText_(t.reminder),
      _sanitizeText_(t.recurrence),
      _sanitizeText_(t.description),
      _sanitizeText_(t.completedAt),
      _sanitizeText_(t.updatedAt),
    ]);
  }

  sheet.getRange(1, 1, rows.length, MONTHLY_HEADERS.length).setValues(rows);
  sheet.setFrozenRows(1);
  sheet.getRange(1, 1, 1, MONTHLY_HEADERS.length)
    .setFontWeight('bold')
    .setBackground('#0F7C78')
    .setFontColor('#FFFFFF');
}

function _taskToRow_(task, serverSeq) {
  var historyJson = '';
  if (typeof task.history === 'string') {
    historyJson = task.history;
  } else if (Array.isArray(task.history)) {
    historyJson = JSON.stringify(task.history);
  }

  return [
    _sanitizeText_(task.id),
    _sanitizeText_(task.title),
    _sanitizeText_(task.description || ''),
    _sanitizeText_(task.dueDate || ''),
    _sanitizeText_(task.originalDueDate || task.dueDate || ''),
    _sanitizeText_(task.priority || 'medium'),
    _sanitizeText_(task.category || 'personal'),
    _sanitizeText_(task.reminder || 'none'),
    _sanitizeText_(task.recurrence || 'none'),
    task.isCompleted ? 'true' : 'false',
    _sanitizeText_(task.completedAt || ''),
    _sanitizeText_(historyJson),
    _sanitizeText_(task.createdAt || task.originalDueDate || task.dueDate || ''),
    _sanitizeText_(task.updatedAt || new Date().toISOString()),
    _sanitizeText_(task.deletedAt || ''),
    _sanitizeText_(task.nextOccurrenceId || ''),
    task.recurrenceAnchorDay ? String(task.recurrenceAnchorDay) : '',
    serverSeq,
  ];
}

function _rowToTask_(row) {
  var history = [];
  var rawHistory = _unsanitizeText_(row[11]);
  if (rawHistory) {
    try {
      var parsed = JSON.parse(rawHistory);
      if (Array.isArray(parsed)) history = parsed;
    } catch (_) {
      history = [];
    }
  }

  var anchorRaw = row[16];
  var anchorDay = anchorRaw !== '' && anchorRaw !== null ? Number(anchorRaw) : null;
  if (!isFinite(anchorDay) || anchorDay < 1 || anchorDay > 31) {
    anchorDay = null;
  }

  return {
    id: _unsanitizeText_(row[0]),
    title: _unsanitizeText_(row[1]),
    description: _unsanitizeText_(row[2]),
    dueDate: _unsanitizeText_(row[3]),
    originalDueDate: _unsanitizeText_(row[4]),
    priority: _unsanitizeText_(row[5]),
    category: _unsanitizeText_(row[6]),
    reminder: _unsanitizeText_(row[7]),
    recurrence: _unsanitizeText_(row[8]),
    isCompleted: row[9] === true || String(row[9]).toLowerCase() === 'true',
    completedAt: _unsanitizeText_(row[10]) || null,
    history: history,
    createdAt: _unsanitizeText_(row[12]) || null,
    updatedAt: _unsanitizeText_(row[13]) || null,
    deletedAt: _unsanitizeText_(row[14]) || null,
    nextOccurrenceId: _unsanitizeText_(row[15]) || null,
    recurrenceAnchorDay: anchorDay,
    serverSeq: Number(row[17] || 0),
  };
}

/**
 * Neutralizes spreadsheet formula injection by prefixing values that start
 * with =, +, -, @, tab, or carriage return with a single quote.
 */
function _sanitizeText_(value) {
  if (value === null || value === undefined) return '';
  var s = String(value);
  if (s.length > 0 && /^[=+\-@\t\r]/.test(s)) {
    return "'" + s;
  }
  return s;
}

function _unsanitizeText_(value) {
  if (value === null || value === undefined) return '';
  if (value instanceof Date) {
    return isNaN(value.getTime()) ? '' : value.toISOString();
  }
  var s = String(value);
  if (s.length > 1 && s.charAt(0) === "'" && /^[=+\-@\t\r]/.test(s.charAt(1))) {
    return s.substring(1);
  }
  return s;
}

function _monthKeyFromIso_(value) {
  return _monthKeyFromValue_(
    value,
    SpreadsheetApp.getActiveSpreadsheet().getSpreadsheetTimeZone() || 'UTC'
  );
}

function _monthKeyFromValue_(value, tz) {
  if (value instanceof Date && !isNaN(value.getTime())) {
    return Utilities.formatDate(value, tz || 'UTC', 'yyyy-MM');
  }
  var s = _unsanitizeText_(value);
  var match = /^(\d{4}-\d{2})/.exec(s);
  if (match) return match[1];
  var ms = Date.parse(s);
  if (!isNaN(ms)) {
    return Utilities.formatDate(new Date(ms), tz || 'UTC', 'yyyy-MM');
  }
  return null;
}

function _parseMillis_(value) {
  if (!value) return 0;
  if (value instanceof Date) return isNaN(value.getTime()) ? 0 : value.getTime();
  var ms = Date.parse(_unsanitizeText_(value));
  return isNaN(ms) ? 0 : ms;
}

function _getCursor_(metaSheet) {
  var values = metaSheet.getRange(2, 1, Math.max(metaSheet.getLastRow() - 1, 1), 2).getValues();
  for (var i = 0; i < values.length; i++) {
    if (String(values[i][0]) === 'serverCursor') {
      var n = Number(values[i][1] || 0);
      return isFinite(n) ? n : 0;
    }
  }
  return 0;
}

function _setMeta_(metaSheet, key, value) {
  var lastRow = metaSheet.getLastRow();
  if (lastRow >= 2) {
    var values = metaSheet.getRange(2, 1, lastRow - 1, 2).getValues();
    for (var i = 0; i < values.length; i++) {
      if (String(values[i][0]) === key) {
        metaSheet.getRange(i + 2, 2).setValue(value);
        return;
      }
    }
  }
  metaSheet.appendRow([key, value]);
}

function _isAuthorized_(providedToken) {
  var expected = PropertiesService.getScriptProperties().getProperty('SYNC_TOKEN');
  if (!expected || !providedToken) return false;
  return _constantTimeEquals_(String(expected), String(providedToken));
}

function _constantTimeEquals_(a, b) {
  if (a.length !== b.length) return false;
  var diff = 0;
  for (var i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

function _jsonResponse_(obj) {
  return ContentService.createTextOutput(JSON.stringify(obj))
    .setMimeType(ContentService.MimeType.JSON);
}
