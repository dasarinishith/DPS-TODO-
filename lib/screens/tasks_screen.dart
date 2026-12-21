import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/reschedule_sheet.dart';

// Module-level DateFormat instances reused across all task card items so
// the same formatter object is not reallocated per-row during each build.
final _cardTimeFmt = DateFormat('h:mm a');
final _cardShortDateFmt = DateFormat('MMM d');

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

  int _countFor(_TaskFilter filter, List<TodoTask> all, DateTime now) {
    final today = dateOnly(now);
    switch (filter) {
      case _TaskFilter.all:
        return all.length;
      case _TaskFilter.today:
        return all.where((t) => !t.isCompleted && t.isDueToday(now)).length;
      case _TaskFilter.upcoming:
        return all
            .where((t) => !t.isCompleted && dateOnly(t.dueDate).isAfter(today))
            .length;
      case _TaskFilter.overdue:
        return all.where((t) => t.isOverdue(now)).length;
      case _TaskFilter.high:
        return all.where((t) => t.priority == TaskPriority.high).length;
      case _TaskFilter.personal:
        return all.where((t) => t.category == TaskCategory.personal).length;
      case _TaskFilter.business:
        return all.where((t) => t.category == TaskCategory.business).length;
    }
  }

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

  void _showFilterSheet() {
    const extraFilters = [
      _TaskFilter.all,
      _TaskFilter.today,
      _TaskFilter.upcoming,
      _TaskFilter.overdue,
      _TaskFilter.high,
      _TaskFilter.personal,
      _TaskFilter.business,
    ];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.clrSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(
                  'Filter tasks',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              ...extraFilters.map((f) {
                final selected = f == _filter;
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  title: Text(
                    f.label,
                    style: TextStyle(
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          selected ? ctx.clrPrimary : ctx.clrTextPrimary,
                    ),
                  ),
                  trailing: selected
                      ? Icon(Icons.check_rounded, color: ctx.clrPrimary)
                      : null,
                  onTap: () {
                    setState(() => _filter = f);
                    Navigator.of(ctx).pop();
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  /// Selects the top-right scenery illustration based on the time of day,
  /// matching the Home screen header:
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

  @override
  Widget build(BuildContext context) {
    final now = widget.store.now;
    final allTasks = widget.store.tasks.toList();
    final filtered = _applyFilter(allTasks, now);
    final dueTodayCount = widget.store.todayPendingTasks.length;

    final pending = filtered.where((t) => !t.isCompleted).toList()
      ..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    final completed = filtered.where((t) => t.isCompleted).toList()
      ..sort(
        (a, b) => (b.completedAt ?? b.dueDate)
            .compareTo(a.completedAt ?? a.dueDate),
      );

    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    const primaryFilters = [
      _TaskFilter.all,
      _TaskFilter.today,
      _TaskFilter.upcoming,
      _TaskFilter.overdue,
    ];

    return Stack(
      children: [
        // ── Scenery asset (matches Home screen: day / evening / night) ───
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
              // ── Brand row (mobile; desktop shows it in sidebar) ────────
              if (!isDesktop)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 24),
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
                  Expanded(
                    child: Text(
                      'DPS TODO',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                            color: context.clrTextPrimary,
                          ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reminders',
                    onPressed: () {
                      final enabled = widget.store.notificationsEnabled;
                      final msg = enabled
                          ? (dueTodayCount == 0
                              ? 'Reminders are on · No tasks due today'
                              : 'Reminders are on · $dueTodayCount '
                                  '${dueTodayCount == 1 ? 'task' : 'tasks'} due today')
                          : 'Reminders are turned off in Settings';
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          content: Text(msg),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    icon: Icon(
                      widget.store.notificationsEnabled
                          ? Icons.notifications_none_rounded
                          : Icons.notifications_off_outlined,
                      size: 24,
                      color: context.clrTextPrimary,
                    ),
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: AppTokens.sm),

          // ── Title & subtitle ───────────────────────────────────────────
          Text(
            'Tasks',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.7,
                  color: context.clrTextPrimary,
                ),
          ),
          const SizedBox(height: 2),
          Text(
            '$dueTodayCount ${dueTodayCount == 1 ? 'task' : 'tasks'} due today',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontSize: 14.5,
                  color: context.clrTextSecondary,
                ),
          ),
          const SizedBox(height: AppTokens.lg),

          // ── Search bar ─────────────────────────────────────────────────
          Container(
            decoration: BoxDecoration(
              color: context.clrSurface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: context.clrBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black
                      .withValues(alpha: context.isDark ? 0.22 : 0.04),
                  blurRadius: 12,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: TextField(
              cursorColor: context.clrPrimary,
              decoration: InputDecoration(
                hintText: 'Search tasks...',
                hintStyle: TextStyle(
                  fontSize: 15,
                  color: context.clrTextSecondary,
                ),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                filled: false,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 14,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 22,
                  color: context.clrTextSecondary,
                ),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_query.isNotEmpty)
                      IconButton(
                        tooltip: 'Clear search',
                        icon: Icon(
                          Icons.clear_rounded,
                          size: 18,
                          color: context.clrTextMuted,
                        ),
                        onPressed: () => setState(() => _query = ''),
                      ),
                    IconButton(
                      tooltip: 'Filter',
                      icon: Icon(
                        Icons.filter_list_rounded,
                        size: 22,
                        color: _filter != _TaskFilter.all &&
                                !primaryFilters.contains(_filter)
                            ? context.clrPrimary
                            : context.clrTextPrimary,
                      ),
                      onPressed: _showFilterSheet,
                    ),
                  ],
                ),
              ),
              onChanged: (val) => setState(() => _query = val.trim()),
            ),
          ),
          const SizedBox(height: AppTokens.md),

          // ── Filter chips with counts ───────────────────────────────────
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: primaryFilters.map((f) {
                final selected = f == _filter;
                final count = _countFor(f, allTasks, now);
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Material(
                    color: selected
                        ? context.clrPrimary
                        : context.clrSurface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(11),
                      side: BorderSide(
                        color: selected
                            ? context.clrPrimary
                            : context.clrBorder,
                      ),
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(11),
                      onTap: () => setState(() => _filter = f),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 8,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              f.label,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? Colors.white
                                    : context.clrTextPrimary,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: selected
                                    ? Colors.white.withValues(alpha: 0.9)
                                    : context.clrTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: AppTokens.xl),

          // ── To Do section ──────────────────────────────────────────────
          Row(
            children: [
              Text(
                'To Do',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: context.clrTextPrimary,
                    ),
              ),
              const SizedBox(width: 10),
              _CountBadge(count: pending.length),
            ],
          ),
          const SizedBox(height: AppTokens.md),

          if (pending.isEmpty && _query.isNotEmpty)
            _SearchEmptyState(
              onClear: () => setState(() => _query = ''),
            )
          else if (pending.isNotEmpty)
            ...pending.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _TaskCardItem(
                  task: task,
                  now: now,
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
              ),
            ),

          // ── Completed collapsible section ──────────────────────────────
          const SizedBox(height: AppTokens.md),
          GestureDetector(
            onTap: () => setState(() => _showCompleted = !_showCompleted),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    _showCompleted
                        ? Icons.keyboard_arrow_up_rounded
                        : Icons.keyboard_arrow_down_rounded,
                    color: context.clrTextPrimary,
                    size: 22,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Completed',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                          color: context.clrTextPrimary,
                        ),
                  ),
                  const SizedBox(width: 10),
                  _CountBadge(count: completed.length),
                ],
              ),
            ),
          ),
          if (_showCompleted && completed.isNotEmpty) ...[
            const SizedBox(height: AppTokens.sm),
            ...completed.map(
              (task) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _TaskCardItem(
                  task: task,
                  now: now,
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
              ),
            ),
          ],

          // ── Calm sunset hills footer ───────────────────────────────────
          const SizedBox(height: 36),
          const _EndOfListIllustration(),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Count badge ───────────────────────────────────────────────────────────

