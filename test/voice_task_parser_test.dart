import 'package:dps_todo/models/task.dart';
import 'package:dps_todo/services/voice_task_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // Monday, December 21, 2026 at 10:15 AM
  final fixedNow = DateTime(2026, 12, 21, 10, 15);

  group('VoiceTaskParser date & time extraction', () {
    test('extracts today and at 5 pm', () {
      final parsed = VoiceTaskParser.parse(
        'Buy groceries today at 5 pm',
        now: fixedNow,
      );
      expect(parsed.title, 'Buy groceries');
      expect(parsed.dueDate, DateTime(2026, 12, 21, 17, 0));
      expect(parsed.hasExplicitDate, isTrue);
      expect(parsed.hasExplicitTime, isTrue);
    });

    test('extracts tomorrow and 24-hour time 17:30', () {
      final parsed = VoiceTaskParser.parse(
        'Team sync tomorrow at 17:30',
        now: fixedNow,
      );
      expect(parsed.title, 'Team sync');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 17, 30));
    });

    test('extracts next Friday', () {
      final parsed = VoiceTaskParser.parse(
        'Send invoice next Friday',
        now: fixedNow, // Monday Dec 21
      );
      expect(parsed.title, 'Send invoice');
      expect(parsed.dueDate, DateTime(2026, 12, 25, 9, 0));
      expect(parsed.hasExplicitDate, isTrue);
      expect(parsed.hasExplicitTime, isFalse);
    });

    test('extracts 25 December in current year', () {
      final parsed = VoiceTaskParser.parse(
        'Family dinner 25 December at 7:30 pm',
        now: fixedNow,
      );
      expect(parsed.title, 'Family dinner');
      expect(parsed.dueDate, DateTime(2026, 12, 25, 19, 30));
    });

    test('year-end rollover for past month/day without year', () {
      final parsed = VoiceTaskParser.parse(
        'Renew insurance 5 January',
        now: DateTime(2026, 12, 21, 10, 0),
      );
      expect(parsed.title, 'Renew insurance');
      expect(parsed.dueDate, DateTime(2027, 1, 5, 9, 0));
    });

    test('year-end rollover at 11:30 pm on Dec 31 with no date or time', () {
      final newYearsEve = DateTime(2026, 12, 31, 23, 30);
      final parsed = VoiceTaskParser.parse(
        'Prepare checklist',
        now: newYearsEve,
      );
      expect(parsed.title, 'Prepare checklist');
      expect(parsed.dueDate, DateTime(2027, 1, 1, 0, 0));
      expect(parsed.hasExplicitDate, isFalse);
      expect(parsed.hasExplicitTime, isFalse);
    });

    test('month-end rollover for tomorrow on Jan 31', () {
      final jan31 = DateTime(2027, 1, 31, 14, 0);
      final parsed = VoiceTaskParser.parse(
        'Pay rent tomorrow',
        now: jan31,
      );
      expect(parsed.title, 'Pay rent');
      expect(parsed.dueDate, DateTime(2027, 2, 1, 9, 0));
    });

    test('11 pm rollover for today with no time', () {
      final lateNight = DateTime(2026, 12, 21, 23, 20);
      final parsed = VoiceTaskParser.parse(
        'Check emails today',
        now: lateNight,
      );
      expect(parsed.title, 'Check emails');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 0, 0));
    });

    test('11 pm rollover with no date or time', () {
      final lateNight = DateTime(2026, 12, 21, 23, 45);
      final parsed = VoiceTaskParser.parse(
        'Lock the door',
        now: lateNight,
      );
      expect(parsed.title, 'Lock the door');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 0, 0));
    });

    test('bare time already passed today advances to tomorrow', () {
      final parsed = VoiceTaskParser.parse(
        'Call dentist at 8 am',
        now: fixedNow, // 10:15 AM
      );
      expect(parsed.title, 'Call dentist');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 8, 0));
    });

    test('bare time still ahead today stays on today', () {
      final parsed = VoiceTaskParser.parse(
        'Pick up package at 3 pm',
        now: fixedNow, // 10:15 AM
      );
      expect(parsed.title, 'Pick up package');
      expect(parsed.dueDate, DateTime(2026, 12, 21, 15, 0));
    });

    test('extracts relative duration "in 2 hours"', () {
      final parsed = VoiceTaskParser.parse(
        'Check oven in 2 hours',
        now: fixedNow, // 10:15 AM
      );
      expect(parsed.title, 'Check oven');
      expect(parsed.dueDate, DateTime(2026, 12, 21, 12, 15));
      expect(parsed.hasExplicitDate, isTrue);
      expect(parsed.hasExplicitTime, isTrue);
    });

    test('invalid calendar date stays in title instead of shifting silently',
        () {
      final parsed = VoiceTaskParser.parse(
        'Review 31 February notes',
        now: fixedNow,
      );
      expect(parsed.title, contains('31 February'));
      expect(parsed.hasExplicitDate, isFalse);
    });
  });

  group('VoiceTaskParser metadata & defaults', () {
    test('extracts priority, category, reminder, and recurrence', () {
      final parsed = VoiceTaskParser.parse(
        'Remind me to submit weekly report tomorrow at 5 pm high priority business 10 minutes before every week',
        now: fixedNow,
      );
      expect(parsed.title, 'Submit weekly report');
      expect(parsed.dueDate, DateTime(2026, 12, 22, 17, 0));
      expect(parsed.priority, TaskPriority.high);
      expect(parsed.category, TaskCategory.business);
      expect(parsed.reminder, TaskReminder.tenMinBefore);
      expect(parsed.recurrence, TaskRecurrence.weekly);
    });

    test('standalone "remind me" sets reminder to atTime', () {
      final parsed = VoiceTaskParser.parse(
        'Remind me to water plants',
        now: fixedNow,
      );
      expect(parsed.title, 'Water plants');
      expect(parsed.reminder, TaskReminder.atTime);
    });

    test('phrase with no date, time, or metadata uses app defaults', () {
      final parsed = VoiceTaskParser.parse(
        'Organize desk drawer',
        now: fixedNow,
        defaultPriority: TaskPriority.low,
        defaultCategory: TaskCategory.business,
        defaultReminder: TaskReminder.thirtyMinBefore,
      );
      expect(parsed.title, 'Organize desk drawer');
      expect(parsed.dueDate, DateTime(2026, 12, 21, 11, 0));
      expect(parsed.priority, TaskPriority.low);
      expect(parsed.category, TaskCategory.business);
      expect(parsed.reminder, TaskReminder.thirtyMinBefore);
      expect(parsed.recurrence, TaskRecurrence.none);
      expect(parsed.hasExplicitDate, isFalse);
      expect(parsed.hasExplicitTime, isFalse);
    });
  });
}
