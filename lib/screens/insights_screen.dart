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
    final last7CompletedTotal = last7Days.fold<int>(
      0,
      (sum, day) =>
          sum + store.tasksForDate(day).where((t) => t.isCompleted).length,
    );

    final todayTasks = store.tasksForDate(today);
    final todayCompleted = todayTasks.where((t) => t.isCompleted).length;
    final todayRemaining = todayTasks.length - todayCompleted;
    final todayRatio =
        todayTasks.isEmpty ? 0.0 : todayCompleted / todayTasks.length;
    final todayRateLabel = todayTasks.isEmpty
        ? '—'
        : '${((todayCompleted / todayTasks.length) * 100).round()}%';

    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.xl,
          AppTokens.sm,
          AppTokens.xl,
          116,
        ),
        children: [
          // ── Brand row (mobile; desktop shows it in sidebar) ────────────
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

          // ── Heading ────────────────────────────────────────────────────
          Text(
            'Insights',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                  color: context.clrTextPrimary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            'Your progress at a glance.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 14.5,
                  color: context.clrTextSecondary,
                ),
          ),
          const SizedBox(height: AppTokens.lg),

          // ── Today card ─────────────────────────────────────────────────
          const _SectionHeading('Today'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                // Circular ring with Today's rate
                Expanded(
                  flex: 5,
                  child: Center(
                    child: SizedBox(
                      width: 112,
                      height: 112,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 112,
                            height: 112,
                            child: TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0, end: todayRatio),
                              duration: AppTokens.slow,
                              curve: Curves.easeOut,
                              builder: (context, value, _) =>
                                  CircularProgressIndicator(
                                value: value,
                                strokeWidth: 9,
                                backgroundColor: context.clrPrimarySoft,
                                color: context.clrPrimary,
                                strokeCap: StrokeCap.round,
                              ),
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                todayRateLabel,
                                style: TextStyle(
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800,
                                  color: context.clrTextPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                "Today's rate",
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: context.clrTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Vertical divider
                Container(
                  width: 1,
                  height: 92,
                  margin: const EdgeInsets.symmetric(horizontal: 12),
                  color: context.clrBorder,
                ),

                // Done today / Remaining
                Expanded(
                  flex: 6,
                  child: Column(
                    children: [
                      _TodayStatRow(
                        icon: Icons.check_circle_outline_rounded,
                        value: '$todayCompleted',
                        label: 'Done today',
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        child: Divider(height: 1, color: context.clrBorder),
                      ),
                      _TodayStatRow(
                        icon: Icons.access_time_rounded,
                        value: '$todayRemaining',
                        label: 'Remaining',
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xl),

          // ── All-time 2x2 grid ──────────────────────────────────────────
          const _SectionHeading('All-time'),
          const SizedBox(height: AppTokens.sm + 2),
          Row(
            children: [
              Expanded(
                child: _MiniStatCard(
                  icon: Icons.track_changes_rounded,
                  value: '$completionRate%',
                  label: 'Completion',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStatCard(
                  icon: Icons.check_circle_outline_rounded,
                  value: '$completed',
                  label: 'Completed',
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _MiniStatCard(
                  icon: Icons.access_time_rounded,
                  value: '$pending',
                  label: 'Pending',
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _MiniStatCard(
                  icon: Icons.warning_amber_rounded,
                  value: '$overdue',
                  label: 'Overdue',
                  accentColor: overdue > 0 ? context.clrDanger : null,
                  accentBg: overdue > 0 ? context.clrDangerSoft : null,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.xl),

          // ── Last 7 Days vertical bars ──────────────────────────────────
          const _SectionHeading('Last 7 Days'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 16),
            child: Column(
              children: [
                SizedBox(
                  height: 126,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: last7Days.map((day) {
                      final dayAll = store.tasksForDate(day);
                      final dayDone =
                          dayAll.where((t) => t.isCompleted).length;
                      final ratio =
                          dayAll.isEmpty ? 0.0 : dayDone / dayAll.length;
                      final isToday = isSameDay(day, today);
                      final label =
                          isToday ? 'Today' : DateFormat('E').format(day);

                      return Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Expanded(
                              child: Center(
                                child: Container(
                                  width: 24,
                                  height: double.infinity,
                                  decoration: BoxDecoration(
                                    color: context.clrSurfaceSubtle,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  alignment: Alignment.bottomCenter,
                                  child: TweenAnimationBuilder<double>(
                                    tween: Tween(begin: 0, end: ratio),
                                    duration: AppTokens.slow,
                                    curve: Curves.easeOut,
                                    builder: (context, value, _) {
                                      if (value <= 0) {
                                        return const SizedBox.shrink();
                                      }
                                      return FractionallySizedBox(
                                        heightFactor: value.clamp(0.08, 1.0),
                                        child: Container(
                                          width: 24,
                                          decoration: BoxDecoration(
                                            color: ratio >= 1.0
                                                ? context.clrSuccess
                                                : context.clrPrimary,
                                            borderRadius:
                                                BorderRadius.circular(10),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              label,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight:
                                    isToday ? FontWeight.w700 : FontWeight.w500,
                                color: isToday
                                    ? context.clrPrimary
                                    : context.clrTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  last7CompletedTotal == 0
                      ? 'Complete a task to see your trend.'
                      : '$last7CompletedTotal '
                          '${last7CompletedTotal == 1 ? 'task' : 'tasks'} '
                          'completed in the last 7 days.',
                  style: TextStyle(
                    fontSize: 13.5,
                    color: context.clrTextSecondary,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xl),

          // ── By Category ────────────────────────────────────────────────
          const _SectionHeading('By Category'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            padding: const EdgeInsets.all(18),
            child: Column(
              children: [
                _CategoryBar(
                  label: 'Personal',
                  done: personalDone,
                  total: personalTotal,
                  color: context.clrPrimary,
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: Divider(height: 1, color: context.clrBorder),
                ),
                _CategoryBar(
                  label: 'Business',
                  done: businessDone,
                  total: businessTotal,
                  color: const Color(0xFF8B5CF6),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shared widgets ────────────────────────────────────────────────────────

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 17.5,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: context.clrTextPrimary,
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({
    required this.child,
    this.padding,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.clrBorder.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color:
                Colors.black.withValues(alpha: context.isDark ? 0.25 : 0.045),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }
}

class _TodayStatRow extends StatelessWidget {
  const _TodayStatRow({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: context.clrPrimarySoft,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 20, color: context.clrPrimary),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: context.clrTextPrimary,
                  height: 1.1,
                ),
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  color: context.clrTextSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MiniStatCard extends StatelessWidget {
  const _MiniStatCard({
    required this.icon,
    required this.value,
    required this.label,
    this.accentColor,
    this.accentBg,
  });

  final IconData icon;
  final String value;
  final String label;
  final Color? accentColor;
  final Color? accentBg;

  @override
  Widget build(BuildContext context) {
    final fg = accentColor ?? context.clrPrimary;
    final bg = accentBg ?? context.clrPrimarySoft;

    return _SurfaceCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 20, color: fg),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: accentColor ?? context.clrTextPrimary,
                    height: 1.1,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.clrTextSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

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
                  width: 12,
                  height: 12,
                  decoration:
                      BoxDecoration(color: color, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w700,
                    color: context.clrTextPrimary,
                  ),
                ),
              ],
            ),
            Text(
              total == 0 ? 'No tasks' : '$done of $total ($percent%)',
              style: TextStyle(
                fontSize: 13.5,
                color: context.clrTextSecondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: AppTokens.slow,
            curve: Curves.easeOut,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 9,
              backgroundColor: context.clrSurfaceSubtle,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}