class _CountBadge extends StatelessWidget {
  const _CountBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: context.clrSurfaceSubtle,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$count',
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: context.clrTextPrimary,
        ),
      ),
    );
  }
}

// ── Task card item with left priority stripe & pill tags ──────────────────

class _TaskCardItem extends StatelessWidget {
  const _TaskCardItem({
    required this.task,
    required this.now,
    required this.onToggle,
    required this.onTap,
    required this.onReschedule,
    required this.onDelete,
  });

  final TodoTask task;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onTap;
  final VoidCallback onReschedule;
  final VoidCallback onDelete;

  String _formatDue(DateTime due, DateTime now) {
    final timeStr = _cardTimeFmt.format(due);
    if (isSameDay(due, now)) return 'Today, $timeStr';
    if (isSameDay(due, dateOnly(now).add(const Duration(days: 1)))) {
      return 'Tomorrow, $timeStr';
    }
    return '${_cardShortDateFmt.format(due)}, $timeStr';
  }

  Color _stripeColor() {
    if (task.isCompleted) return AppColors.success;
    switch (task.priority) {
      case TaskPriority.high:
        return AppColors.danger;
      case TaskPriority.medium:
        return AppColors.warning;
      case TaskPriority.low:
        return AppColors.success;
    }
  }

  ({Color bg, Color fg, IconData icon}) _priorityStyle() {
    switch (task.priority) {
      case TaskPriority.high:
        return (
          bg: AppColors.dangerSoft,
          fg: AppColors.danger,
          icon: Icons.arrow_upward_rounded,
        );
      case TaskPriority.medium:
        return (
          bg: const Color(0xFFFFF0D4),
          fg: const Color(0xFFB45309),
          icon: Icons.drag_handle_rounded,
        );
      case TaskPriority.low:
        return (
          bg: AppColors.successSoft,
          fg: AppColors.success,
          icon: Icons.arrow_downward_rounded,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final pStyle = _priorityStyle();
    final isOverdue = task.isOverdue(now);
    final catIcon = task.category == TaskCategory.business
        ? Icons.work_outline_rounded
        : Icons.person_outline_rounded;

    return Container(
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
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left vertical priority stripe
                  Container(width: 5, color: _stripeColor()),

                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 6, 14),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Checkbox
                          Padding(
                            padding: const EdgeInsets.only(top: 10, right: 14),
                            child: Semantics(
                              label: task.isCompleted
                                  ? 'Mark ${task.title} as pending'
                                  : 'Mark ${task.title} as completed',
                              button: true,
                              child: InkWell(
                                onTap: onToggle,
                                borderRadius: BorderRadius.circular(7),
                                child: Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: task.isCompleted
                                        ? context.clrPrimary
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                    border: Border.all(
                                      color: task.isCompleted
                                          ? context.clrPrimary
                                          : context.clrTextMuted,
                                      width: 1.8,
                                    ),
                                  ),
                                  child: task.isCompleted
                                      ? const Icon(
                                          Icons.check_rounded,
                                          size: 16,
                                          color: Colors.white,
                                        )
                                      : null,
                                ),
                              ),
                            ),
                          ),

                          // Task content
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  task.title,
                                  style: TextStyle(
                                    fontSize: 16.5,
                                    fontWeight: FontWeight.w700,
                                    color: task.isCompleted
                                        ? context.clrTextMuted
                                        : context.clrTextPrimary,
                                    decoration: task.isCompleted
                                        ? TextDecoration.lineThrough
                                        : null,
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.access_time_rounded,
                                      size: 15,
                                      color: isOverdue
                                          ? context.clrDanger
                                          : context.clrTextSecondary,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _formatDue(task.dueDate, now),
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w400,
                                        color: isOverdue
                                            ? context.clrDanger
                                            : context.clrTextSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    _MetaPill(
                                      label: task.category.label,
                                      icon: catIcon,
                                      bg: context.clrPrimarySoft,
                                      fg: context.clrPrimary,
                                    ),
                                    _MetaPill(
                                      label: task.priority.label,
                                      icon: pStyle.icon,
                                      bg: pStyle.bg,
                                      fg: pStyle.fg,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // More actions menu
                          PopupMenuButton<String>(
                            tooltip: 'More options',
                            icon: Icon(
                              Icons.more_horiz_rounded,
                              color: context.clrTextSecondary,
                            ),
                            onSelected: (value) {
                              if (value == 'edit') onTap();
                              if (value == 'reschedule') onReschedule();
                              if (value == 'toggle') onToggle();
                              if (value == 'delete') onDelete();
                            },
                            itemBuilder: (ctx) => [
                              const PopupMenuItem(
                                value: 'edit',
                                child: Text('Edit'),
                              ),
                              const PopupMenuItem(
                                value: 'reschedule',
                                child: Text('Reschedule'),
                              ),
                              PopupMenuItem(
                                value: 'toggle',
                                child: Text(
                                  task.isCompleted
                                      ? 'Mark pending'
                                      : 'Mark completed',
                                ),
                              ),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Delete',
                                  style: TextStyle(color: ctx.clrDanger),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchEmptyState extends StatelessWidget {
  const _SearchEmptyState({required this.onClear});
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: context.clrBorder),
      ),
      child: Column(
        children: [
          Icon(Icons.search_off_rounded, size: 36, color: context.clrTextMuted),
          const SizedBox(height: 8),
          Text(
            'No tasks match your search.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: onClear,
            child: const Text('Clear search'),
          ),
        ],
      ),
    );
  }
}

// ── Minimal sunset hills illustration ("That's everything for now") ───────

class _EndOfListIllustration extends StatelessWidget {
  const _EndOfListIllustration();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          width: 196,
          height: 86,
          child: CustomPaint(
            painter: _SunsetHillsPainter(isDark: context.isDark),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          "That's everything for now",
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w400,
            color: context.clrTextSecondary,
          ),
        ),
      ],
    );
  }
}

