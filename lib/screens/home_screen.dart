import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/carry_forward_banner.dart';
import '../widgets/reschedule_sheet.dart';
import '../widgets/task_row.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.store});
  final TaskStore store;

  String _greeting(DateTime now) {
    final hour = now.hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _motivational(int completed, int total) {
    if (total == 0) return 'What will you accomplish today?';
    if (completed == total) return 'All done! Great work today.';
    final remaining = total - completed;
    if (remaining == 1) return 'One task left — keep going!';
    if (completed == 0) return 'Ready to make progress?';
    return '$completed of $total done — keep it up!';
  }

  @override
  Widget build(BuildContext context) {
    final now = store.now;
    final pendingToday = store.todayPendingTasks;
    final completedToday = store.todayCompletedTasks;
    final totalToday = pendingToday.length + completedToday.length;
    final progress =
        totalToday == 0 ? 0.0 : completedToday.length / totalToday;
    final upcoming = store.upcomingTasks.take(5).toList();

    final greetName = store.userName.isNotEmpty ? ', ${store.userName}' : '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.xl,
        AppTokens.xl,
        100,
      ),
      children: [
        // ── Greeting ─────────────────────────────────────────────────────
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_greeting(now)}$greetName',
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
          ],
        ),
        const SizedBox(height: AppTokens.xl),

        // ── Progress card ─────────────────────────────────────────────────
        _ProgressCard(
          completed: completedToday.length,
          total: totalToday,
          progress: progress,
          motivational: _motivational(completedToday.length, totalToday),
        ),

        // ── Overdue / carry-forward daily prompt ─────────────────────────
        if (store.shouldShowCarryForwardPrompt) ...[
          const SizedBox(height: AppTokens.lg),
          CarryForwardBanner(store: store),
        ],

        const SizedBox(height: AppTokens.xxl),

        // ── Today section ─────────────────────────────────────────────────
        _SectionHeader(
          title: 'Today',
          trailing: pendingToday.isNotEmpty
              ? Text(
                  '${pendingToday.length} remaining',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: context.clrTextSecondary,
                  ),
                )
              : null,
        ),
        const SizedBox(height: AppTokens.sm),

        if (pendingToday.isEmpty)
          _EmptyState(
            icon: totalToday == 0
                ? Icons.wb_sunny_outlined
                : Icons.check_circle_outline_rounded,
            message: totalToday == 0
                ? 'No tasks scheduled for today.'
                : 'All tasks for today are completed.',
            onAdd: () => showTaskEditor(context: context, store: store),
          )
        else
          _TaskCard(
            tasks: pendingToday,
            now: now,
            store: store,
          ),

        // ── Completed today ───────────────────────────────────────────────
        if (store.showCompletedOnHome && completedToday.isNotEmpty) ...[
          const SizedBox(height: AppTokens.xxl),
          _SectionHeader(
            title: 'Completed',
            trailing: Text(
              '${completedToday.length}',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: context.clrSuccess,
              ),
            ),
          ),
          const SizedBox(height: AppTokens.sm),
          _TaskCard(tasks: completedToday, now: now, store: store),
        ],

        // ── Upcoming ──────────────────────────────────────────────────────
        if (upcoming.isNotEmpty) ...[
          const SizedBox(height: AppTokens.xxl),
          _SectionHeader(
            title: 'Upcoming',
            trailing: Text(
              '${store.upcomingTasks.length} total',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: context.clrTextSecondary,
              ),
            ),
          ),
          const SizedBox(height: AppTokens.sm),
          _TaskCard(tasks: upcoming, now: now, store: store, showDate: true),
        ],
      ],
    );
  }
}

// ── Section header ────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, this.trailing});
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

// ── Progress card ─────────────────────────────────────────────────────────

class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.completed,
    required this.total,
    required this.progress,
    required this.motivational,
  });

  final int completed;
  final int total;
  final double progress;
  final String motivational;

  @override
  Widget build(BuildContext context) {
    final surface = context.clrSurface;
    final border = context.clrBorder;
    final primary = context.clrPrimary;
    final surfaceSubtle = context.clrSurfaceSubtle;
    final success = context.clrSuccess;
    final percent = total == 0 ? 0 : ((completed / total) * 100).round();

    return Container(
      padding: const EdgeInsets.all(AppTokens.lg),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Today's Progress",
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      motivational,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AppTokens.sm),
              _CircularProgress(progress: progress, percent: percent),
            ],
          ),
          const SizedBox(height: AppTokens.md),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: AppTokens.slow,
              curve: Curves.easeOut,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 7,
                backgroundColor: surfaceSubtle,
                color: completed == total && total > 0 ? success : primary,
              ),
            ),
          ),
          const SizedBox(height: AppTokens.sm),
          Row(
            children: [
              _StatPill(
                label: '$completed completed',
                color: success,
                icon: Icons.check_circle_outline_rounded,
              ),
              const SizedBox(width: AppTokens.sm),
              _StatPill(
                label: '${total - completed} remaining',
                color: context.clrTextSecondary,
                icon: Icons.radio_button_unchecked_rounded,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CircularProgress extends StatelessWidget {
  const _CircularProgress({required this.progress, required this.percent});
  final double progress;
  final int percent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 54,
      height: 54,
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: progress),
            duration: AppTokens.slow,
            curve: Curves.easeOut,
            builder: (context, value, _) => CircularProgressIndicator(
              value: value,
              strokeWidth: 5,
              backgroundColor: context.clrSurfaceSubtle,
              color: context.clrPrimary,
              strokeCap: StrokeCap.round,
            ),
          ),
          Text(
            '$percent%',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: context.clrTextPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.color,
    required this.icon,
  });

  final String label;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: color,
          ),
        ),
      ],
    );
  }
}

// ── Task card ──────────────────────────────────────────────────────────────

class _TaskCard extends StatelessWidget {
  const _TaskCard({
    required this.tasks,
    required this.now,
    required this.store,
    this.showDate = false,
  });

  final List<TodoTask> tasks;
  final DateTime now;
  final TaskStore store;
  final bool showDate;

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
          children: tasks.map<Widget>((task) {
            return TaskRow(
              task: task,
              now: now,
              showDate: showDate,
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
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.message,
    required this.onAdd,
  });

  final IconData icon;
  final String message;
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
          Icon(icon, size: 36, color: context.clrTextMuted),
          const SizedBox(height: 10),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Add a task'),
          ),
        ],
      ),
    );
  }
}
