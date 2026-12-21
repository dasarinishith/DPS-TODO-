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

  /// Selects the top-right scenery illustration based on the time of day:
  /// - 05:00–16:59: day/afternoon sun & teal mountains
  /// - 17:00–19:59: evening sunset & clouds
  /// - 20:00–04:59: night moon & stars
  String _headerSceneryAsset(DateTime now) {
    final hour = now.hour;
    if (hour >= 5 && hour < 17) {
      return 'assets/images/header_scenery.png';
    }
    if (hour >= 17 && hour < 20) {
      return 'assets/images/header_scenery_evening.png';
    }
    return 'assets/images/header_scenery_night.png';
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
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    final greetName = store.userName.isNotEmpty ? ', ${store.userName}' : '';

    return Stack(
      children: [
        // ── Scenery asset (time-of-day: day / evening / night) ────────────
        Positioned(
          top: 16,
          right: -16,
          width: 228,
          child: IgnorePointer(
            child: Opacity(
              opacity: context.isDark ? 0.72 : 1.0,
              child: Image.asset(
                _headerSceneryAsset(now),
                fit: BoxFit.contain,
                alignment: Alignment.topRight,
                semanticLabel: 'Header landscape illustration',
              ),
            ),
          ),
        ),

        // ── Scrollable content ────────────────────────────────────────────
        SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.xl,
              AppTokens.sm,
              AppTokens.xl,
              116,
            ),
            children: [
              // ── Profile & brand row (mobile; sidebar shows it on desktop)
              if (!isDesktop) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 28),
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
                ),
              ] else
                const SizedBox(height: AppTokens.sm),

              // ── Greeting ────────────────────────────────────────────────
              Text(
                '${_greeting(now)}$greetName',
                style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      fontSize: 27,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.6,
                      color: context.clrTextPrimary,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                DateFormat('EEEE, MMMM d').format(now),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w400,
                      color: context.clrTextSecondary,
                    ),
              ),
              const SizedBox(height: AppTokens.xxl),

              // ── Today's Progress card ───────────────────────────────────
              _ProgressCard(
                completed: completedToday.length,
                total: totalToday,
                progress: progress,
                motivational: _motivational(completedToday.length, totalToday),
              ),

              // ── Overdue / carry-forward daily prompt ────────────────────
              if (store.shouldShowCarryForwardPrompt) ...[
                const SizedBox(height: AppTokens.md),
                CarryForwardBanner(store: store),
              ],

              const SizedBox(height: AppTokens.xl),

              // ── Today section ───────────────────────────────────────────
              _SectionHeader(
                title: 'Today',
                trailing: pendingToday.isNotEmpty
                    ? Text(
                        '${pendingToday.length} remaining',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: context.clrTextSecondary,
                        ),
                      )
                    : null,
              ),
              const SizedBox(height: AppTokens.sm + 2),

              if (pendingToday.isEmpty)
                _EmptyState(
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

              // ── Completed today ─────────────────────────────────────────
              if (store.showCompletedOnHome && completedToday.isNotEmpty) ...[
                const SizedBox(height: AppTokens.xl),
                _SectionHeader(
                  title: 'Completed',
                  trailing: Text(
                    '${completedToday.length}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: context.clrSuccess,
                    ),
                  ),
                ),
                const SizedBox(height: AppTokens.sm + 2),
                _TaskCard(tasks: completedToday, now: now, store: store),
              ],

              // ── Upcoming ────────────────────────────────────────────────
              if (upcoming.isNotEmpty) ...[
                const SizedBox(height: AppTokens.xxl),
                _SectionHeader(
                  title: 'Upcoming',
                  trailing: Text(
                    '${store.upcomingTasks.length} total',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: context.clrTextSecondary,
                    ),
                  ),
                ),
                const SizedBox(height: AppTokens.md),
                _TaskCard(
                  tasks: upcoming,
                  now: now,
                  store: store,
                  showDate: true,
                ),
              ],
            ],
          ),
        ),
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
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontSize: 21,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: context.clrTextPrimary,
                ),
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
    final percent = total == 0 ? 0 : ((completed / total) * 100).round();
    final remaining = total - completed;

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            AppColors.primaryLight,
            AppColors.primary,
            AppColors.primaryDark,
          ],
          stops: [0.0, 0.5, 1.0],
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.24),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: CustomPaint(
          painter: const _ProgressWavesPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            "Today's Progress",
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            motivational,
                            maxLines: 2,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w400,
                              color: Colors.white.withValues(alpha: 0.92),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppTokens.md),
                    _CircularProgress(progress: progress, percent: percent),
                  ],
                ),
                const SizedBox(height: 16),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: AppTokens.slow,
                    curve: Curves.easeOut,
                    builder: (context, value, _) => LinearProgressIndicator(
                      value: value == 0 ? 0.0 : value,
                      minHeight: 10,
                      backgroundColor: Colors.white.withValues(alpha: 0.28),
                      color: Colors.white.withValues(alpha: 0.92),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    _StatusChip(
                      label: '$completed completed',
                      icon: Icons.check_circle_rounded,
                      iconColor: AppColors.success,
                    ),
                    _StatusChip(
                      label: '$remaining remaining',
                      icon: Icons.schedule_rounded,
                      iconColor: AppColors.warning,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProgressWavesPainter extends CustomPainter {
  const _ProgressWavesPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final wave1 = Path()
      ..moveTo(0, h * 0.62)
      ..quadraticBezierTo(w * 0.28, h * 0.44, w * 0.56, h * 0.68)
      ..quadraticBezierTo(w * 0.80, h * 0.86, w, h * 0.58)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      wave1,
      Paint()..color = Colors.white.withValues(alpha: 0.06),
    );

    final wave2 = Path()
      ..moveTo(0, h * 0.78)
      ..quadraticBezierTo(w * 0.35, h * 0.92, w * 0.66, h * 0.74)
      ..quadraticBezierTo(w * 0.86, h * 0.62, w, h * 0.80)
      ..lineTo(w, h)
      ..lineTo(0, h)
      ..close();
    canvas.drawPath(
      wave2,
      Paint()..color = AppColors.primaryDark.withValues(alpha: 0.28),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _CircularProgress extends StatelessWidget {
  const _CircularProgress({required this.progress, required this.percent});
  final double progress;
  final int percent;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 66,
      height: 66,
      child: Stack(
        alignment: Alignment.center,
        children: [
          SizedBox.expand(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress),
              duration: AppTokens.slow,
              curve: Curves.easeOut,
              builder: (context, value, _) => CircularProgressIndicator(
                value: value,
                strokeWidth: 5.5,
                backgroundColor: Colors.white.withValues(alpha: 0.32),
                color: Colors.white,
                strokeCap: StrokeCap.round,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$percent%',
                maxLines: 1,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.icon,
    required this.iconColor,
  });

  final String label;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: iconColor),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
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
    return Column(
      children: tasks.map<Widget>((task) {
        return Padding(
          key: ValueKey(task.id),
          padding: const EdgeInsets.only(bottom: 12),
          child: Container(
            decoration: BoxDecoration(
              color: context.clrSurface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: context.clrBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black
                      .withValues(alpha: context.isDark ? 0.25 : 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: TaskRow(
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
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.message,
    required this.onAdd,
  });

  final String message;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final assetWidth = (screenWidth * 0.41).clamp(150.0, 176.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: context.isDark ? 0.25 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Center(
            child: Image.asset(
              'assets/images/empty_tasks.png',
              width: assetWidth,
              fit: BoxFit.contain,
              semanticLabel: 'Empty task list illustration',
            ),
          ),
          const SizedBox(height: 10),
          Text(
            message,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w500,
                  color: context.clrTextPrimary,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.22),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: FilledButton.icon(
              onPressed: onAdd,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(180, 46),
                padding: const EdgeInsets.symmetric(
                  horizontal: 26,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(26),
                ),
                textStyle: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('Add a task'),
            ),
          ),
        ],
      ),
    );
  }
}
