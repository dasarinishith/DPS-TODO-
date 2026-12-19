import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/task_row.dart';

enum CalendarViewMode {
  daily('Daily'),
  weekly('Weekly'),
  monthly('Monthly');

  const CalendarViewMode(this.label);
  final String label;
}

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({
    super.key,
    required this.store,
  });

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
          _focusedMonth = DateTime(_selectedDate.year, _selectedDate.month);
        case CalendarViewMode.weekly:
          _selectedDate = _selectedDate.add(Duration(days: delta * 7));
          _focusedMonth = DateTime(_selectedDate.year, _selectedDate.month);
        case CalendarViewMode.monthly:
          _focusedMonth = DateTime(
            _focusedMonth.year,
            _focusedMonth.month + delta,
          );
          _selectedDate = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final dayTasks = widget.store.tasksForDate(_selectedDate);
    final overdueTasks = dayTasks.where((t) => t.isOverdue(now)).toList();
    final pendingTasks =
        dayTasks.where((t) => !t.isCompleted && !t.isOverdue(now)).toList();
    final completedTasks = dayTasks.where((t) => t.isCompleted).toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
      children: [
        // Header + Add button
        Row(
          children: [
            Expanded(
              child: Text(
                'Calendar',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            TextButton(
              onPressed: _goToToday,
              child: const Text('Today'),
            ),
            const SizedBox(width: 4),
            FilledButton.icon(
              onPressed: () => showTaskEditor(
                context: context,
                store: widget.store,
                initialDate: _selectedDate,
              ),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Daily / Weekly / Monthly switcher
        SegmentedButton<CalendarViewMode>(
          segments: CalendarViewMode.values
              .map(
                (m) => ButtonSegment<CalendarViewMode>(
                  value: m,
                  label: Text(m.label),
                ),
              )
              .toList(),
          selected: {_mode},
          onSelectionChanged: (selection) {
            setState(() => _mode = selection.first);
          },
          showSelectedIcon: false,
        ),
        const SizedBox(height: 14),

        // Calendar Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              // Period navigation
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => _stepPeriod(-1),
                  ),
                  Expanded(
                    child: Text(
                      _periodTitle(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => _stepPeriod(1),
                  ),
                ],
              ),
              if (_mode == CalendarViewMode.monthly) ...[
                const SizedBox(height: 8),
                _buildMonthGrid(now),
              ] else if (_mode == CalendarViewMode.weekly) ...[
                const SizedBox(height: 8),
                _buildWeekStrip(now),
              ] else ...[
                const SizedBox(height: 6),
                Text(
                  '${dayTasks.length} ${dayTasks.length == 1 ? 'task' : 'tasks'} scheduled',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),

        // Selected Date Header
        Text(
          DateFormat('EEEE, MMMM d').format(_selectedDate),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 10),

        if (dayTasks.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Text(
                  'No tasks for this date.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => showTaskEditor(
                    context: context,
                    store: widget.store,
                    initialDate: _selectedDate,
                  ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Schedule a task'),
                ),
              ],
            ),
          )
        else ...[
          if (overdueTasks.isNotEmpty) ...[
            _StatusSectionHeader(
              label: 'Overdue (${overdueTasks.length})',
              color: AppColors.danger,
            ),
            const SizedBox(height: 8),
            _TaskListBox(
              tasks: overdueTasks,
              now: now,
              store: widget.store,
            ),
            const SizedBox(height: 16),
          ],
          if (pendingTasks.isNotEmpty) ...[
            _StatusSectionHeader(
              label: 'Pending (${pendingTasks.length})',
              color: AppColors.primary,
            ),
            const SizedBox(height: 8),
            _TaskListBox(
              tasks: pendingTasks,
              now: now,
              store: widget.store,
            ),
            const SizedBox(height: 16),
          ],
          if (completedTasks.isNotEmpty) ...[
            _StatusSectionHeader(
              label: 'Completed (${completedTasks.length})',
              color: AppColors.success,
            ),
            const SizedBox(height: 8),
            _TaskListBox(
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
        return '${DateFormat('MMM d').format(start)} – ${DateFormat('MMM d, yyyy').format(end)}';
      case CalendarViewMode.monthly:
        return DateFormat('MMMM yyyy').format(_focusedMonth);
    }
  }

  DateTime _startOfWeek(DateTime date) {
    final diff = date.weekday % 7; // Sunday = 0
    return dateOnly(date).subtract(Duration(days: diff));
  }

  Widget _buildWeekStrip(DateTime now) {
    final start = _startOfWeek(_selectedDate);
    final days = List.generate(7, (i) => start.add(Duration(days: i)));

    return Row(
      children: days.map((day) {
        return Expanded(
          child: _DayCell(
            date: day,
            isSelected: isSameDay(day, _selectedDate),
            isToday: isSameDay(day, now),
            taskCount: widget.store.taskCountForDate(day),
            pendingCount: widget.store.pendingCountForDate(day),
            showWeekday: true,
            onTap: () => setState(() => _selectedDate = day),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildMonthGrid(DateTime now) {
    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final leadingEmpty = firstOfMonth.weekday % 7;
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
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMuted,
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
            final date =
                DateTime(_focusedMonth.year, _focusedMonth.month, dayNum);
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
        ? AppColors.primary
        : (isToday ? AppColors.primarySoft : Colors.transparent);
    final textColor = isSelected
        ? Colors.white
        : (isToday ? AppColors.primary : AppColors.textPrimary);

    return Semantics(
      label:
          '${DateFormat('MMMM d').format(date)}, $taskCount ${taskCount == 1 ? 'task' : 'tasks'}',
      button: true,
      selected: isSelected,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (showWeekday) ...[
                Text(
                  DateFormat('E').format(date).substring(0, 2),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isSelected ? Colors.white70 : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
              ],
              Text(
                '${date.day}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight:
                      isSelected || isToday ? FontWeight.w700 : FontWeight.w500,
                  color: textColor,
                ),
              ),
              const SizedBox(height: 3),
              if (taskCount > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? Colors.white.withValues(alpha: 0.25)
                        : (pendingCount > 0
                            ? AppColors.primarySoft
                            : AppColors.surfaceSubtle),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$taskCount',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isSelected
                          ? Colors.white
                          : (pendingCount > 0
                              ? AppColors.primary
                              : AppColors.textMuted),
                    ),
                  ),
                )
              else
                const SizedBox(height: 15),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusSectionHeader extends StatelessWidget {
  const _StatusSectionHeader({
    required this.label,
    required this.color,
  });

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
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    );
  }
}

class _TaskListBox extends StatelessWidget {
  const _TaskListBox({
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
      borderRadius: BorderRadius.circular(12),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.border),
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
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}
