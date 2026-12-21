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

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.xl,
        AppTokens.xl,
        100,
      ),
      children: [
        // ── Header ───────────────────────────────────────────────────────
        Row(
          children: [
            Expanded(
              child: Text(
                'Calendar',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            TextButton.icon(
              onPressed: _goToToday,
              icon: const Icon(Icons.today_rounded, size: 16),
              label: const Text('Today'),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.md),

        // ── View switcher ─────────────────────────────────────────────────
        Container(
          decoration: BoxDecoration(
            color: context.clrSurfaceSubtle,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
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
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    decoration: BoxDecoration(
                      color: selected
                          ? context.clrSurface
                          : Colors.transparent,
                      borderRadius:
                          BorderRadius.circular(AppTokens.radiusSm),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color:
                                    Colors.black.withValues(alpha: 0.08),
                                blurRadius: 4,
                                offset: const Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Text(
                      m.label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: selected
                            ? context.clrPrimary
                            : context.clrTextSecondary,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppTokens.md),

        // ── Calendar card ─────────────────────────────────────────────────
        Container(
          padding: const EdgeInsets.all(AppTokens.md),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Column(
            children: [
              _PeriodNav(
                title: _periodTitle(),
                onPrev: () => _stepPeriod(-1),
                onNext: () => _stepPeriod(1),
              ),
              if (_mode == CalendarViewMode.monthly) ...[
                const SizedBox(height: 8),
                _buildMonthGrid(now),
              ] else if (_mode == CalendarViewMode.weekly) ...[
                const SizedBox(height: 8),
                _buildWeekStrip(now),
              ] else ...[
                const SizedBox(height: 8),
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
                    fontWeight: FontWeight.w500,
                    color: context.clrPrimary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Selected date header ──────────────────────────────────────────
        Row(
          children: [
            Expanded(
              child: Text(
                DateFormat('EEEE, MMMM d').format(_selectedDate),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            FilledButton.icon(
              onPressed: () => showTaskEditor(
                context: context,
                store: widget.store,
                initialDate: _selectedDate,
              ),
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(44, 36),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.sm),

        // ── Task list ─────────────────────────────────────────────────────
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
    final totalCells =
        ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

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
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: context.clrTextMuted,
                        ),
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 4),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: totalCells,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 7,
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            childAspectRatio: 0.95,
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
          icon: const Icon(Icons.chevron_left_rounded),
          onPressed: onPrev,
          visualDensity: VisualDensity.compact,
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: context.clrTextPrimary,
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next',
          icon: const Icon(Icons.chevron_right_rounded),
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
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        child: AnimatedContainer(
          duration: AppTokens.fast,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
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
                  fontSize: 13,
                  fontWeight: isSelected || isToday
                      ? FontWeight.w700
                      : FontWeight.w500,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 2),
              if (taskCount > 0)
                Container(
                  width: 5,
                  height: 5,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.7)
                        : (pendingCount > 0
                            ? context.clrPrimary
                            : context.clrSuccess),
                    shape: BoxShape.circle,
                  ),
                )
              else
                const SizedBox(height: 5),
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      child: Container(
        decoration: BoxDecoration(
          color: context.clrSurface,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          border: Border.all(color: context.clrBorder),
        ),
        child: Column(
          children: tasks
              .map(
                (task) => TaskRow(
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
      padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: context.clrBorder),
      ),
      child: Column(
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 36,
            color: context.clrTextMuted,
          ),
          const SizedBox(height: 10),
          Text(
            'No tasks for this day.',
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Schedule a task'),
          ),
        ],
      ),
    );
  }
}
