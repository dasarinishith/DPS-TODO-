import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../theme/app_theme.dart';

// Module-level DateFormat instances; constructing a DateFormat per-build
// on every visible task row is measurably expensive at list sizes > 50.
final _timeFmt = DateFormat('h:mm a');
final _shortDateFmt = DateFormat('MMM d');

class TaskRow extends StatefulWidget {
  const TaskRow({
    super.key,
    required this.task,
    required this.now,
    required this.onToggle,
    required this.onTap,
    required this.onReschedule,
    this.onDelete,
    this.showDate = false,
  });

  final TodoTask task;
  final DateTime now;
  final VoidCallback onToggle;
  final VoidCallback onTap;

  /// Opens the reschedule flow (quick options + custom date picker).
  final VoidCallback onReschedule;
  final VoidCallback? onDelete;
  final bool showDate;

  @override
  State<TaskRow> createState() => _TaskRowState();
}

class _TaskRowState extends State<TaskRow>
    with SingleTickerProviderStateMixin {
  late AnimationController _checkController;
  late Animation<double> _checkScale;

  // ── Swipe-reveal state ───────────────────────────────────────────────────
  static const double _completeActionWidth = 84;
  static const double _rightActionsWidth = 150;
  double _dx = 0;

  bool get _isOpen => _dx != 0;

  @override
  void initState() {
    super.initState();
    _checkController = AnimationController(
      vsync: this,
      duration: AppTokens.fast,
    );
    _checkScale = Tween<double>(begin: 1, end: 0.85).animate(
      CurvedAnimation(parent: _checkController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _checkController.dispose();
    super.dispose();
  }

  Future<void> _animateAndToggle() async {
    await _checkController.forward();
    await _checkController.reverse();
    widget.onToggle();
  }

  void _closeActions() => setState(() => _dx = 0);

  void _runAndClose(VoidCallback action) {
    _closeActions();
    action();
  }

  Future<void> _confirmDelete() async {
    final task = widget.task;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text('"${task.title}" will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: ctx.clrDanger,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (mounted && (confirmed ?? false)) {
      widget.onDelete?.call();
    }
  }

  String _formatDue(DateTime due, DateTime now) {
    final timeStr = _timeFmt.format(due);
    if (isSameDay(due, now)) return 'Today, $timeStr';
    if (isSameDay(due, dateOnly(now).add(const Duration(days: 1)))) {
      return 'Tomorrow, $timeStr';
    }
    return '${_shortDateFmt.format(due)}, $timeStr';
  }

  Color _stripeColor(TodoTask task) {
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

  ({Color bg, Color fg, IconData icon}) _priorityStyle(TodoTask task) {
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
    final task = widget.task;
    final isOverdue = task.isOverdue(widget.now);
    final surface = context.clrSurface;
    final pStyle = _priorityStyle(task);
    final catIcon = task.category == TaskCategory.business
        ? Icons.work_outline_rounded
        : Icons.person_outline_rounded;

    final rowContent = Material(
      color: surface,
      child: InkWell(
        // An open action tray consumes taps as "close", not "open details".
        onTap: _isOpen ? _closeActions : widget.onTap,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Left vertical priority accent stripe ────────────────────
              Container(width: 5, color: _stripeColor(task)),

              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(6, 14, 6, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Animated checkbox ───────────────────────────────
                      Padding(
                        padding: const EdgeInsets.only(top: 2, right: 4),
                        child: Semantics(
                          label: task.isCompleted
                              ? 'Mark ${task.title} as incomplete'
                              : 'Mark ${task.title} as completed',
                          button: true,
                          checked: task.isCompleted,
                          child: GestureDetector(
                            onTap: _animateAndToggle,
                            behavior: HitTestBehavior.opaque,
                            child: SizedBox(
                              width: 44,
                              height: 44,
                              child: Center(
                                child: ScaleTransition(
                                  scale: _checkScale,
                                  child: AnimatedContainer(
                                    duration: AppTokens.medium,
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
                          ),
                        ),
                      ),

                      // ── Title and metadata ──────────────────────────────
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedDefaultTextStyle(
                              duration: AppTokens.medium,
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.w700,
                                color: task.isCompleted
                                    ? context.clrTextMuted
                                    : context.clrTextPrimary,
                                decoration: task.isCompleted
                                    ? TextDecoration.lineThrough
                                    : TextDecoration.none,
                                decorationColor: context.clrTextMuted,
                              ),
                              child: Text(task.title, maxLines: 2),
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
                                Flexible(
                                  child: Text(
                                    widget.showDate
                                        ? _formatDue(task.dueDate, widget.now)
                                        : 'Today, ${_timeFmt.format(task.dueDate)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      fontWeight: isOverdue
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                      color: isOverdue
                                          ? context.clrDanger
                                          : context.clrTextSecondary,
                                    ),
                                  ),
                                ),
                                if (isOverdue) ...[
                                  const SizedBox(width: 6),
                                  Text(
                                    'Overdue',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: context.clrDanger,
                                    ),
                                  ),
                                ],
                                if (task.hasReminder && !task.isCompleted) ...[
                                  const SizedBox(width: 6),
                                  Icon(
                                    Icons.notifications_outlined,
                                    size: 13,
                                    color: context.clrPrimary,
                                  ),
                                ],
                                if (task.recurrence != TaskRecurrence.none &&
                                    !task.isCompleted) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.repeat_rounded,
                                    size: 13,
                                    color: context.clrTextSecondary,
                                  ),
                                ],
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
                                  dimmed: task.isCompleted,
                                ),
                                _MetaPill(
                                  label: task.priority.label,
                                  icon: pStyle.icon,
                                  bg: pStyle.bg,
                                  fg: pStyle.fg,
                                  dimmed: task.isCompleted,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      // ── Overflow menu ───────────────────────────────────
                      PopupMenuButton<String>(
                        tooltip: 'Task actions',
                        icon: Icon(
                          Icons.more_horiz_rounded,
                          size: 22,
                          color: context.clrTextSecondary,
                        ),
                        color: context.clrSurface,
                        onSelected: (value) {
                          switch (value) {
                            case 'complete':
                              widget.onToggle();
                            case 'reschedule':
                              widget.onReschedule();
                            case 'delete':
                              _confirmDelete();
                          }
                        },
                        itemBuilder: (context) => [
                          if (!task.isCompleted)
                            const PopupMenuItem(
                              value: 'complete',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.check_rounded),
                                title: Text('Complete'),
                              ),
                            ),
                          const PopupMenuItem(
                            value: 'reschedule',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.event_outlined),
                              title: Text('Reschedule'),
                            ),
                          ),
                          if (widget.onDelete != null)
                            const PopupMenuItem(
                              value: 'delete',
                              child: ListTile(
                                dense: true,
                                contentPadding: EdgeInsets.zero,
                                leading: Icon(Icons.delete_outline_rounded),
                                title: Text('Delete'),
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
    );

    return Semantics(
      label: '${task.title}. Swipe right to complete, '
          'swipe left to reschedule or delete.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) {},
        onHorizontalDragUpdate: (details) {
          setState(() {
            _dx = (_dx + details.delta.dx).clamp(
              -_rightActionsWidth,
              _completeActionWidth,
            );
          });
        },
        onHorizontalDragEnd: (_) {
          setState(() {
            if (_dx >= _completeActionWidth * 0.35) {
              _dx = _completeActionWidth;
            } else if (_dx <= -_rightActionsWidth * 0.35) {
              _dx = -_rightActionsWidth;
            } else {
              _dx = 0;
            }
          });
        },
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // ── Behind: left action tray (Complete) ────────────────────────
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _SwipeAction(
                  width: _completeActionWidth,
                  color: context.clrSuccess,
                  icon: Icons.check_rounded,
                  label: 'Complete',
                  onTap: () => _runAndClose(() {
                    if (!task.isCompleted) widget.onToggle();
                  }),
                ),
              ),
            ),
            // ── Behind: right action tray (Reschedule, Delete) ─────────────
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _SwipeAction(
                      width: 75,
                      color: context.clrPrimary,
                      icon: Icons.event_outlined,
                      label: 'Reschedule',
                      onTap: () => _runAndClose(widget.onReschedule),
                    ),
                    _SwipeAction(
                      width: 75,
                      color: context.clrDanger,
                      icon: Icons.delete_outline_rounded,
                      label: 'Delete',
                      onTap: () => _runAndClose(_confirmDelete),
                    ),
                  ],
                ),
              ),
            ),
            // ── Foreground: the row itself, translated by the drag ─────────
            Transform.translate(
              offset: Offset(_dx, 0),
              child: rowContent,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Swipe action tile ─────────────────────────────────────────────────────

class _SwipeAction extends StatelessWidget {
  const _SwipeAction({
    required this.width,
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final double width;
  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          width: width,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 22, color: Colors.white),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Metadata pill chip ────────────────────────────────────────────────────

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.label,
    required this.icon,
    required this.bg,
    required this.fg,
    required this.dimmed,
  });

  final String label;
  final IconData icon;
  final Color bg;
  final Color fg;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final effectiveBg = dimmed ? context.clrSurfaceSubtle : bg;
    final effectiveFg = dimmed ? context.clrTextMuted : fg;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: effectiveBg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: effectiveFg),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: effectiveFg,
            ),
          ),
        ],
      ),
    );
  }
}
