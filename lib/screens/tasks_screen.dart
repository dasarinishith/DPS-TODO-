import 'package:flutter/material.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/reschedule_sheet.dart';
import '../widgets/task_row.dart';

enum _TaskFilter {
  all('All'),
  today('Today'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  high('High priority'),
  personal('Personal'),
  business('Business');

  const _TaskFilter(this.label);
  final String label;
}

class TasksScreen extends StatefulWidget {
  const TasksScreen({super.key, required this.store});
  final TaskStore store;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _TaskFilter _filter = _TaskFilter.all;
  String _query = '';
  bool _showCompleted = false;

  List<TodoTask> _applyFilter(List<TodoTask> all, DateTime now) {
    final today = dateOnly(now);
    return all.where((task) {
      if (_query.isNotEmpty &&
          !task.title.toLowerCase().contains(_query.toLowerCase())) {
        return false;
      }
      switch (_filter) {
        case _TaskFilter.all:
          return true;
        case _TaskFilter.today:
          return task.isDueToday(now);
        case _TaskFilter.upcoming:
          return !task.isCompleted && dateOnly(task.dueDate).isAfter(today);
        case _TaskFilter.overdue:
          return task.isOverdue(now);
        case _TaskFilter.high:
          return task.priority == TaskPriority.high;
        case _TaskFilter.personal:
          return task.category == TaskCategory.personal;
        case _TaskFilter.business:
          return task.category == TaskCategory.business;
      }
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final filtered = _applyFilter(widget.store.tasks.toList(), now);

    final pending = filtered.where((t) => !t.isCompleted).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final completed = filtered.where((t) => t.isCompleted).toList()
      ..sort(
        (a, b) => (b.completedAt ?? b.dueDate)
            .compareTo(a.completedAt ?? a.dueDate),
      );

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.xl,
        AppTokens.xl,
        100,
      ),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tasks',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            // Show summary counts
            if (widget.store.overdueCount > 0)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: context.clrDangerSoft,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.clrDangerBorder),
                ),
                child: Text(
                  '${widget.store.overdueCount} overdue',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: context.clrDanger,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: AppTokens.md),

        // ── Search ──────────────────────────────────────────────────────
        TextField(
          decoration: InputDecoration(
            hintText: 'Search tasks…',
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 20,
              color: context.clrTextMuted,
            ),
            suffixIcon: _query.isNotEmpty
                ? IconButton(
                    icon: Icon(Icons.clear_rounded,
                        size: 18, color: context.clrTextMuted),
                    onPressed: () => setState(() => _query = ''),
                  )
                : null,
          ),
          onChanged: (val) => setState(() => _query = val.trim()),
        ),
        const SizedBox(height: AppTokens.md),

        // ── Filter chips ─────────────────────────────────────────────────
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _TaskFilter.values.map((f) {
              final selected = f == _filter;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: FilterChip(
                  label: Text(f.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _filter = f),
                  selectedColor: context.clrPrimarySoft,
                  backgroundColor: context.clrSurface,
                  side: BorderSide(
                    color: selected
                        ? context.clrPrimaryBorder
                        : context.clrBorder,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight:
                        selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? context.clrPrimary
                        : context.clrTextSecondary,
                  ),
                  showCheckmark: false,
                  shape: RoundedRectangleBorder(
                    borderRadius:
                        BorderRadius.circular(AppTokens.radiusSm),
                  ),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: AppTokens.lg),

        // ── Empty state ──────────────────────────────────────────────────
        if (pending.isEmpty && completed.isEmpty)
          _EmptyTasksState(
            filter: _filter,
            hasQuery: _query.isNotEmpty,
            onAdd: () =>
                showTaskEditor(context: context, store: widget.store),
          ),

        // ── Pending tasks ────────────────────────────────────────────────
        if (pending.isNotEmpty) ...[
          Row(
            children: [
              Text(
                'To Do',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: context.clrSurfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${pending.length}',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: context.clrTextSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.sm),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            child: Container(
              decoration: BoxDecoration(
                color: context.clrSurface,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                border: Border.all(color: context.clrBorder),
              ),
              child: Column(
                children: pending
                    .map(
                      (task) => TaskRow(
                        task: task,
                        now: now,
                        showDate: true,
                        onToggle: () => widget.store.toggleComplete(task.id),
                        onTap: () => showTaskEditor(
                          context: context,
                          store: widget.store,
                          existingTask: task,
                        ),
                        onReschedule: () => showRescheduleOptions(
                          context: context,
                          store: widget.store,
                          task: task,
                        ),
                        onDelete: () => widget.store.deleteTask(task.id),
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],

        // ── Completed tasks ──────────────────────────────────────────────
        if (completed.isNotEmpty) ...[
          const SizedBox(height: AppTokens.xxl),
          GestureDetector(
            onTap: () => setState(() => _showCompleted = !_showCompleted),
            behavior: HitTestBehavior.opaque,
            child: Row(
              children: [
                Text(
                  'Completed',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: context.clrTextSecondary,
                      ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: context.clrSurfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${completed.length}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: context.clrTextSecondary,
                    ),
                  ),
                ),
                const Spacer(),
                Icon(
                  _showCompleted
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  color: context.clrTextSecondary,
                  size: 20,
                ),
              ],
            ),
          ),
          if (_showCompleted) ...[
            const SizedBox(height: AppTokens.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              child: Container(
                decoration: BoxDecoration(
                  color: context.clrSurface,
                  borderRadius:
                      BorderRadius.circular(AppTokens.radiusLg),
                  border: Border.all(color: context.clrBorder),
                ),
                child: Column(
                  children: completed
                      .map(
                        (task) => TaskRow(
                          task: task,
                          now: now,
                          showDate: true,
                          onToggle: () =>
                              widget.store.toggleComplete(task.id),
                          onTap: () => showTaskEditor(
                            context: context,
                            store: widget.store,
                            existingTask: task,
                          ),
                          onReschedule: () => showRescheduleOptions(
                            context: context,
                            store: widget.store,
                            task: task,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _EmptyTasksState extends StatelessWidget {
  const _EmptyTasksState({
    required this.filter,
    required this.hasQuery,
    required this.onAdd,
  });

  final _TaskFilter filter;
  final bool hasQuery;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final String message;
    final IconData icon;

    if (hasQuery) {
      message = 'No tasks match your search.';
      icon = Icons.search_off_rounded;
    } else {
      switch (filter) {
        case _TaskFilter.today:
          message = 'No tasks scheduled for today.';
          icon = Icons.wb_sunny_outlined;
        case _TaskFilter.overdue:
          message = 'No overdue tasks. You\'re all caught up!';
          icon = Icons.check_circle_outline_rounded;
        case _TaskFilter.upcoming:
          message = 'No upcoming tasks scheduled.';
          icon = Icons.event_available_outlined;
        default:
          message = 'No tasks yet. Add one to get started.';
          icon = Icons.check_circle_outline_rounded;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: context.clrBorder),
      ),
      child: Column(
        children: [
          Icon(icon, size: 40, color: context.clrTextMuted),
          const SizedBox(height: 12),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          if (!hasQuery && filter == _TaskFilter.all) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add a task'),
            ),
          ],
        ],
      ),
    );
  }
}
