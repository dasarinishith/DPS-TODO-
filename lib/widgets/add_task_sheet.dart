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
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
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
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (context) => Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: _TaskEditorBody(
        store: store,
        existingTask: existingTask,
        initialDate: initialDate,
      ),
    ),
  );
}

class _TaskEditorBody extends StatefulWidget {
  const _TaskEditorBody({
    required this.store,
    this.existingTask,
    this.initialDate,
  });

  final TaskStore store;
  final TodoTask? existingTask;
  final DateTime? initialDate;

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
      final baseDate = widget.initialDate ?? now;
      _selectedDate = dateOnly(baseDate);
      final nextHour = (now.hour + 1) % 24;
      _selectedTime = TimeOfDay(hour: nextHour, minute: 0);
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
    final dateFmt = DateFormat('EEE, MMM d, yyyy').format(_selectedDate);
    final timeFmt = _selectedTime.format(context);
    final existing = widget.existingTask;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
                    icon: const Icon(
                      Icons.delete_outline,
                      color: AppColors.danger,
                    ),
                    onPressed: () async {
                      await widget.store.deleteTask(existing!.id);
                      if (context.mounted) Navigator.of(context).pop();
                    },
                  ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Task Name
            TextFormField(
              controller: _titleController,
              autofocus: !_isEditing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Task name',
                hintText: 'e.g., Send weekly report',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter a task name';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),

            // Date & Time row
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
                const SizedBox(width: 10),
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
            const SizedBox(height: 14),

            // Priority & Category row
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
                const SizedBox(width: 10),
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
            const SizedBox(height: 8),

            // Optional fields toggle
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _showOptional = !_showOptional),
                icon: Icon(
                  _showOptional
                      ? Icons.keyboard_arrow_up
                      : Icons.keyboard_arrow_down,
                  size: 18,
                ),
                label: Text(
                  _showOptional
                      ? 'Hide optional details'
                      : 'Add notes, reminder or repeat',
                ),
              ),
            ),

            if (_showOptional) ...[
              const SizedBox(height: 6),
              TextFormField(
                controller: _descController,
                maxLines: 2,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  hintText: 'Add brief notes...',
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<TaskReminder>(
                      initialValue: _reminder,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Reminder'),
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
                  const SizedBox(width: 10),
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

            // Preserved original due date & task history when inspecting existing task
            if (existing != null && existing.history.isNotEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Original due date: ${DateFormat('MMM d, yyyy').format(existing.originalDueDate)}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    ...existing.history.reversed.take(4).map(
                          (h) => Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              '• ${h.action}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 18),
            FilledButton(
              onPressed: _save,
              child: Text(_isEditing ? 'Save Changes' : 'Add Task'),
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
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedTime,
    );
    if (picked != null) {
      setState(() => _selectedTime = picked);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;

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
  }
}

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
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          suffixIcon: Icon(icon, size: 18, color: AppColors.textSecondary),
        ),
        child: Text(
          value,
          style: const TextStyle(
            fontSize: 14,
            color: AppColors.textPrimary,
          ),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
