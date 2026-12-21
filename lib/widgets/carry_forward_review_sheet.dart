import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
import 'app_snackbar.dart';

/// Opens the individual carry-forward review sheet.
///
/// Lists unfinished tasks from before today with bulk selection. Selected
/// tasks can be moved to today, tomorrow, or a custom date — or left on their
/// original dates. Undo restores every moved task to its previous due date.
Future<void> showCarryForwardReviewSheet({
  required BuildContext context,
  required TaskStore store,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.clrSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (sheetContext) => _CarryForwardReviewSheet(
      store: store,
      tasks: store.allOverdueTasks,
    ),
  );
}

class _CarryForwardReviewSheet extends StatefulWidget {
  const _CarryForwardReviewSheet({
    required this.store,
    required this.tasks,
  });

  final TaskStore store;
  final List<TodoTask> tasks;

  @override
  State<_CarryForwardReviewSheet> createState() =>
      _CarryForwardReviewSheetState();
}

class _CarryForwardReviewSheetState extends State<_CarryForwardReviewSheet> {
  late final Set<String> _selected;

  @override
  void initState() {
    super.initState();
    // Start with every unfinished task selected for a one-tap bulk move.
    _selected = widget.tasks.map((t) => t.id).toSet();
  }

  bool get _hasSelection => _selected.isNotEmpty;

  Future<void> _applyToSelected(DateTime date, String verb) async {
    final ids = _selected.toList();
    final previousDates = await widget.store.rescheduleTasks(ids, date);
    await widget.store.dismissCarryForwardPrompt();

    if (!mounted) return;
    Navigator.of(context).pop();

    showAppSnackBar(
      context,
      'Moved ${previousDates.length} '
      '${previousDates.length == 1 ? 'task' : 'tasks'} $verb '
      '${DateFormat('MMM d').format(date)}.',
      onUndo: () async {
        await widget.store.restoreDueDates(previousDates);
      },
    );
  }

  Future<void> _pickCustomDate() async {
    final now = widget.store.now;
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.store.tomorrowDate,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 5),
    );
    if (picked == null) return;
    await _applyToSelected(picked, 'to');
  }

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.xl,
          AppTokens.lg,
          AppTokens.xl,
          AppTokens.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppTokens.md),
                decoration: BoxDecoration(
                  color: context.clrBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Review unfinished tasks',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                TextButton(
                  onPressed: () {
                    setState(() {
                      if (_hasSelection) {
                        _selected.clear();
                      } else {
                        _selected.addAll(
                          widget.tasks.map((t) => t.id),
                        );
                      }
                    });
                  },
                  child: Text(_hasSelection ? 'Deselect all' : 'Select all'),
                ),
              ],
            ),
            const SizedBox(height: AppTokens.sm),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: widget.tasks.map((task) {
                  final checked = _selected.contains(task.id);
                  return CheckboxListTile(
                    value: checked,
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(task.title),
                    subtitle: Text(
                      'Due ${DateFormat('EEE, MMM d').format(task.dueDate)} · '
                      '${task.category.label}',
                    ),
                    onChanged: (value) {
                      setState(() {
                        if (value ?? false) {
                          _selected.add(task.id);
                        } else {
                          _selected.remove(task.id);
                        }
                      });
                    },
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: AppTokens.md),
            Wrap(
              spacing: AppTokens.sm,
              runSpacing: AppTokens.sm,
              children: [
                FilledButton(
                  onPressed: _hasSelection
                      ? () => _applyToSelected(dateOnly(widget.store.now), 'to')
                      : null,
                  child: const Text('Move to today'),
                ),
                OutlinedButton(
                  onPressed: _hasSelection
                      ? () =>
                          _applyToSelected(widget.store.tomorrowDate, 'to')
                      : null,
                  child: const Text('Tomorrow'),
                ),
                OutlinedButton(
                  onPressed: _hasSelection ? _pickCustomDate : null,
                  child: const Text('Pick date…'),
                ),
                OutlinedButton(
                  onPressed: () async {
                    await widget.store.dismissCarryForwardPrompt();
                    if (context.mounted) Navigator.of(context).pop();
                  },
                  child: const Text('Keep original dates'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
