import '../models/task.dart';

/// Structured task fields extracted from a spoken transcript.
class ParsedVoiceTask {
  const ParsedVoiceTask({
    required this.title,
    required this.dueDate,
    required this.priority,
    required this.category,
    required this.reminder,
    required this.recurrence,
    required this.hasExplicitDate,
    required this.hasExplicitTime,
  });

  final String title;
  final DateTime dueDate;
  final TaskPriority priority;
  final TaskCategory category;
  final TaskReminder reminder;
  final TaskRecurrence recurrence;
  final bool hasExplicitDate;
  final bool hasExplicitTime;
}

/// Pure Dart natural-language parser for voice-created tasks.
///
/// Accepts an injectable [now] clock so every relative phrase (today,
/// tomorrow, next Friday, in 2 hours, bare times, month/year rollovers) is
/// deterministic and unit-testable.
class VoiceTaskParser {
  VoiceTaskParser._();

  static const Map<String, int> _months = {
    'jan': 1,
    'january': 1,
    'feb': 2,
    'february': 2,
    'mar': 3,
    'march': 3,
    'apr': 4,
    'april': 4,
    'may': 5,
    'jun': 6,
    'june': 6,
    'jul': 7,
    'july': 7,
    'aug': 8,
    'august': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'oct': 10,
    'october': 10,
    'nov': 11,
    'november': 11,
    'dec': 12,
    'december': 12,
  };

  static const Map<String, int> _weekdays = {
    'mon': DateTime.monday,
    'monday': DateTime.monday,
    'tue': DateTime.tuesday,
    'tues': DateTime.tuesday,
    'tuesday': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'wednesday': DateTime.wednesday,
    'thu': DateTime.thursday,
    'thur': DateTime.thursday,
    'thurs': DateTime.thursday,
    'thursday': DateTime.thursday,
    'fri': DateTime.friday,
    'friday': DateTime.friday,
    'sat': DateTime.saturday,
    'saturday': DateTime.saturday,
    'sun': DateTime.sunday,
    'sunday': DateTime.sunday,
  };

  static const Map<String, int> _numberWords = {
    'a': 1,
    'an': 1,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'fifteen': 15,
    'twenty': 20,
    'thirty': 30,
  };

