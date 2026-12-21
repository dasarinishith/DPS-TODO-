import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../theme/app_theme.dart';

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
              backgroundColor: context.clrDanger,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed ?? false) {
      widget.onDelete?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final task = widget.task;
    final isOverdue = task.isOverdue(widget.now);
    final timeStr = DateFormat('h:mm a').format(task.dueDate);
    final dateStr = DateFormat('MMM d').format(task.dueDate);
    final border = context.clrBorder;
    final surface = context.clrSurface;

    final rowContent = Material(
      color: surface,
      child: InkWell(
        // An open action tray consumes taps as "close", not "open details".
        onTap: _isOpen ? _closeActions : widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppTokens.md,
            vertical: AppTokens.sm + 2,
          ),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: border, width: 1)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // ── Animated checkbox ───────────────────────────────────────
              Semantics(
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
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: task.isCompleted
                                ? context.clrPrimary
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: task.isCompleted
                                  ? context.clrPrimary
                                  : context.clrTextMuted,
                              width: 1.6,
                            ),
                          ),
                          child: task.isCompleted
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: Colors.white,
                                )
                              : null,
                        ),
                      ),
                    ),
                  ),
                ),
              ),

              // ── Title and metadata ──────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: AppTokens.medium,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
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
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 8,
                      runSpacing: 2,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.access_time_outlined,
                              size: 11,
                              color: isOverdue
                                  ? context.clrDanger
                                  : context.clrTextMuted,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              widget.showDate
                                  ? '$dateStr · $timeStr'
                                  : timeStr,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isOverdue
                                    ? FontWeight.w600
                                    : FontWeight.w400,
                                color: isOverdue
                                    ? context.clrDanger
                                    : context.clrTextSecondary,
                              ),
                            ),
                          ],
                        ),
                        _PriorityBadge(
                          priority: task.priority,
                          dimmed: task.isCompleted,
                        ),
                        _CategoryChip(
                          label: task.category.label,
                          dimmed: task.isCompleted,
                        ),
                        if (isOverdue)
                          Text(
                            'Overdue',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: context.clrDanger,
                            ),
                          ),
                        if (task.hasReminder && !task.isCompleted)
                          Icon(
                            Icons.notifications_outlined,
                            size: 12,
                            color: context.clrPrimary,
                          ),
                        if (task.recurrence != TaskRecurrence.none &&
                            !task.isCompleted)
                          Icon(
                            Icons.repeat_rounded,
                            size: 12,
                            color: context.clrTextSecondary,
                          ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Overflow menu (desktop / keyboard / a11y path) ──────────
              PopupMenuButton<String>(
                tooltip: 'Task actions',
                icon: Icon(
                  Icons.more_vert_rounded,
                  size: 20,
                  color: context.clrTextMuted,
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

// ── Priority badge ────────────────────────────────────────────────────────

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({required this.priority, required this.dimmed});
  final TaskPriority priority;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final colour = dimmed ? context.clrTextMuted : priority.staticColor;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: colour, shape: BoxShape.circle),
        ),
        const SizedBox(width: 3),
        Text(
          priority.label,
          style: TextStyle(
            fontSize: 12,
            color: dimmed ? context.clrTextMuted : context.clrTextSecondary,
          ),
        ),
      ],
    );
  }
}

// ── Category chip ─────────────────────────────────────────────────────────

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.dimmed});
  final String label;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: context.clrSurfaceSubtle,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w500,
          color: dimmed ? context.clrTextMuted : context.clrTextSecondary,
        ),
      ),
    );
  }
}
