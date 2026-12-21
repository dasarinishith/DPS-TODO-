import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import 'excel_io_stub.dart'
    if (dart.library.js_interop) 'excel_io_web.dart'
    if (dart.library.io) 'excel_io_mobile.dart';

class ExcelService {
  ExcelService._();

  static const String _sheetName = 'DPS TODO';

  static Future<String> exportTasks(List<TodoTask> tasks) async {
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
      ]);
    }

    final encoded = excel.encode();
    if (encoded == null) {
      throw Exception('Could not generate Excel file.');
    }

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    return saveAndShareExcel(
      Uint8List.fromList(encoded),
      'dps_todo_$stamp.xlsx',
    );
  }

  static Future<List<TodoTask>?> importTasks(DateTime now) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
    );
    if (result == null || result.files.isEmpty) return null;

    final bytes = await result.files.first.xFile.readAsBytes();

    final excel = Excel.decodeBytes(bytes);
    if (excel.tables.isEmpty) {
      throw Exception('The selected Excel file has no sheets.');
    }

    final sheet = excel.tables.values.first;
    final imported = <TodoTask>[];

    for (var i = 0; i < sheet.rows.length; i++) {
      final row = sheet.rows[i];
      if (row.isEmpty) continue;

      final title = _cellText(row, 0).trim();
      if (title.isEmpty) continue;
      if (i == 0 && title.toLowerCase() == 'title') continue;

      final dateStr = _cellText(row, 1).trim();
      final timeStr = _cellText(row, 2).trim();
      final priorityStr = _cellText(row, 3).trim();
      final categoryStr = _cellText(row, 4).trim();
      final statusStr = _cellText(row, 5).trim();
      final description = _cellText(row, 6).trim();
      final reminderStr = _cellText(row, 7).trim();
      final repeatStr = _cellText(row, 8).trim();
      final origDateStr = _cellText(row, 9).trim();

      final dueDate = _parseDateTime(dateStr, timeStr, now);
      final origDate = origDateStr.isNotEmpty
          ? _parseDateTime(origDateStr, timeStr, dueDate)
          : dueDate;

      final isCompleted = statusStr.toLowerCase() == 'completed';
      final dateLabel = DateFormat('MMM d, yyyy').format(dueDate);

      imported.add(
        TodoTask(
          id: '${now.microsecondsSinceEpoch}_imp_$i',
          title: title,
          dueDate: dueDate,
          originalDueDate: origDate,
          priority: _parsePriority(priorityStr),
          category: _parseCategory(categoryStr),
          isCompleted: isCompleted,
          completedAt: isCompleted ? now : null,
          description: description,
          reminder: _parseReminder(reminderStr),
          recurrence: _parseRecurrence(repeatStr),
          history: [
            TaskHistoryEntry(
              timestamp: now,
              action: 'Imported from Excel for $dateLabel',
            ),
          ],
        ),
      );
    }

    return imported;
  }

  static String _cellText(List<Data?> row, int index) {
    if (index >= row.length) return '';
    final val = row[index]?.value;
    if (val == null) return '';
    return val.toString();
  }

  static DateTime _parseDateTime(
    String dateStr,
    String timeStr,
    DateTime fallback,
  ) {
    DateTime base = dateOnly(fallback);
    if (dateStr.isNotEmpty) {
      final parsed = DateTime.tryParse(dateStr);
      if (parsed != null) {
        base = dateOnly(parsed);
      }
    }

    var hour = 9;
    var minute = 0;
    if (timeStr.isNotEmpty) {
      final parts = timeStr.split(':');
      if (parts.length >= 2) {
        hour = int.tryParse(parts[0].trim()) ?? 9;
        minute = int.tryParse(parts[1].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0;
        if (timeStr.toLowerCase().contains('pm') && hour < 12) hour += 12;
        if (timeStr.toLowerCase().contains('am') && hour == 12) hour = 0;
      }
    }

    return DateTime(
      base.year,
      base.month,
      base.day,
      hour.clamp(0, 23),
      minute.clamp(0, 59),
    );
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
