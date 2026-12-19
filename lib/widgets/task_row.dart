import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../theme/app_theme.dart';

class TaskRow extends StatelessWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.now,
    required this.onToggle,
    required this.onTap,
    this.showDate = false,
  });

  final TodoTask task;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final bool showDate;

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('h:mm a').format(task.dueDate);
    final dateStr = DateFormat('MMM d').format(task.dueDate);
    final isOverdue = task.isOverdue(now);

    return Material(
      color: AppColors.surface,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: const BoxDecoration(
            border: Border(
              bottom: BorderSide(color: AppColors.border, width: 1),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Touch-friendly 48x48 completion checkbox
              Semantics(
                label: task.isCompleted
                    ? 'Mark ${task.title} as incomplete'
                    : 'Mark ${task.title} as completed',
                button: true,
                checked: task.isCompleted,
                child: InkResponse(
                  onTap: onToggle,
                  radius: 24,
                  child: SizedBox(
                    width: 48,
                    height: 48,
                    child: Center(
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: BoxDecoration(
                          color: task.isCompleted
                              ? AppColors.primary
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: task.isCompleted
                                ? AppColors.primary
                                : AppColors.textMuted,
                            width: 1.6,
                          ),
                        ),
                        child: task.isCompleted
                            ? const Icon(
                                Icons.check,
                                size: 15,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Title & compact metadata
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                        color: task.isCompleted
                            ? AppColors.textMuted
                            : AppColors.textPrimary,
                        decoration: task.isCompleted
                            ? TextDecoration.lineThrough
                            : TextDecoration.none,
                        decorationColor: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Time (and optional date)
                        Text(
                          showDate ? '$dateStr · $timeStr' : timeStr,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                isOverdue ? FontWeight.w600 : FontWeight.w400,
                            color: isOverdue
                                ? AppColors.danger
                                : AppColors.textSecondary,
                          ),
                        ),
                        // Priority indicator
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: task.isCompleted
                                    ? AppColors.textMuted
                                    : task.priority.color,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              task.priority.label,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: task.isCompleted
                                    ? AppColors.textMuted
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        // Personal or Business label
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            task.category.label,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w500,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                        if (isOverdue)
                          const Text(
                            'Overdue',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.danger,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
