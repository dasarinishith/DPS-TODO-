import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/reschedule_sheet.dart';
import '../widgets/task_row.dart';

enum CalendarViewMode {
  monthly('Monthly'),
  weekly('Weekly'),
  daily('Daily');

  const CalendarViewMode(this.label);
  final String label;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key, required this.store});
  final TaskStore store;

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  CalendarViewMode _mode = CalendarViewMode.monthly;
  late DateTime _selectedDate;
  late DateTime _focusedMonth;

  @override
  void initState() {
    super.initState();
    final now = dateOnly(widget.store.now);
    _selectedDate = now;
    _focusedMonth = DateTime(now.year, now.month);
  }

  void _goToToday() {
    final today = dateOnly(widget.store.now);
    setState(() {
      _selectedDate = today;
      _focusedMonth = DateTime(today.year, today.month);
    });
  }

  void _stepPeriod(int delta) {
    setState(() {
      switch (_mode) {
        case CalendarViewMode.daily:
          _selectedDate = _selectedDate.add(Duration(days: delta));
          _focusedMonth =
              DateTime(_selectedDate.year, _selectedDate.month);
        case CalendarViewMode.weekly:
          _selectedDate = _selectedDate.add(Duration(days: delta * 7));
          _focusedMonth =
              DateTime(_selectedDate.year, _selectedDate.month);
        case CalendarViewMode.monthly:
          _focusedMonth = DateTime(
            _focusedMonth.year,
            _focusedMonth.month + delta,
          );
          _selectedDate =
              DateTime(_focusedMonth.year, _focusedMonth.month, 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final dayTasks = widget.store.tasksForDate(_selectedDate);
    final overdueTasks = dayTasks.where((t) => t.isOverdue(now)).toList();
    final pendingTasks = dayTasks
        .where((t) => !t.isCompleted && !t.isOverdue(now))
        .toList();
    final completedTasks = dayTasks.where((t) => t.isCompleted).toList();
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    return Stack(
      children: [
        // ── Subtle layered teal mountain waves (top-right) ───────────────
        Positioned(
          top: 0,
          right: 0,
          width: 240,
          height: 112,
          child: IgnorePointer(
            child: CustomPaint(
              painter: _CalendarWavesPainter(isDark: context.isDark),
            ),
          ),
        ),

        SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.xl,
              AppTokens.sm,
              AppTokens.xl,
              116,
            ),
            children: [
              // ── Brand row (mobile; desktop shows it in sidebar) ────────
              if (!isDesktop)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 18),
                  child: Row(
                    children: [
                      ClipOval(
                        child: Image.asset(
                          'assets/images/app_logo.jpg',
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'DPS TODO',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.3,
                              color: context.clrTextPrimary,
                            ),
                      ),
                    ],
                  ),
                )
              else
                const SizedBox(height: AppTokens.sm),

              // ── Header ─────────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Calendar',
                      style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontSize: 28,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.6,
                            color: context.clrTextPrimary,
                          ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _goToToday,
                    style: TextButton.styleFrom(
                      foregroundColor: context.clrPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    icon: const Icon(Icons.event_available_outlined, size: 20),
                    label: const Text('Today'),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.md),

              // ── View switcher (Monthly / Weekly / Daily) ───────────────
              Container(
                decoration: BoxDecoration(
                  color: context.clrSurfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: context.clrBorder),
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  children: CalendarViewMode.values.map((m) {
                    final selected = m == _mode;
                    return Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _mode = m),
                        child: AnimatedContainer(
                          duration: AppTokens.fast,
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                            color: selected
                                ? context.clrPrimary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: Text(
                            m.label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected
                                  ? Colors.white
                                  : context.clrTextSecondary,
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              const SizedBox(height: AppTokens.lg),

              // ── Calendar card ──────────────────────────────────────────
              Container(
                padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
                decoration: BoxDecoration(
                  color: context.clrSurface,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black
                          .withValues(alpha: context.isDark ? 0.25 : 0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _PeriodNav(
                      title: _periodTitle(),
                      onPrev: () => _stepPeriod(-1),
                      onNext: () => _stepPeriod(1),
                    ),
                    if (_mode == CalendarViewMode.monthly) ...[
                      const SizedBox(height: 10),
                      _buildMonthGrid(now),
                    ] else if (_mode == CalendarViewMode.weekly) ...[
                      const SizedBox(height: 10),
                      _buildWeekStrip(now),
                    ] else ...[
                      const SizedBox(height: 10),
                      Text(
                        DateFormat('EEEE, MMMM d').format(_selectedDate),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${dayTasks.length} '
                        '${dayTasks.length == 1 ? 'task' : 'tasks'} scheduled',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.clrPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.xxl),

              // ── Selected date header ───────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Text(
                      DateFormat('EEEE, MMMM d').format(_selectedDate),
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                            color: context.clrTextPrimary,
                          ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: () => showTaskEditor(
                      context: context,
                      store: widget.store,
                      initialDate: _selectedDate,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add'),
                    style: FilledButton.styleFrom(
                      backgroundColor: context.clrPrimary,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(44, 38),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      textStyle: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.md),

              // ── Task list ──────────────────────────────────────────────
              if (dayTasks.isEmpty)
                _EmptyDay(
                  date: _selectedDate,
                  onAdd: () => showTaskEditor(
                    context: context,
                    store: widget.store,
                    initialDate: _selectedDate,
                  ),
                )
              else ...[
                if (overdueTasks.isNotEmpty) ...[
                  _SectionLabel(
                    label: 'Overdue (${overdueTasks.length})',
                    color: context.clrDanger,
                  ),
                  const SizedBox(height: 8),
                  _TaskBox(tasks: overdueTasks, now: now, store: widget.store),
                  const SizedBox(height: 16),
                ],
                if (pendingTasks.isNotEmpty) ...[
                  _SectionLabel(
                    label: 'Scheduled (${pendingTasks.length})',
                    color: context.clrPrimary,
                  ),
                  const SizedBox(height: 8),
                  _TaskBox(tasks: pendingTasks, now: now, store: widget.store),
                  const SizedBox(height: 16),
                ],
                if (completedTasks.isNotEmpty) ...[
                  _SectionLabel(
                    label: 'Completed (${completedTasks.length})',
                    color: context.clrSuccess,
                  ),
                  const SizedBox(height: 8),
                  _TaskBox(
                    tasks: completedTasks,
                    now: now,
                    store: widget.store,
                  ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  String _periodTitle() {
    switch (_mode) {
      case CalendarViewMode.daily:
        return DateFormat('EEE, MMM d, yyyy').format(_selectedDate);
      case CalendarViewMode.weekly:
        final start = _startOfWeek(_selectedDate);
        final end = start.add(const Duration(days: 6));
        return '${DateFormat('MMM d').format(start)} – '
            '${DateFormat('MMM d, yyyy').format(end)}';
      case CalendarViewMode.monthly:
        return DateFormat('MMMM yyyy').format(_focusedMonth);
    }
  }

  DateTime _startOfWeek(DateTime date) {
    final diff = date.weekday % 7;
    return dateOnly(date).subtract(Duration(days: diff));
  }

  Widget _buildWeekStrip(DateTime now) {
    final start = _startOfWeek(_selectedDate);
    final days = List.generate(7, (i) => start.add(Duration(days: i)));
    return Row(
      children: days
          .map(
            (day) => Expanded(
              child: _DayCell(
                date: day,
                isSelected: isSameDay(day, _selectedDate),
                isToday: isSameDay(day, now),
                taskCount: widget.store.taskCountForDate(day),
                pendingCount: widget.store.pendingCountForDate(day),
                showWeekday: true,
                onTap: () => setState(() => _selectedDate = day),
              ),
            ),
          )
          .toList(),
    );
  }

  Widget _buildMonthGrid(DateTime now) {
    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final first = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingEmpty = first.weekday % 7;
    final daysInMonth =
        DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0).day;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    return Column(
      children: [
        Row(
          children: weekdays
              .map(
                (w) => Expanded(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        w,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: context.clrTextSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 6),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 6,
            crossAxisSpacing: 4,
            childAspectRatio: 0.96,
          ),
          itemBuilder: (context, index) {
            final dayNum = index - leadingEmpty + 1;
            if (dayNum < 1 || dayNum > daysInMonth) {
              return const SizedBox.shrink();
            }
            final date = DateTime(
              _focusedMonth.year,
              _focusedMonth.month,
              dayNum,
            );
            return _DayCell(
              date: date,
              isSelected: isSameDay(date, _selectedDate),
              isToday: isSameDay(date, now),
              taskCount: widget.store.taskCountForDate(date),
              pendingCount: widget.store.pendingCountForDate(date),
              onTap: () => setState(() => _selectedDate = date),
            );
          },
        ),
      ],
    );
  }
}

// ── Subtle teal mountain waves (no sun) ───────────────────────────────────

class _CalendarWavesPainter extends CustomPainter {
  const _CalendarWavesPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final back = Path()
      ..moveTo(0, h * 0.72)
      ..quadraticBezierTo(w * 0.32, h * 0.56, w * 0.54, h * 0.28)
      ..quadraticBezierTo(w * 0.76, h * 0.04, w, h * 0.24)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primaryLight.withValues(alpha: isDark ? 0.16 : 0.22),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, 0, w, h)),
    );

    final front = Path()
      ..moveTo(w * 0.14, h * 0.76)
      ..quadraticBezierTo(w * 0.48, h * 0.44, w * 0.72, h * 0.20)
      ..quadraticBezierTo(w * 0.88, h * 0.42, w, h * 0.38)
      ..lineTo(w, h)
      ..lineTo(w * 0.14, h)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primary.withValues(alpha: isDark ? 0.30 : 0.40),
            Colors.transparent,
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.18, w, h * 0.82)),
    );
  }

  @override
  bool shouldRepaint(covariant _CalendarWavesPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}

// ── Period navigation ─────────────────────────────────────────────────────

class _PeriodNav extends StatelessWidget {
  const _PeriodNav({
    required this.title,
    required this.onPrev,
    required this.onNext,
  });

  final String title;
  final VoidCallback onPrev;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous',
          icon: Icon(
            Icons.chevron_left_rounded,
            size: 26,
            color: context.clrTextPrimary,
          ),
          onPressed: onPrev,
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.3,
              color: context.clrTextPrimary,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next',
          icon: Icon(
            Icons.chevron_right_rounded,
            size: 26,
            color: context.clrTextPrimary,
          ),
          onPressed: onNext,
          visualDensity: VisualDensity.compact,
        ),
      ],
    );
  }
}

// ── Day cell ──────────────────────────────────────────────────────────────

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.isSelected,
    required this.isToday,
    required this.taskCount,
    required this.pendingCount,
    required this.onTap,
    this.showWeekday = false,
  });

  final DateTime date;
  final bool isSelected;
  final bool isToday;
  final int taskCount;
  final int pendingCount;
  final VoidCallback onTap;
  final bool showWeekday;

  @override
  Widget build(BuildContext context) {
    final bgColor = isSelected
        ? context.clrPrimary
        : (isToday ? context.clrPrimarySoft : Colors.transparent);
    final textColor = isSelected
        ? Colors.white
        : (isToday ? context.clrPrimary : context.clrTextPrimary);

    return Semantics(
      label:
          '${DateFormat('MMMM d').format(date)}, $taskCount ${taskCount == 1 ? 'task' : 'tasks'}',
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: AnimatedContainer(
          duration: AppTokens.fast,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (showWeekday) ...[
                Text(
                  DateFormat('E').format(date).substring(0, 2),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: isSelected
                        ? Colors.white70
                        : context.clrTextMuted,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: isSelected || isToday
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: textColor,
                ),
              ),
              if (taskCount > 0) ...[
                const SizedBox(height: 3),
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.8)
                        : (pendingCount > 0
                            ? context.clrPrimary
                            : context.clrSuccess),
                    shape: BoxShape.circle,
                  ),
                ),
              ] else
                const SizedBox(height: 4),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Section label ─────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ── Task box ──────────────────────────────────────────────────────────────

class _TaskBox extends StatelessWidget {
  const _TaskBox({
    required this.tasks,
    required this.now,
    required this.store,
  });

  final List<TodoTask> tasks;
  final DateTime now;
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color:
                Colors.black.withValues(alpha: context.isDark ? 0.25 : 0.05),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Column(
          children: tasks
              .map(
                (task) => TaskRow(
                  key: ValueKey(task.id),
                  task: task,
                  now: now,
                  onToggle: () => store.toggleComplete(task.id),
                  onTap: () => showTaskEditor(
                    context: context,
                    store: store,
                    existingTask: task,
                  ),
                  onReschedule: () => showRescheduleOptions(
                    context: context,
                    store: store,
                    task: task,
                  ),
                  onDelete: () => store.deleteTask(task.id),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

// ── Empty day state ───────────────────────────────────────────────────────

class _EmptyDay extends StatelessWidget {
  const _EmptyDay({required this.date, required this.onAdd});
  final DateTime date;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 26, horizontal: 20),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color:
                Colors.black.withValues(alpha: context.isDark ? 0.25 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          const _EmptyCalendarIllustration(),
          const SizedBox(height: 14),
          Text(
            'No tasks for this day.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: context.clrTextSecondary,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: onAdd,
            style: TextButton.styleFrom(
              foregroundColor: context.clrPrimary,
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
              ),
            ),
            icon: const Icon(Icons.add_rounded, size: 20),
            label: const Text('Schedule a task'),
          ),
        ],
      ),
    );
  }
}

// ── Minimal Fluent-style calendar illustration ────────────────────────────

class _EmptyCalendarIllustration extends StatelessWidget {
  const _EmptyCalendarIllustration();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 112,
      height: 82,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft warm amber side accent card
          Positioned(
            bottom: 8,
            child: Container(
              width: 102,
              height: 46,
              decoration: BoxDecoration(
                color: AppColors.warningSoft,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.warningBorder.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
          // Calendar body
          Positioned(
            top: 10,
            child: Container(
              width: 72,
              height: 66,
              decoration: BoxDecoration(
                color: context.clrSurface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: context.clrBorder),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Teal header bar
                  Container(
                    height: 18,
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [AppColors.primaryLight, AppColors.primary],
                      ),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(13),
                      ),
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: AppColors.primarySoft,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: AppColors.primaryBorder,
                            width: 1.2,
                          ),
                        ),
                        child: const Icon(
                          Icons.check_rounded,
                          size: 19,
                          color: AppColors.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Calendar binding rings
          const Positioned(
            top: 3,
            left: 34,
            child: _CalendarRing(),
          ),
          const Positioned(
            top: 3,
            right: 34,
            child: _CalendarRing(),
          ),
        ],
      ),
    );
  }
}

class _CalendarRing extends StatelessWidget {
  const _CalendarRing();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 7,
      height: 15,
      decoration: BoxDecoration(
        color: context.clrTextMuted.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }
}