  static ParsedVoiceTask parse(
    String input, {
    required DateTime now,
    TaskPriority defaultPriority = TaskPriority.medium,
    TaskCategory defaultCategory = TaskCategory.personal,
    TaskReminder defaultReminder = TaskReminder.none,
  }) {
    final original = input.trim();
    if (original.isEmpty) {
      final fallback = _defaultDateTime(now);
      return ParsedVoiceTask(
        title: '',
        dueDate: fallback,
        priority: defaultPriority,
        category: defaultCategory,
        reminder: defaultReminder,
        recurrence: TaskRecurrence.none,
        hasExplicitDate: false,
        hasExplicitTime: false,
      );
    }

    var working = original;
    var priority = defaultPriority;
    var category = defaultCategory;
    var reminder = defaultReminder;
    var recurrence = TaskRecurrence.none;

    DateTime? explicitDate;
    int? explicitHour;
    int? explicitMinute;
    bool relativeTimeUsed = false;

    String removeMatch(String source, RegExpMatch match) {
      return '${source.substring(0, match.start)} ${source.substring(match.end)}';
    }

    // 1. Recurrence phrases (check multi-word "every ..." before single-word
    //    adjectives so "weekly report ... every week" strips "every week" and
    //    preserves "weekly report").
    final recPatterns = <(RegExp, TaskRecurrence)>[
      (RegExp(r'\bevery\s+day\b', caseSensitive: false), TaskRecurrence.daily),
      (RegExp(r'\bevery\s+week\b', caseSensitive: false), TaskRecurrence.weekly),
      (RegExp(r'\bevery\s+month\b', caseSensitive: false), TaskRecurrence.monthly),
      (RegExp(r'\bdaily\b', caseSensitive: false), TaskRecurrence.daily),
      (RegExp(r'\bweekly\b', caseSensitive: false), TaskRecurrence.weekly),
      (RegExp(r'\bmonthly\b', caseSensitive: false), TaskRecurrence.monthly),
    ];
    for (final (pattern, value) in recPatterns) {
      final match = pattern.firstMatch(working);
      if (match != null) {
        recurrence = value;
        working = removeMatch(working, match);
        break;
      }
    }
    if (recurrence == TaskRecurrence.none) {
      final everyWeekday = RegExp(
        r'\bevery\s+(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun)\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (everyWeekday != null) {
        recurrence = TaskRecurrence.weekly;
        final wd = _weekdays[everyWeekday.group(1)!.toLowerCase()];
        if (wd != null) {
          explicitDate = _nextWeekday(now, wd, forceNextWeek: false);
        }
        working = removeMatch(working, everyWeekday);
      }
    }

    // 2. Reminder phrases.
    final reminderLeadPatterns = <(RegExp, TaskReminder)>[
      (
        RegExp(
          r'\b(?:remind\s+me\s+(?:to\s+)?|reminder\s+)?(?:1\s*hour|one\s+hour|an\s+hour|60\s*(?:minutes|minute|mins|min))\s+before\b',
          caseSensitive: false,
        ),
        TaskReminder.oneHourBefore,
      ),
      (
        RegExp(
          r'\b(?:remind\s+me\s+(?:to\s+)?|reminder\s+)?(?:30\s*(?:minutes|minute|mins|min)|half\s+(?:an\s+)?hour)\s+before\b',
          caseSensitive: false,
        ),
        TaskReminder.thirtyMinBefore,
      ),
      (
        RegExp(
          r'\b(?:remind\s+me\s+(?:to\s+)?|reminder\s+)?(?:10\s*(?:minutes|minute|mins|min)|ten\s+(?:minutes|mins))\s+before\b',
          caseSensitive: false,
        ),
        TaskReminder.tenMinBefore,
      ),
      (
        RegExp(
          r'\b(?:with\s+(?:a\s+)?)?reminder\s+(?:at\s+(?:the\s+)?time|on\s+time)\b|\bat\s+(?:the\s+)?time\s+of\s+(?:the\s+)?task\b',
          caseSensitive: false,
        ),
        TaskReminder.atTime,
      ),
    ];
    for (final (pattern, value) in reminderLeadPatterns) {
      final match = pattern.firstMatch(working);
      if (match != null) {
        reminder = value;
        working = removeMatch(working, match);
        break;
      }
    }

    final remindMeMatch = RegExp(
      r'\bremind\s+me\s+(?:to\s+)?|\bwith\s+(?:a\s+)?reminder\b',
      caseSensitive: false,
    ).firstMatch(working);
    if (remindMeMatch != null) {
      if (reminder == TaskReminder.none) {
        reminder = TaskReminder.atTime;
      }
      working = removeMatch(working, remindMeMatch);
    }

    // 3. Priority phrases.
    final priorityPatterns = <(RegExp, TaskPriority)>[
      (
        RegExp(
          r'\b(?:high\s+priority|priority\s*[:\-]?\s*high|urgent|critical|asap)\b',
          caseSensitive: false,
        ),
        TaskPriority.high,
      ),
      (
        RegExp(
          r'\b(?:medium\s+priority|normal\s+priority|priority\s*[:\-]?\s*medium)\b',
          caseSensitive: false,
        ),
        TaskPriority.medium,
      ),
      (
        RegExp(
          r'\b(?:low\s+priority|priority\s*[:\-]?\s*low)\b',
          caseSensitive: false,
        ),
        TaskPriority.low,
      ),
    ];
    for (final (pattern, value) in priorityPatterns) {
      final match = pattern.firstMatch(working);
      if (match != null) {
        priority = value;
        working = removeMatch(working, match);
        break;
      }
    }

    // 4. Category phrases.
    final businessMatch = RegExp(
      r'\b(?:category\s*[:\-]?\s*)?(?:business|work)\b',
      caseSensitive: false,
    ).firstMatch(working);
    if (businessMatch != null) {
      category = TaskCategory.business;
      working = removeMatch(working, businessMatch);
    } else {
      final personalMatch = RegExp(
        r'\b(?:category\s*[:\-]?\s*)?personal\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (personalMatch != null) {
        category = TaskCategory.personal;
        working = removeMatch(working, personalMatch);
      }
    }

    // 5. Relative duration ("in 2 hours", "in 30 minutes", "in an hour").
    final relMatch = RegExp(
      r'\bin\s+(?:(half\s+(?:an\s+)?hour)|(\d+|a|an|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|fifteen|twenty|thirty)\s*(hours|hour|hrs|hr|minutes|minute|mins|min))\b',
      caseSensitive: false,
    ).firstMatch(working);
    if (relMatch != null) {
      final halfHour = relMatch.group(1);
      Duration delta;
      if (halfHour != null) {
        delta = const Duration(minutes: 30);
      } else {
        final rawCount = relMatch.group(2)!.toLowerCase();
        final count = int.tryParse(rawCount) ?? _numberWords[rawCount] ?? 1;
        final unit = relMatch.group(3)!.toLowerCase();
        delta = unit.startsWith('h')
            ? Duration(hours: count)
            : Duration(minutes: count);
      }
      final target = now.add(delta);
      explicitDate = dateOnly(target);
      explicitHour = target.hour;
      explicitMinute = target.minute;
      relativeTimeUsed = true;
      working = removeMatch(working, relMatch);
    }

    // 6. Explicit date phrases (skip if relative duration already resolved it).
    if (explicitDate == null) {
      final dayAfterMatch = RegExp(
        r'\bday\s+after\s+tomorrow\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (dayAfterMatch != null) {
        explicitDate = dateOnly(now).add(const Duration(days: 2));
        working = removeMatch(working, dayAfterMatch);
      }
    }

    if (explicitDate == null) {
      final tomorrowMatch = RegExp(
        r'\btomorrow\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (tomorrowMatch != null) {
        explicitDate = dateOnly(now).add(const Duration(days: 1));
        working = removeMatch(working, tomorrowMatch);
      }
    }

    if (explicitDate == null) {
      final tonightMatch = RegExp(
        r'\btonight\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (tonightMatch != null) {
        explicitDate = dateOnly(now);
        explicitHour ??= 20;
        explicitMinute ??= 0;
        working = removeMatch(working, tonightMatch);
      }
    }

    if (explicitDate == null) {
      final todayMatch = RegExp(
        r'\btoday\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (todayMatch != null) {
        explicitDate = dateOnly(now);
        working = removeMatch(working, todayMatch);
      }
    }

    // Explicit day + month ("25 December", "25th dec 2027")
    if (explicitDate == null) {
      final dmMatch = RegExp(
        r'\b(?:on\s+)?(\d{1,2})(?:st|nd|rd|th)?\s+(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)(?:\s+(\d{4}))?\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (dmMatch != null) {
        final day = int.parse(dmMatch.group(1)!);
        final month = _months[dmMatch.group(2)!.toLowerCase()]!;
        final yearGroup = dmMatch.group(3);
        final year = yearGroup != null ? int.parse(yearGroup) : null;
        final resolved = _resolveMonthDay(now, month, day, year: year);
        if (resolved != null) {
          explicitDate = resolved;
          working = removeMatch(working, dmMatch);
        }
      }
    }

    // Explicit month + day ("December 25", "Dec 25th, 2027")
    if (explicitDate == null) {
      final mdMatch = RegExp(
        r'\b(?:on\s+)?(january|jan|february|feb|march|mar|april|apr|may|june|jun|july|jul|august|aug|september|sept|sep|october|oct|november|nov|december|dec)\s+(\d{1,2})(?:st|nd|rd|th)?(?:,?\s+(\d{4}))?\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (mdMatch != null) {
        final month = _months[mdMatch.group(1)!.toLowerCase()]!;
        final day = int.parse(mdMatch.group(2)!);
        final yearGroup = mdMatch.group(3);
        final year = yearGroup != null ? int.parse(yearGroup) : null;
        final resolved = _resolveMonthDay(now, month, day, year: year);
        if (resolved != null) {
          explicitDate = resolved;
          working = removeMatch(working, mdMatch);
        }
      }
    }

    // Weekday ("next Friday", "this Monday", "on Tuesday")
    if (explicitDate == null) {
      final wdMatch = RegExp(
        r'\b(next|this|on)?\s*(monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun)\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (wdMatch != null) {
        final qualifier = wdMatch.group(1)?.toLowerCase();
        final wd = _weekdays[wdMatch.group(2)!.toLowerCase()]!;
        final forceNext = qualifier == 'next';
        explicitDate = _nextWeekday(now, wd, forceNextWeek: forceNext);
        working = removeMatch(working, wdMatch);
      }
    }

    // 7. Explicit time phrases (skip if relative duration already set time).
    if (!relativeTimeUsed) {
      // 12-hour format ("at 5 pm", "5:30pm", "at 9 am")
      final time12Match = RegExp(
        r'\b(?:at\s+)?(\d{1,2})(?::(\d{2}))?\s*(a\.?m\.?|p\.?m\.?)\b',
        caseSensitive: false,
      ).firstMatch(working);
      if (time12Match != null) {
        final rawHour = int.parse(time12Match.group(1)!);
        final rawMin = int.parse(time12Match.group(2) ?? '0');
        final isPm = time12Match.group(3)!.toLowerCase().startsWith('p');
        if (rawHour >= 1 && rawHour <= 12 && rawMin >= 0 && rawMin <= 59) {
          var h = rawHour % 12;
          if (isPm) h += 12;
          explicitHour = h;
          explicitMinute = rawMin;
          working = removeMatch(working, time12Match);
        }
      }

      // 24-hour format ("at 17:30", "17:30", "09:15")
      if (explicitHour == null) {
        final time24Match = RegExp(
          r'\b(?:at\s+)?([01]?\d|2[0-3]):([0-5]\d)\b',
          caseSensitive: false,
        ).firstMatch(working);
        if (time24Match != null) {
          explicitHour = int.parse(time24Match.group(1)!);
          explicitMinute = int.parse(time24Match.group(2)!);
          working = removeMatch(working, time24Match);
        }
      }

      // "noon" / "midday" / "midnight"
      if (explicitHour == null) {
        final namedMatch = RegExp(
          r'\b(?:at\s+)?(noon|midday|midnight)\b',
          caseSensitive: false,
        ).firstMatch(working);
        if (namedMatch != null) {
          final word = namedMatch.group(1)!.toLowerCase();
          explicitHour = word == 'midnight' ? 0 : 12;
          explicitMinute = 0;
          working = removeMatch(working, namedMatch);
        }
      }

      // Broad part-of-day hints if no clock time was given.
      if (explicitHour == null) {
        final partOfDay = <(RegExp, int)>[
          (RegExp(r'\b(?:in\s+the\s+)?morning\b', caseSensitive: false), 9),
          (RegExp(r'\b(?:in\s+the\s+)?afternoon\b', caseSensitive: false), 14),
          (RegExp(r'\b(?:in\s+the\s+)?evening\b', caseSensitive: false), 18),
        ];
        for (final (pattern, hour) in partOfDay) {
          final match = pattern.firstMatch(working);
          if (match != null) {
            explicitHour = hour;
            explicitMinute = 0;
            working = removeMatch(working, match);
            break;
          }
        }
      }
    }

    // 8. Resolve final dueDate cleanly.
    final hasDate = explicitDate != null;
    final hasTime = explicitHour != null;

    DateTime dueDate;
    if (hasDate && hasTime) {
      dueDate = DateTime(
        explicitDate.year,
        explicitDate.month,
        explicitDate.day,
        explicitHour,
        explicitMinute ?? 0,
      );
    } else if (!hasDate && hasTime) {
      final candidate = DateTime(
        now.year,
        now.month,
        now.day,
        explicitHour,
        explicitMinute ?? 0,
      );
      // A time without a date means the next time it occurs.
      dueDate = candidate.isAfter(now)
          ? candidate
          : candidate.add(const Duration(days: 1));
    } else if (hasDate && !hasTime) {
      if (isSameDay(explicitDate, now)) {
        dueDate = _defaultDateTime(now);
      } else {
        dueDate = DateTime(
          explicitDate.year,
          explicitDate.month,
          explicitDate.day,
          9,
          0,
        );
      }
    } else {
      dueDate = _defaultDateTime(now);
    }

    final cleanedTitle = _cleanTitle(working);

    return ParsedVoiceTask(
      title: cleanedTitle.isEmpty ? original : cleanedTitle,
      dueDate: dueDate,
      priority: priority,
      category: category,
      reminder: reminder,
      recurrence: recurrence,
      hasExplicitDate: hasDate,
      hasExplicitTime: hasTime,
    );
  }

