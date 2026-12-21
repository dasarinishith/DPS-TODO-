import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import 'excel_io_stub.dart'
    if (dart.library.js_interop) 'excel_io_web.dart'
    if (dart.library.io) 'excel_io_mobile.dart';

// Top-level helpers callable by compute() — must be top-level, not closures.
Uint8List _encodeInIsolate(List<TodoTask> tasks) =>
    ExcelService.encodeTasksToBytes(tasks);

ExcelImportResult _parseInIsolate(({Uint8List bytes, DateTime now}) args) =>
    ExcelService.parseExcelBytes(args.bytes, args.now);

class ExcelSkippedRow {
  const ExcelSkippedRow({
    required this.rowNumber,
    required this.reason,
  });

  /// 1-based Excel row number.
  final int rowNumber;
  final String reason;
}

class ExcelImportResult {
  const ExcelImportResult({
    required this.tasks,
    this.skippedRows = const [],
  });

  final List<TodoTask> tasks;
  final List<ExcelSkippedRow> skippedRows;
}

class ExcelService {
  ExcelService._();

  static const String _sheetName = 'DPS TODO';

  /// Encodes [tasks] into `.xlsx` bytes, including a `Task ID` column so
  /// re-importing updates/skips existing tasks instead of duplicating them.
  static Uint8List encodeTasksToBytes(List<TodoTask> tasks) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet();
    if (defaultSheet != null && defaultSheet != _sheetName) {
      excel.rename(defaultSheet, _sheetName);
    }
    final sheet = excel[_sheetName];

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
      TextCellValue('Task ID'),
    ]);

    final dateFmt = DateFormat('yyyy-MM-dd');
    final timeFmt = DateFormat('HH:mm');

    for (final task in tasks) {
      sheet.appendRow([
        TextCellValue(task.title),
        TextCellValue(dateFmt.format(task.dueDate)),
        TextCellValue(timeFmt.format(task.dueDate)),
        TextCellValue(task.priority.label),
        TextCellValue(task.category.label),
        TextCellValue(task.isCompleted ? 'Completed' : 'Pending'),
        TextCellValue(task.description),
        TextCellValue(task.reminder.label),
        TextCellValue(task.recurrence.label),
        TextCellValue(dateFmt.format(task.originalDueDate)),
        TextCellValue(task.id),
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw Exception('Could not generate Excel file.');
    }
    return Uint8List.fromList(encoded);
  }

  static Future<String> exportTasks(List<TodoTask> tasks) async {
    // Encode on a background isolate — with 5,000 tasks this takes ~2 s on
    // the UI thread; offloading keeps the app responsive during export.
    final bytes = kIsWeb
        ? encodeTasksToBytes(tasks)
        : await compute(_encodeInIsolate, tasks);
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    return saveAndShareExcel(bytes, 'dps_todo_$stamp.xlsx');
  }

  static Future<ExcelImportResult?> importTasks(DateTime now) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (result == null || result.files.isEmpty) return null;

    final bytes = await result.files.first.xFile.readAsBytes();
    // Parse on a background isolate — large files can take seconds of
    // CPU-bound work (XML decode, cell iteration) on the UI thread.
    if (kIsWeb) {
      return parseExcelBytes(bytes, now);
    }
    return compute(_parseInIsolate, (bytes: bytes, now: now));
  }

  /// Parses `.xlsx` bytes into tasks and reports any skipped rows.
  /// Supports both newer exports with a `Task ID` column and older exports
  /// without it, as well as native Excel date/time cell values.
  static ExcelImportResult parseExcelBytes(Uint8List bytes, DateTime now) {
    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw Exception('The selected Excel file has no sheets.');
    }

    final sheet = excel.tables.values.first;
    final imported = <TodoTask>[];
    final skipped = <ExcelSkippedRow>[];

    if (sheet.rows.isEmpty) {
      return const ExcelImportResult(tasks: [], skippedRows: []);
    }

    // Detect header row and map column names to indices.
    final firstRow = sheet.rows.first;
    final headerMap = <String, int>{};
    var hasHeader = false;
    if (firstRow.isNotEmpty) {
      final firstCell = _cellText(firstRow, 0).trim().toLowerCase();
      if (firstCell == 'title') {
        hasHeader = true;
        for (var c = 0; c < firstRow.length; c++) {
          final label = _cellText(firstRow, c).trim().toLowerCase();
          if (label.isNotEmpty) {
            headerMap[label] = c;
          }
        }
      }
    }

    int colIndex(String headerName, int fallback) =>
        hasHeader ? (headerMap[headerName] ?? -1) : fallback;

    final titleIdx = colIndex('title', 0);
    final dateIdx = colIndex('due date', 1);
    final timeIdx = colIndex('time', 2);
    final priorityIdx = colIndex('priority', 3);
    final categoryIdx = colIndex('category', 4);
    final statusIdx = colIndex('status', 5);
    final descIdx = colIndex('description', 6);
    final reminderIdx = colIndex('reminder', 7);
    final repeatIdx = colIndex('repeat', 8);
    final origDateIdx = colIndex('original due date', 9);
    final idIdx = colIndex('task id', hasHeader ? -1 : 10);

    final startRow = hasHeader ? 1 : 0;

    for (var i = startRow; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (row.isEmpty) continue;

      final rowHasAnyValue = row.any(
        (cell) => cell?.value != null && cell!.value.toString().trim().isNotEmpty,
      );
      if (!rowHasAnyValue) continue;

      final title = _cellText(row, titleIdx).trim();
      if (title.isEmpty) {
        skipped.add(
          ExcelSkippedRow(rowNumber: i + 1, reason: 'Missing title'),
        );
        continue;
      }

      final dateCell = _cellAt(row, dateIdx);
      final timeCell = _cellAt(row, timeIdx);
      final origDateCell = _cellAt(row, origDateIdx);

      final parsedDate = _parseDateCell(dateCell);
      final rawDateText = _cellText(row, dateIdx).trim();
      if (rawDateText.isNotEmpty && parsedDate == null) {
        skipped.add(
          ExcelSkippedRow(
            rowNumber: i + 1,
            reason: 'Unreadable due date "$rawDateText"',
          ),
        );
        continue;
      }

      final parsedTime = _parseTimeCell(timeCell, dateCell);
      final hour = parsedTime?.hour ?? 9;
      final minute = parsedTime?.minute ?? 0;

      final baseDate = parsedDate ?? dateOnly(now);
      final dueDate = DateTime(
        baseDate.year,
        baseDate.month,
        baseDate.day,
        hour.clamp(0, 23),
        minute.clamp(0, 59),
      );

      DateTime origDate = dueDate;
      final rawOrigDateText = _cellText(row, origDateIdx).trim();
      if (rawOrigDateText.isNotEmpty) {
        final parsedOrig = _parseDateCell(origDateCell);
        if (parsedOrig != null) {
          origDate = DateTime(
            parsedOrig.year,
            parsedOrig.month,
            parsedOrig.day,
            hour.clamp(0, 23),
            minute.clamp(0, 59),
          );
        } else {
          skipped.add(
            ExcelSkippedRow(
              rowNumber: i + 1,
              reason: 'Unreadable original due date "$rawOrigDateText"',
            ),
          );
          continue;
        }
      }

      final priorityStr = _cellText(row, priorityIdx).trim();
      final categoryStr = _cellText(row, categoryIdx).trim();
      final statusStr = _cellText(row, statusIdx).trim();
      final description = _cellText(row, descIdx).trim();
      final reminderStr = _cellText(row, reminderIdx).trim();
      final repeatStr = _cellText(row, repeatIdx).trim();
      final existingId = _cellText(row, idIdx).trim();

      final isCompleted = statusStr.toLowerCase() == 'completed';
      final recurrence = _parseRecurrence(repeatStr);
      final dateLabel = DateFormat('MMM d, yyyy').format(dueDate);
      final id = existingId.isNotEmpty
          ? existingId
          : generateTaskId();

      imported.add(
        TodoTask(
          id: id,
          title: title,
          dueDate: dueDate,
          originalDueDate: origDate,
          priority: _parsePriority(priorityStr),
          category: _parseCategory(categoryStr),
          isCompleted: isCompleted,
          completedAt: isCompleted ? now : null,
          description: description,
          reminder: _parseReminder(reminderStr),
          recurrence: recurrence,
          recurrenceAnchorDay:
              recurrence == TaskRecurrence.monthly ? origDate.day : null,
          history: [
            TaskHistoryEntry(
              timestamp: now,
              action: 'Imported from Excel for $dateLabel',
            ),
          ],
        ),
      );
    }

    return ExcelImportResult(tasks: imported, skippedRows: skipped);
  }

  static Data? _cellAt(List<Data?> row, int index) {
    if (index < 0 || index >= row.length) return null;
    return row[index];
  }

  static String _cellText(List<Data?> row, int index) {
    final val = _cellAt(row, index)?.value;
    if (val == null) return '';
    return val.toString();
  }

  /// Parses an Excel date cell value (native date/datetime, numeric Excel
  /// serial date, or common text date formats). Returns null if unreadable.
  static DateTime? _parseDateCell(Data? cell) {
    final val = cell?.value;
    if (val == null) return null;

    if (val is DateCellValue) {
      return DateTime(val.year, val.month, val.day);
    }
    if (val is DateTimeCellValue) {
      return DateTime(val.year, val.month, val.day);
    }
    if (val is DoubleCellValue) {
      return _fromExcelSerialDate(val.value);
    }
    if (val is IntCellValue) {
      return _fromExcelSerialDate(val.value.toDouble());
    }

    final text = val.toString().trim();
    if (text.isEmpty) return null;

    final iso = DateTime.tryParse(text);
    if (iso != null) return dateOnly(iso);

    // Common numeric serial stored as text.
    final asNumber = double.tryParse(text);
    if (asNumber != null && asNumber >= 1) {
      return _fromExcelSerialDate(asNumber);
    }

    // Try common slash/dash formats: yyyy/MM/dd, dd/MM/yyyy, dd-MM-yyyy.
    final slashFormats = [
      DateFormat('yyyy/MM/dd'),
      DateFormat('dd/MM/yyyy'),
      DateFormat('dd-MM-yyyy'),
      DateFormat('MM/dd/yyyy'),
      DateFormat('MMM d, yyyy'),
    ];
    for (final fmt in slashFormats) {
      try {
        return dateOnly(fmt.parseStrict(text));
      } catch (_) {
        // Try next format.
      }
    }

    return null;
  }

  static DateTime? _fromExcelSerialDate(double serial) {
    if (serial < 1 || serial > 2958465) return null;
    final days = serial.floor();
    // Excel epoch is 1899-12-30 (accounting for the 1900 leap-year bug).
    return DateTime(1899, 12, 30).add(Duration(days: days));
  }

  /// Parses an Excel time cell value (native time/datetime, fractional day
  /// serial, or text such as `14:30` or `2:30 PM`).
  static ({int hour, int minute})? _parseTimeCell(
    Data? timeCell,
    Data? dateCell,
  ) {
    final val = timeCell?.value;
    if (val is TimeCellValue) {
      return (hour: val.hour, minute: val.minute);
    }
    if (val is DateTimeCellValue) {
      return (hour: val.hour, minute: val.minute);
    }
    if (val is DoubleCellValue) {
      return _fromExcelFraction(val.value);
    }

    if (val != null) {
      final text = val.toString().trim();
      if (text.isNotEmpty) {
        final match = RegExp(
          r'^(\d{1,2}):(\d{2})(?::\d{2})?\s*(am|pm)?$',
          caseSensitive: false,
        ).firstMatch(text);
        if (match != null) {
          var hour = int.parse(match.group(1)!);
          final minute = int.parse(match.group(2)!);
          final ampm = match.group(3)?.toLowerCase();
          if (ampm == 'pm' && hour < 12) hour += 12;
          if (ampm == 'am' && hour == 12) hour = 0;
          if (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59) {
            return (hour: hour, minute: minute);
          }
        }
        final asNumber = double.tryParse(text);
        if (asNumber != null && asNumber >= 0 && asNumber < 1) {
          return _fromExcelFraction(asNumber);
        }
      }
    }

    // Fall back to time embedded in a DateTimeCellValue or fractional serial
    // in the date column when the time column is blank.
    final dateVal = dateCell?.value;
    if (dateVal is DateTimeCellValue) {
      return (hour: dateVal.hour, minute: dateVal.minute);
    }
    if (dateVal is DoubleCellValue) {
      final frac = dateVal.value - dateVal.value.floor();
      if (frac > 0) return _fromExcelFraction(frac);
    }

    return null;
  }

  static ({int hour, int minute})? _fromExcelFraction(double value) {
    final frac = value - value.floor();
    if (frac < 0 || frac >= 1) return null;
    final totalMinutes = (frac * 24 * 60).round();
    final hour = (totalMinutes ~/ 60) % 24;
    final minute = totalMinutes % 60;
    return (hour: hour, minute: minute);
  }

  static TaskPriority _parsePriority(String raw) {
    switch (raw.toLowerCase()) {
      case 'high':
        return TaskPriority.high;
      case 'low':
        return TaskPriority.low;
      default:
        return TaskPriority.medium;
    }
  }

  static TaskCategory _parseCategory(String raw) {
    return raw.toLowerCase() == 'business'
        ? TaskCategory.business
        : TaskCategory.personal;
  }

  static TaskReminder _parseReminder(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('at time')) return TaskReminder.atTime;
    if (lower.contains('10')) return TaskReminder.tenMinBefore;
    if (lower.contains('30')) return TaskReminder.thirtyMinBefore;
    if (lower.contains('1 hour')) return TaskReminder.oneHourBefore;
    return TaskReminder.none;
  }

  static TaskRecurrence _parseRecurrence(String raw) {
    switch (raw.toLowerCase()) {
      case 'daily':
        return TaskRecurrence.daily;
      case 'weekly':
        return TaskRecurrence.weekly;
      case 'monthly':
        return TaskRecurrence.monthly;
      default:
        return TaskRecurrence.none;
    }
  }
}
