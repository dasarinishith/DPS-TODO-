import 'package:flutter/material.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/task_row.dart';

enum _TaskFilter {
  all('All'),
  today('Today'),
  upcoming('Upcoming'),
  overdue('Overdue'),
  personal('Personal'),
  business('Business');

  const _TaskFilter(this.label);
  final String label;
}

class TasksScreen extends StatefulWidget {
  const TasksScreen({
    super.key,
    required this.store,
  });

  final TaskStore store;

  @override
  State<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends State<TasksScreen> {
  _TaskFilter _filter = _TaskFilter.all;
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final today = dateOnly(now);

    final filtered = widget.store.tasks.where((task) {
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
        case _TaskFilter.personal:
          return task.category == TaskCategory.personal;
        case _TaskFilter.business:
          return task.category == TaskCategory.business;
      }
    }).toList();

    final pending = filtered.where((t) => !t.isCompleted).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final completed = filtered.where((t) => t.isCompleted).toList()
      ..sort((a, b) => b.dueDate.compareTo(a.dueDate));

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Tasks',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            FilledButton.icon(
              onPressed: () =>
                  showTaskEditor(context: context, store: widget.store),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Task'),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // Search
        TextField(
          decoration: const InputDecoration(
            hintText: 'Search tasks...',
            prefixIcon: Icon(Icons.search, size: 20),
          ),
          onChanged: (val) => setState(() => _query = val.trim()),
        ),
        const SizedBox(height: 12),

        // Filter chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: _TaskFilter.values.map((f) {
              final selected = f == _filter;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text(f.label),
                  selected: selected,
                  onSelected: (_) => setState(() => _filter = f),
                  selectedColor: AppColors.primarySoft,
                  backgroundColor: AppColors.surface,
                  side: BorderSide(
                    color: selected
                        ? AppColors.primaryBorder
                        : AppColors.border,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color:
                        selected ? AppColors.primary : AppColors.textSecondary,
                  ),
                  showCheckmark: false,
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 16),

        if (pending.isEmpty && completed.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              'No tasks match this filter.',
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ),

        if (pending.isNotEmpty) ...[
          Text(
            'To Do (${pending.length})',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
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
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],

        if (completed.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            'Completed (${completed.length})',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: completed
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
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