  /// Default date/time matching the New Task sheet rule (between 11 pm and
  /// midnight, rolls over to tomorrow 00:00 so it is not in the past).
  static DateTime _defaultDateTime(DateTime now) {
    final base = dateOnly(now);
    final nextHour = now.hour + 1;
    final date = nextHour >= 24 ? base.add(const Duration(days: 1)) : base;
    return DateTime(date.year, date.month, date.day, nextHour % 24, 0);
  }

  /// Resolves a calendar month & day. Returns null when invalid (e.g. Feb 31)
  /// so unclear phrases remain in the task title.
  static DateTime? _resolveMonthDay(
    DateTime now,
    int month,
    int day, {
    int? year,
  }) {
    if (month < 1 || month > 12 || day < 1) return null;

    if (year != null) {
      final daysInMonth = DateTime(year, month + 1, 0).day;
      if (day > daysInMonth) return null;
      return DateTime(year, month, day);
    }

    final today = dateOnly(now);
    final currentYearDays = DateTime(now.year, month + 1, 0).day;
    if (day <= currentYearDays) {
      final thisYear = DateTime(now.year, month, day);
      if (!thisYear.isBefore(today)) return thisYear;
    }

    final nextYear = now.year + 1;
    final nextYearDays = DateTime(nextYear, month + 1, 0).day;
    if (day <= nextYearDays) {
      return DateTime(nextYear, month, day);
    }

    return null;
  }

