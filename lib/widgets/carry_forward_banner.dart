import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

class CarryForwardBanner extends StatefulWidget {
  const CarryForwardBanner({
    super.key,
    required this.store,
  });

  final TaskStore store;

  @override
  State<CarryForwardBanner> createState() => _CarryForwardBannerState();
}

class _CarryForwardBannerState extends State<CarryForwardBanner> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final yesterdayTasks = widget.store.yesterdayUnfinishedTasks;
    final allOverdue = widget.store.allOverdueTasks;

    if (allOverdue.isEmpty) return const SizedBox.shrink();

    final countYesterday = yesterdayTasks.length;
    final olderCount = allOverdue.length - countYesterday;

    final String headline;
    if (countYesterday > 0) {
      final noun = countYesterday == 1 ? 'task' : 'tasks';
      headline = 'You have $countYesterday unfinished $noun from yesterday.';
    } else {
      final noun = olderCount == 1 ? 'task' : 'tasks';
      headline = 'You have $olderCount overdue $noun from earlier.';
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.warningSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.warningBorder),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (countYesterday > 0 && olderCount > 0) ...[
                      const SizedBox(height: 2),
                      Text(
                        'Plus $olderCount older overdue ${olderCount == 1 ? 'task' : 'tasks'}.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                child: Text(_expanded ? 'Hide' : 'Review'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _ActionChipButton(
                label: 'Keep for today',
                isPrimary: true,
                onPressed: () async {
                  for (final t in allOverdue) {
                    await widget.store.keepForToday(t.id);
                  }
                },
              ),
              _ActionChipButton(
                label: 'Reschedule',
                onPressed: () => _rescheduleList(context, allOverdue),
              ),
              _ActionChipButton(
                label: 'Mark completed',
                onPressed: () async {
                  for (final t in allOverdue) {
                    await widget.store.markCompleted(t.id);
                  }
                },
              ),
            ],
          ),
          if (_expanded) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.warningBorder),
            const SizedBox(height: 8),
            ...allOverdue.map((task) {
              final origFmt = DateFormat('MMM d').format(task.originalDueDate);
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Due $origFmt · ${task.category.label}',
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Keep for today',
                      icon: const Icon(Icons.today_outlined, size: 19),
                      onPressed: () => widget.store.keepForToday(task.id),
                    ),
                    IconButton(
                      tooltip: 'Reschedule',
                      icon: const Icon(Icons.event_outlined, size: 19),
                      onPressed: () => _rescheduleList(context, [task]),
                    ),
                    IconButton(
                      tooltip: 'Mark completed',
                      icon: const Icon(Icons.check_circle_outline, size: 19),
                      onPressed: () => widget.store.markCompleted(task.id),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  Future<void> _rescheduleList(
    BuildContext context,
    List<TodoTask> tasks,
  ) async {
    final now = widget.store.now;
    final picked = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: dateOnly(now),
      lastDate: now.add(const Duration(days: 365 * 2)),
    );
    if (picked == null) return;
    for (final t in tasks) {
      await widget.store.rescheduleTask(t.id, picked);
    }
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor: isPrimary ? AppColors.surface : Colors.transparent,
        foregroundColor: isPrimary ? AppColors.primary : AppColors.textPrimary,
        side: BorderSide(
          color: isPrimary ? AppColors.primaryBorder : AppColors.warningBorder,
        ),
        minimumSize: const Size(44, 38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}
