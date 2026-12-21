import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../services/voice_task_parser.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

/// Computes the default date and time for a newly created task.
/// Between 11:00 pm and midnight, rolls the date to tomorrow only when
/// the selected date is today so the default 00:00 time is not in the past.
({DateTime date, TimeOfDay time}) defaultNewTaskDateTime({
  required DateTime now,
  DateTime? initialDate,
}) {
  final base = dateOnly(initialDate ?? now);
  final nextHour = now.hour + 1;
  final rollsOver = nextHour >= 24 && isSameDay(base, now);
  return (
    date: rollsOver ? base.add(const Duration(days: 1)) : base,
    time: TimeOfDay(hour: nextHour % 24, minute: 0),
  );
}

Future<void> showTaskEditor({
  required BuildContext context,
  required TaskStore store,
  TodoTask? existingTask,
  DateTime? initialDate,
  ParsedVoiceTask? prefilledTask,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 640;
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: context.clrSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: _TaskEditorBody(
            store: store,
            existingTask: existingTask,
            initialDate: initialDate,
            prefilledTask: prefilledTask,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withValues(alpha: 0.42),
    builder: (context) => Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.92,
      ),
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(26),
        ),
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _TaskEditorBody(
          store: store,
          existingTask: existingTask,
          initialDate: initialDate,
          prefilledTask: prefilledTask,
          showHandle: true,
        ),
      ),
    ),
  );
}

class _TaskEditorBody extends StatefulWidget {
  const _TaskEditorBody({
    required this.store,
    this.existingTask,
    this.initialDate,
    this.prefilledTask,
    this.showHandle = false,
  });

  final TaskStore store;
  final TodoTask? existingTask;
  final DateTime? initialDate;
  final ParsedVoiceTask? prefilledTask;
  final bool showHandle;

  @override
  State<_TaskEditorBody> createState() => _TaskEditorBodyState();
}