class _SunsetHillsPainter extends CustomPainter {
  const _SunsetHillsPainter({required this.isDark});
  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final sunCenter = Offset(w * 0.56, h * 0.54);
    const sunRadius = 21.0;

    // Warm sun rays
    final rayPaint = Paint()
      ..color = AppColors.warningLight.withValues(alpha: isDark ? 0.65 : 0.9)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    const angles = [-2.55, -2.05, -1.57, -1.10, -0.60];
    for (final angle in angles) {
      final start = Offset(
        sunCenter.dx + (sunRadius + 6) * math.cos(angle),
        sunCenter.dy + (sunRadius + 6) * math.sin(angle),
      );
      final end = Offset(
        sunCenter.dx + (sunRadius + 13) * math.cos(angle),
        sunCenter.dy + (sunRadius + 13) * math.sin(angle),
      );
      canvas.drawLine(start, end, rayPaint);
    }

    // Soft rising sun disc
    final sunPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.warningLight.withValues(alpha: isDark ? 0.75 : 0.95),
          AppColors.warning.withValues(alpha: isDark ? 0.45 : 0.65),
        ],
      ).createShader(Rect.fromCircle(center: sunCenter, radius: sunRadius));
    canvas.drawCircle(sunCenter, sunRadius, sunPaint);

    // Back soft teal ridge
    final back = Path()
      ..moveTo(w * 0.02, h * 0.95)
      ..quadraticBezierTo(w * 0.25, h * 0.52, w * 0.44, h * 0.68)
      ..quadraticBezierTo(w * 0.68, h * 0.48, w * 0.96, h * 0.95)
      ..close();
    canvas.drawPath(
      back,
      Paint()
        ..color = AppColors.primaryLight.withValues(alpha: isDark ? 0.28 : 0.35),
    );

    // Front teal mountain peak
    final front = Path()
      ..moveTo(w * 0.14, h * 0.95)
      ..quadraticBezierTo(w * 0.46, h * 0.36, w * 0.80, h * 0.95)
      ..close();
    canvas.drawPath(
      front,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            AppColors.primaryLight.withValues(alpha: isDark ? 0.55 : 0.75),
            AppColors.primary.withValues(alpha: isDark ? 0.40 : 0.55),
          ],
        ).createShader(Rect.fromLTWH(0, h * 0.40, w, h * 0.55)),
    );
  }

  @override
  bool shouldRepaint(covariant _SunsetHillsPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
