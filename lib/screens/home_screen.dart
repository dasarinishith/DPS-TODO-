import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/carry_forward_banner.dart';
import '../widgets/task_row.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.store,
  });

  final TaskStore store;

  String _greeting(DateTime now) {
    final hour = now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final now = store.now;
    final pendingToday = store.todayPendingTasks;
    final completedToday = store.todayCompletedTasks;
    final totalToday = pendingToday.length + completedToday.length;
    final progress = totalToday == 0 ? 0.0 : completedToday.length / totalToday;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
      children: [
        // Greeting, date & visible Add Task button
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _greeting(now),
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    DateFormat('EEEE, MMMM d').format(now),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            FilledButton.icon(
              onPressed: () => showTaskEditor(context: context, store: store),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Task'),
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Today's progress & simple completed/total indicator
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      "Today's Progress",
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${completedToday.length}/$totalToday completed',
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 7,
                  backgroundColor: AppColors.surfaceSubtle,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),

        // Overdue / Smart Carry Forward warning
        if (store.allOverdueTasks.isNotEmpty) ...[
          const SizedBox(height: 16),
          CarryForwardBanner(store: store),
        ],

        const SizedBox(height: 22),

        // Today's Tasks
        Text(
          'Today',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 10),
        if (pendingToday.isEmpty)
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
                  totalToday == 0
                      ? 'No tasks scheduled for today.'
                      : 'All tasks for today are completed.',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: () =>
                      showTaskEditor(context: context, store: store),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add a task'),
                ),
              ],
            ),
          )
        else
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: pendingToday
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
          ),

        // Completed section (kept visible when completed)
        if (store.showCompletedOnHome && completedToday.isNotEmpty) ...[
          const SizedBox(height: 22),
          Text(
            'Completed (${completedToday.length})',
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
                children: completedToday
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
          ),
        ],
      ],
    );
  }
}
