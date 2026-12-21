import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

Future<void> showTaskEditor({
  required BuildContext context,
  required TaskStore store,
  TodoTask? existingTask,
  DateTime? initialDate,
}) {
  final isWide = MediaQuery.sizeOf(context).width >= 640;
  if (isWide) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: _TaskEditorBody(
            store: store,
            existingTask: existingTask,
            initialDate: initialDate,
          ),
        ),
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => DraggableScrollableSheet(
      initialChildSize: 0.9,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: BoxDecoration(
          color: context.clrSurface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(20),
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
            scrollController: scrollController,
          ),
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
    this.scrollController,
  });

  final TaskStore store;
  final TodoTask? existingTask;
  final DateTime? initialDate;
  final ScrollController? scrollController;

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
  late TaskRecurrence _recurrence;
  bool _showOptional = false;
  bool _saving = false;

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
      _recurrence = existing.recurrence;
      _showOptional = existing.description.isNotEmpty ||
          existing.reminder != TaskReminder.none ||
          existing.recurrence != TaskRecurrence.none;
    } else {
      _titleController = TextEditingController();
      _descController = TextEditingController();
      final base = widget.initialDate ?? now;
      _selectedDate = dateOnly(base);
      _selectedTime = TimeOfDay(hour: (now.hour + 1) % 24, minute: 0);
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

  @override
  Widget build(BuildContext context) {
    final existing = widget.existingTask;
    final dateFmt = DateFormat('EEE, MMM d, yyyy').format(_selectedDate);
    final timeFmt = _selectedTime.format(context);

    return SingleChildScrollView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.lg,
        AppTokens.xl,
        AppTokens.xl,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Handle bar (mobile) ─────────────────────────────────────
            if (widget.scrollController != null)
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: context.clrBorder,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

            // ── Header row ──────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing ? 'Edit Task' : 'New Task',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                if (_isEditing)
                  IconButton(
                    tooltip: 'Delete task',
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: context.clrDanger,
                    ),
                    onPressed: _deleteTask,
                  ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.md),

            // ── Task title ───────────────────────────────────────────────
            TextFormField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
              decoration: const InputDecoration(
                labelText: 'Task name',
                hintText: 'e.g. Send weekly report',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a task name';
                }
                return null;
              },
            ),
            const SizedBox(height: AppTokens.md),

            // ── Date & Time ──────────────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: _PickerField(
                    label: 'Date',
                    value: dateFmt,
                    icon: Icons.calendar_today_outlined,
                    onTap: _pickDate,
                  ),
                ),
                const SizedBox(width: AppTokens.sm),
                Expanded(
                  child: _PickerField(
                    label: 'Time',
                    value: timeFmt,
                    icon: Icons.access_time_outlined,
                    onTap: _pickTime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.md),

            // ── Quick reschedule affordance (edit mode) ────────────────────
            if (_isEditing) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Currently due '
                      '${DateFormat('EEE, MMM d, yyyy').format(existing!.dueDate)} '
                      'at ${DateFormat('h:mm a').format(existing.dueDate)}.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppTokens.sm),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: AppTokens.sm,
                  children: [
                    ActionChip(
                      avatar: Icon(
                        Icons.update_rounded,
                        size: 16,
                        color: context.clrPrimary,
                      ),
                      label: const Text('Tomorrow'),
                      onPressed: () => setState(
                        () => _selectedDate = widget.store.tomorrowDate,
                      ),
                    ),
                    ActionChip(
                      avatar: Icon(
                        Icons.today_rounded,
                        size: 16,
                        color: context.clrPrimary,
                      ),
                      label: const Text('Today'),
                      onPressed: () => setState(
                        () => _selectedDate = dateOnly(widget.store.now),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: AppTokens.md),
            ],

            // ── Priority & Category ──────────────────────────────────────
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<TaskPriority>(
                    initialValue: _priority,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Priority'),
                    items: TaskPriority.values
                        .map(
                          (p) => DropdownMenuItem(
                            value: p,
                            child: Text(p.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _priority = val);
                    },
                  ),
                ),
                const SizedBox(width: AppTokens.sm),
                Expanded(
                  child: DropdownButtonFormField<TaskCategory>(
                    initialValue: _category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: TaskCategory.values
                        .map(
                          (c) => DropdownMenuItem(
                            value: c,
                            child: Text(c.label),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _category = val);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),

            // ── Optional toggle ──────────────────────────────────────────
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () =>
                    setState(() => _showOptional = !_showOptional),
                icon: Icon(
                  _showOptional
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                ),
                label: Text(
                  _showOptional
                      ? 'Hide details'
                      : 'Add notes, reminder or repeat',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ),

            // ── Optional fields ──────────────────────────────────────────
            if (_showOptional) ...[
              const SizedBox(height: 4),
              TextFormField(
                controller: _descController,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Notes (optional)',
                  hintText: 'Add any additional details…',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppTokens.md),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<TaskReminder>(
                      initialValue: _reminder,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'Reminder'),
                      items: TaskReminder.values
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(
                                r.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _reminder = val);
                      },
                    ),
                  ),
                  const SizedBox(width: AppTokens.sm),
                  Expanded(
                    child: DropdownButtonFormField<TaskRecurrence>(
                      initialValue: _recurrence,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Repeat'),
                      items: TaskRecurrence.values
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(
                                r.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _recurrence = val);
                      },
                    ),
                  ),
                ],
              ),
            ],

            // ── Task history ─────────────────────────────────────────────
            if (existing != null && existing.history.isNotEmpty) ...[
              const SizedBox(height: AppTokens.md),
              Container(
                padding: const EdgeInsets.all(AppTokens.md),
                decoration: BoxDecoration(
                  color: context.clrSurfaceSubtle,
                  borderRadius:
                      BorderRadius.circular(AppTokens.radiusMd),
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
                    const SizedBox(height: 6),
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

            const SizedBox(height: AppTokens.xl),

            // ── Save button ──────────────────────────────────────────────
            FilledButton(
              onPressed: _saving ? null : _save,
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
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) setState(() => _selectedTime = picked);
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
              backgroundColor: context.clrDanger,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.store.deleteTask(widget.existingTask!.id);
      if (mounted) Navigator.of(context).pop();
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
          recurrence: _recurrence,
        );
      }
      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

// ── Picker field ──────────────────────────────────────────────────────────

class _PickerField extends StatelessWidget {
  const _PickerField({
    required this.label,
    required this.value,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: Icon(icon, size: 17, color: context.clrTextSecondary),
        ),
        child: Text(
          value,
          style: const TextStyle(fontSize: 14),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