class _TaskEditorBodyState extends State<_TaskEditorBody> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descController;

  late DateTime _selectedDate;
  late TimeOfDay _selectedTime;
  late TaskPriority _priority;
  late TaskCategory _category;
  late TaskReminder _reminder;
  bool _isAlarm = false;
  late TaskRecurrence _recurrence;
  bool _saving = false;
  bool _editingNotes = false;

  bool get _isEditing => widget.existingTask != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingTask;
    final now = widget.store.now;

    if (existing != null) {
      _titleController = TextEditingController(text: existing.title);
      _descController = TextEditingController(text: existing.description);
      _selectedDate = dateOnly(existing.dueDate);
      _selectedTime = TimeOfDay.fromDateTime(existing.dueDate);
      _priority = existing.priority;
      _category = existing.category;
      _reminder = existing.reminder;
      _isAlarm = existing.isAlarm;
      _recurrence = existing.recurrence;
      _editingNotes = existing.description.isNotEmpty;
    } else if (widget.prefilledTask != null) {
      final prefill = widget.prefilledTask!;
      _titleController = TextEditingController(text: prefill.title);
      _descController = TextEditingController();
      _selectedDate = dateOnly(prefill.dueDate);
      _selectedTime = TimeOfDay.fromDateTime(prefill.dueDate);
      _priority = prefill.priority;
      _category = prefill.category;
      _reminder = prefill.reminder;
      _recurrence = prefill.recurrence;
    } else {
      _titleController = TextEditingController();
      _descController = TextEditingController();
      final defaults = defaultNewTaskDateTime(
        now: now,
        initialDate: widget.initialDate,
      );
      _selectedDate = defaults.date;
      _selectedTime = defaults.time;
      _priority = widget.store.defaultPriority;
      _category = widget.store.defaultCategory;
      _reminder = TaskReminder.none;
      _recurrence = TaskRecurrence.none;
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    super.dispose();
  }

  String _reminderShortLabel(TaskReminder r) {
    switch (r) {
      case TaskReminder.none:
        return 'None';
      case TaskReminder.atTime:
        return 'At time';
      case TaskReminder.tenMinBefore:
        return '10 min before';
      case TaskReminder.thirtyMinBefore:
        return '30 min before';
      case TaskReminder.oneHourBefore:
        return '1 hour before';
    }
  }

  String _recurrenceShortLabel(TaskRecurrence r) {
    switch (r) {
      case TaskRecurrence.none:
        return 'Never';
      case TaskRecurrence.daily:
        return 'Daily';
      case TaskRecurrence.weekly:
        return 'Weekly';
      case TaskRecurrence.monthly:
        return 'Monthly';
    }
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existingTask;
    final now = widget.store.now;
    final isTodaySelected = isSameDay(_selectedDate, now);
    final isTomorrowSelected = isSameDay(_selectedDate, widget.store.tomorrowDate);
    final isCustomDateSelected = !isTodaySelected && !isTomorrowSelected;
    final timeFmt = _selectedTime.format(context);
    final pickDateLabel = isCustomDateSelected
        ? DateFormat('MMM d').format(_selectedDate)
        : 'Pick date';

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        widget.showHandle ? 10 : 20,
        20,
        MediaQuery.paddingOf(context).bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Handle bar (mobile) ───────────────────────────────────────
            if (widget.showHandle)
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: context.clrBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

            // ── Header row ────────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing ? 'Edit Task' : 'New Task',
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: context.clrTextPrimary,
                        ),
                  ),
                ),
                if (_isEditing) ...[
                  _CircleIconButton(
                    icon: Icons.delete_outline_rounded,
                    color: context.clrDanger,
                    tooltip: 'Delete task',
                    onTap: _deleteTask,
                  ),
                  const SizedBox(width: 8),
                ],
                _CircleIconButton(
                  icon: Icons.close_rounded,
                  color: context.clrTextPrimary,
                  tooltip: 'Close',
                  onTap: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 18),

            // ── Task title input ──────────────────────────────────────────
            TextFormField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              cursorColor: context.clrPrimary,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: context.clrTextPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'What needs to be done?',
                hintStyle: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w400,
                  color: context.clrTextMuted,
                ),
                filled: true,
                fillColor: context.clrSurfaceSubtle,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 15,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: context.clrPrimary.withValues(alpha: 0.45),
                    width: 1.4,
                  ),
                ),
                errorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.clrDanger),
                ),
                focusedErrorBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: context.clrDanger, width: 1.4),
                ),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a task name';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),

            // ── When ──────────────────────────────────────────────────────
            const _SectionHeading('When'),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _WhenChip(
                    label: 'Today',
                    icon: Icons.calendar_today_outlined,
                    selected: isTodaySelected,
                    onTap: () => setState(
                      () => _selectedDate = dateOnly(widget.store.now),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WhenChip(
                    label: 'Tomorrow',
                    icon: Icons.calendar_today_outlined,
                    selected: isTomorrowSelected,
                    onTap: () => setState(
                      () => _selectedDate = widget.store.tomorrowDate,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _WhenChip(
                    label: pickDateLabel,
                    icon: Icons.date_range_outlined,
                    selected: isCustomDateSelected,
                    onTap: _pickDate,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // ── Time selector row ─────────────────────────────────────────
            InkWell(
              onTap: _pickTime,
              borderRadius: BorderRadius.circular(14),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 13,
                ),
                decoration: BoxDecoration(
                  color: context.clrSurfaceSubtle,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.access_time_rounded,
                      size: 20,
                      color: context.clrTextPrimary,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        timeFmt,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w500,
                          color: context.clrTextPrimary,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 22,
                      color: context.clrTextSecondary,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),

            // ── Priority ──────────────────────────────────────────────────
            const _SectionHeading('Priority'),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: context.clrSurfaceSubtle,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _PrioritySegment(
                      label: 'Low',
                      icon: Icons.arrow_downward_rounded,
                      selected: _priority == TaskPriority.low,
                      iconColor: AppColors.success,
                      selectedBg: AppColors.successSoft,
                      selectedText: AppColors.success,
                      onTap: () =>
                          setState(() => _priority = TaskPriority.low),
                    ),
                  ),
                  Expanded(
                    child: _PrioritySegment(
                      label: 'Medium',
                      icon: Icons.drag_handle_rounded,
                      selected: _priority == TaskPriority.medium,
                      iconColor: const Color(0xFFD97706),
                      selectedBg: const Color(0xFFFFF0D4),
                      selectedText: const Color(0xFFB45309),
                      onTap: () =>
                          setState(() => _priority = TaskPriority.medium),
                    ),
                  ),
                  Expanded(
                    child: _PrioritySegment(
                      label: 'High',
                      icon: Icons.arrow_upward_rounded,
                      selected: _priority == TaskPriority.high,
                      iconColor: AppColors.danger,
                      selectedBg: AppColors.dangerSoft,
                      selectedText: AppColors.danger,
                      onTap: () =>
                          setState(() => _priority = TaskPriority.high),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ── Category ──────────────────────────────────────────────────
            const _SectionHeading('Category'),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: TaskCategory.values.map((cat) {
                final selected = _category == cat;
                final icon = cat == TaskCategory.business
                    ? Icons.work_outline_rounded
                    : Icons.person_outline_rounded;
                return _CategoryChip(
                  label: cat.label,
                  icon: icon,
                  selected: selected,
                  onTap: () => setState(() => _category = cat),
                );
              }).toList(),
            ),
            const SizedBox(height: 20),

            // ── Details grouped card (Notes / Reminder / Repeat) ──────────
            Container(
              decoration: BoxDecoration(
                color: context.clrSurfaceSubtle.withValues(alpha: 0.65),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.clrBorder),
              ),
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.description_outlined,
                    label: 'Notes:',
                    value: _descController.text.trim().isEmpty
                        ? 'Add a note'
                        : _descController.text.trim(),
                    onTap: () =>
                        setState(() => _editingNotes = !_editingNotes),
                  ),
                  if (_editingNotes)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      child: TextFormField(
                        controller: _descController,
                        maxLines: 3,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          hintText: 'Add any additional details…',
                          filled: true,
                          fillColor: context.clrSurface,
                          contentPadding: const EdgeInsets.all(12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: context.clrBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: context.clrBorder),
                          ),
                        ),
                      ),
                    ),
                  Divider(height: 1, indent: 14, endIndent: 14, color: context.clrBorder),
                  _DetailRow(
                    icon: Icons.notifications_none_rounded,
                    label: 'Reminder:',
                    value: _reminderShortLabel(_reminder),
                    onTap: _pickReminder,
                  ),
                  Divider(height: 1, indent: 14, endIndent: 14, color: context.clrBorder),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _isAlarm
                              ? Icons.alarm_on_rounded
                              : Icons.alarm_outlined,
                          size: 20,
                          color: _isAlarm
                              ? context.clrPrimary
                              : context.clrTextPrimary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Ring like alarm',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: context.clrTextPrimary,
                                ),
                              ),
                              Text(
                                _isAlarm
                                    ? 'Rings continuously until dismissed'
                                    : 'Standard notification sound',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.clrTextSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value: _isAlarm,
                          onChanged: (val) => setState(() {
                            _isAlarm = val;
                            if (val && _reminder == TaskReminder.none) {
                              _reminder = TaskReminder.atTime;
                            }
                          }),
                          activeThumbColor: Colors.white,
                          activeTrackColor: context.clrPrimary,
                          inactiveThumbColor: Colors.white,
                          inactiveTrackColor:
                              context.clrTextMuted.withValues(alpha: 0.45),
                          trackOutlineColor:
                              WidgetStateProperty.all(Colors.transparent),
                        ),
                      ],
                    ),
                  ),
                  Divider(height: 1, indent: 14, endIndent: 14, color: context.clrBorder),
                  _DetailRow(
                    icon: Icons.repeat_rounded,
                    label: 'Repeat:',
                    value: _recurrenceShortLabel(_recurrence),
                    onTap: _pickRecurrence,
                  ),
                ],
              ),
            ),

            // ── Task history (edit mode) ──────────────────────────────────
            if (existing != null && existing.history.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: context.clrSurfaceSubtle,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Original due date: '
                      '${DateFormat('MMM d, yyyy').format(existing.originalDueDate)}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: context.clrTextPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...existing.history.reversed.take(4).map(
                          (h) => Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '• ${h.action}',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: context.clrTextSecondary,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 20),

            // ── Submit button ─────────────────────────────────────────────
            FilledButton(
              onPressed: _saving ? null : _save,
              style: FilledButton.styleFrom(
                backgroundColor: context.clrPrimary,
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(_isEditing ? 'Save Changes' : 'Add Task'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = widget.store.now;
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null) setState(() => _selectedDate = dateOnly(picked));
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) setState(() => _selectedTime = picked);
  }

  Future<void> _pickReminder() async {
    final chosen = await _showOptionSheet<TaskReminder>(
      title: 'Reminder',
      values: TaskReminder.values,
      selected: _reminder,
      labelOf: (r) => r.label,
    );
    if (chosen != null) setState(() => _reminder = chosen);
  }

  Future<void> _pickRecurrence() async {
    final chosen = await _showOptionSheet<TaskRecurrence>(
      title: 'Repeat',
      values: TaskRecurrence.values,
      selected: _recurrence,
      labelOf: (r) => r == TaskRecurrence.none ? 'Never' : r.label,
    );
    if (chosen != null) setState(() => _recurrence = chosen);
  }

  Future<T?> _showOptionSheet<T>({
    required String title,
    required List<T> values,
    required T selected,
    required String Function(T) labelOf,
  }) {
    return showModalBottomSheet<T>(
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
                  title,
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              ...values.map((v) {
                final active = v == selected;
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  title: Text(
                    labelOf(v),
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? ctx.clrPrimary : ctx.clrTextPrimary,
                    ),
                  ),
                  trailing: active
                      ? Icon(Icons.check_rounded, color: ctx.clrPrimary)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(v),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _deleteTask() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete task?'),
        content: Text(
          '"${widget.existingTask!.title}" will be permanently deleted.',
        ),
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
    if (confirmed == true) {
      await widget.store.deleteTask(widget.existingTask!.id);
      if (mounted) {
        FocusScope.of(context).unfocus();
        Navigator.of(context).pop();
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final dueDate = DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
        _selectedTime.hour,
        _selectedTime.minute,
      );

      final existing = widget.existingTask;
      if (existing != null) {
        await widget.store.updateTask(
          existing.copyWith(
            title: _titleController.text.trim(),
            dueDate: dueDate,
            priority: _priority,
            category: _category,
            description: _descController.text.trim(),
            reminder: _reminder,
            isAlarm: _isAlarm,
            recurrence: _recurrence,
          ),
        );
      } else {
        await widget.store.addTask(
          title: _titleController.text.trim(),
          dueDate: dueDate,
          priority: _priority,
          category: _category,
          description: _descController.text.trim(),
          reminder: _reminder,
          isAlarm: _isAlarm,
          recurrence: _recurrence,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ── Reusable editor widgets ───────────────────────────────────────────────

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: context.clrTextPrimary,
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({
    required this.icon,
    required this.color,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final Color color;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: context.clrSurfaceSubtle,
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 19, color: color),
          ),
        ),
      ),
    );
  }
}

class _WhenChip extends StatelessWidget {
  const _WhenChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.clrPrimary : context.clrSurfaceSubtle,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : context.clrTextPrimary,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : context.clrTextPrimary,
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

class _PrioritySegment extends StatelessWidget {
  const _PrioritySegment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.iconColor,
    required this.selectedBg,
    required this.selectedText,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final Color iconColor;
  final Color selectedBg;
  final Color selectedText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? selectedBg : Colors.transparent,
      borderRadius: BorderRadius.circular(11),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 17, color: iconColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? selectedText : context.clrTextPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? context.clrPrimarySoft : context.clrSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? context.clrPrimary : context.clrBorder,
          width: selected ? 1.4 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 18,
                color: selected ? context.clrPrimary : context.clrTextPrimary,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? context.clrPrimary : context.clrTextPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: context.clrTextPrimary),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: context.clrTextPrimary,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w400,
                  color: context.clrTextSecondary,
                ),
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: context.clrTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