  static DateTime _nextWeekday(
    DateTime now,
    int targetWeekday, {
    required bool forceNextWeek,
  }) {
    final today = dateOnly(now);
    var delta = (targetWeekday - today.weekday) % 7;
    if (delta == 0) {
      delta = 7;
    } else if (forceNextWeek && delta < 0) {
      delta += 7;
    }
    return today.add(Duration(days: delta));
  }

  static String _cleanTitle(String raw) {
    var s = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'\s+([,.;:!?])'), r'$1')
        .trim();

    // Remove stray leading/trailing connector words left behind by extraction.
    final leadingNoise = RegExp(
      r'^(?:[,.\-:;]+|(?:on|at|by|for|in|with|and|to)\b)\s*',
      caseSensitive: false,
    );
    final trailingNoise = RegExp(
      r'\s*(?:[,.\-:;]+|\b(?:on|at|by|for|in|with|and|to|as|a|the))$',
      caseSensitive: false,
    );

    String prev;
    do {
      prev = s;
      s = s.replaceFirst(leadingNoise, '').trim();
      s = s.replaceFirst(trailingNoise, '').trim();
    } while (s != prev && s.isNotEmpty);

    if (s.isEmpty) return '';
    return s[0].toUpperCase() + s.substring(1);
  }
}
