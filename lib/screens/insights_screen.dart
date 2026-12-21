import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key, required this.store});
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    final now = store.now;
    final tasks = store.tasks;
    final total = tasks.length;
    final completed = tasks.where((t) => t.isCompleted).length;
    final overdue = tasks.where((t) => t.isOverdue(now)).length;
    final pending = total - completed;
    final completionRate =
        total == 0 ? 0 : ((completed / total) * 100).round();

    final personalTotal =
        tasks.where((t) => t.category == TaskCategory.personal).length;
    final personalDone = tasks
        .where((t) => t.category == TaskCategory.personal && t.isCompleted)
        .length;

    final businessTotal =
        tasks.where((t) => t.category == TaskCategory.business).length;
    final businessDone = tasks
        .where((t) => t.category == TaskCategory.business && t.isCompleted)
        .length;

    final today = dateOnly(now);
    final last7Days = List.generate(
      7,
      (i) => today.subtract(Duration(days: 6 - i)),
    );

    // Completion counts for today specifically
    final todayTasks = store.tasksForDate(today);
    final todayCompleted = todayTasks.where((t) => t.isCompleted).length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.xl,
        AppTokens.xl,
        100,
      ),
      children: [
        Text(
          'Insights',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Your task productivity at a glance.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Today summary ────────────────────────────────────────────────
        const _SectionTitle('Today'),
        const SizedBox(height: AppTokens.sm),
        Container(
          padding: const EdgeInsets.all(AppTokens.lg),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Row(
            children: [
              _BigStat(
                value: '$todayCompleted',
                label: 'Done today',
                color: context.clrSuccess,
              ),
              _Divider(),
              _BigStat(
                value: '${todayTasks.length - todayCompleted}',
                label: 'Remaining',
                color: context.clrPrimary,
              ),
              _Divider(),
              _BigStat(
                value: todayTasks.isEmpty
                    ? '—'
                    : '${((todayCompleted / todayTasks.length) * 100).round()}%',
                label: 'Today\'s rate',
                color: context.clrTextPrimary,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Overall stats ────────────────────────────────────────────────
        const _SectionTitle('All-time'),
        const SizedBox(height: AppTokens.sm),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Row(
            children: [
              _BigStat(
                value: '$completionRate%',
                label: 'Completion',
                color: context.clrPrimary,
              ),
              _Divider(),
              _BigStat(
                value: '$completed',
                label: 'Completed',
                color: context.clrSuccess,
              ),
              _Divider(),
              _BigStat(
                value: '$pending',
                label: 'Pending',
                color: context.clrTextPrimary,
              ),
              _Divider(),
              _BigStat(
                value: '$overdue',
                label: 'Overdue',
                color: overdue > 0 ? context.clrDanger : context.clrTextPrimary,
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Category breakdown ───────────────────────────────────────────
        const _SectionTitle('By Category'),
        const SizedBox(height: AppTokens.sm),
        Container(
          padding: const EdgeInsets.all(AppTokens.lg),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Column(
            children: [
              _CategoryBar(
                label: 'Personal',
                done: personalDone,
                total: personalTotal,
                color: context.clrPrimary,
              ),
              const SizedBox(height: AppTokens.lg),
              _CategoryBar(
                label: 'Business',
                done: businessDone,
                total: businessTotal,
                color: const Color(0xFF8B5CF6),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Last 7 days ──────────────────────────────────────────────────
        const _SectionTitle('Last 7 Days'),
        const SizedBox(height: AppTokens.sm),
        Container(
          padding: const EdgeInsets.all(AppTokens.lg),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Column(
            children: last7Days.map((day) {
              final dayAll = store.tasksForDate(day);
              final dayDone = dayAll.where((t) => t.isCompleted).length;
              final isToday = isSameDay(day, today);
              final dayLabel = isToday
                  ? 'Today'
                  : DateFormat('EEE, MMM d').format(day);
              final ratio = dayAll.isEmpty ? 0.0 : dayDone / dayAll.length;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    SizedBox(
                      width: 100,
                      child: Text(
                        dayLabel,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isToday
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isToday
                              ? context.clrPrimary
                              : context.clrTextSecondary,
                        ),
                      ),
                    ),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: TweenAnimationBuilder<double>(
                          tween: Tween(begin: 0, end: ratio),
                          duration: AppTokens.slow,
                          curve: Curves.easeOut,
                          builder: (context, value, _) =>
                              LinearProgressIndicator(
                            value: value,
                            minHeight: 7,
                            backgroundColor: context.clrSurfaceSubtle,
                            color: ratio >= 1.0
                                ? context.clrSuccess
                                : context.clrPrimary,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AppTokens.md),
                    SizedBox(
                      width: 44,
                      child: Text(
                        dayAll.isEmpty ? '—' : '$dayDone/${dayAll.length}',
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: context.clrTextPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),

        // ── Empty state if no tasks ───────────────────────────────────────
        if (total == 0) ...[
          const SizedBox(height: AppTokens.xl),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
            decoration: BoxDecoration(
              color: context.clrSurface,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              border: Border.all(color: context.clrBorder),
            ),
            child: Column(
              children: [
                Icon(
                  Icons.bar_chart_outlined,
                  size: 40,
                  color: context.clrTextMuted,
                ),
                const SizedBox(height: 10),
                Text(
                  'Add tasks to see your productivity insights here.',
                  style: Theme.of(context).textTheme.bodyMedium,
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

// ── Section title ─────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: context.clrTextMuted,
        letterSpacing: 0.5,
      ),
    );
  }
}

// ── Big stat cell ─────────────────────────────────────────────────────────

class _BigStat extends StatelessWidget {
  const _BigStat({
    required this.value,
    required this.label,
    required this.color,
  });

  final String value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: context.clrTextMuted,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 36,
      color: context.clrBorder,
    );
  }
}

// ── Category progress bar ─────────────────────────────────────────────────

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.label,
    required this.done,
    required this.total,
    required this.color,
  });

  final String label;
  final int done;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : done / total;
    final percent = total == 0 ? 0 : ((done / total) * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: context.clrTextPrimary,
                  ),
                ),
              ],
            ),
            Text(
              total == 0 ? 'No tasks' : '$done of $total ($percent%)',
              style: TextStyle(
                fontSize: 12,
                color: context.clrTextSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: AppTokens.slow,
            curve: Curves.easeOut,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 8,
              backgroundColor: context.clrSurfaceSubtle,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
