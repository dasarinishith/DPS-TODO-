import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';
/// Opens the quick reschedule flow for a single [task].
///
/// Offers: move to tomorrow, pick a custom date, and — when the task is
/// overdue — move to today. Shows a confirmation snackbar with an Undo action
/// that restores the previous due date.
Future<void> showRescheduleOptions({
  required BuildContext context,
  required TaskStore store,
  required TodoTask task,
}) {
  // Resolve theme colours while the calling context is guaranteed active;
  // the sheet builder itself must only use its own context.
  final surface = context.clrSurface;
  final border = context.clrBorder;

  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: surface,
    shape: RoundedRectangleBorder(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
      side: BorderSide(color: border),
    ),
    builder: (sheetContext) => SafeArea(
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
                  color: sheetContext.clrBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Text(
              'Reschedule task',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
            const SizedBox(height: AppTokens.xs),
            Text(
              '"${task.title}" is currently due '
              '${DateFormat('EEE, MMM d').format(task.dueDate)} at '
              '${DateFormat('h:mm a').format(task.dueDate)}.',
              style: Theme.of(sheetContext).textTheme.bodyMedium,
            ),
            const SizedBox(height: AppTokens.lg),
            if (task.isOverdue(store.now))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Icons.today_rounded,
                  color: sheetContext.clrPrimary,
                ),
                title: const Text('Move to today'),
                subtitle: Text(
                  DateFormat('EEEE, MMMM d').format(store.now),
                ),
                onTap: () => _apply(
                  sheetContext,
                  store,
                  task,
                  dateOnly(store.now),
                  'Task moved to today.',
                ),
              ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.update_rounded,
                color: sheetContext.clrPrimary,
              ),
              title: const Text('Move to tomorrow'),
              subtitle: Text(
                DateFormat('EEEE, MMMM d').format(store.tomorrowDate),
              ),
              onTap: () => _apply(
                sheetContext,
                store,
                task,
                store.tomorrowDate,
                'Task moved to tomorrow.',
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.calendar_month_outlined,
                color: sheetContext.clrPrimary,
              ),
              title: const Text('Choose another date…'),
              onTap: () async {
                final now = store.now;
                final picked = await showDatePicker(
                  context: sheetContext,
                  initialDate: store.tomorrowDate,
                  firstDate: DateTime(now.year - 2),
                  lastDate: DateTime(now.year + 5),
                );
                if (picked == null) return;
                if (!sheetContext.mounted) return;
                await _apply(
                  sheetContext,
                  store,
                  task,
                  picked,
                  'Task moved to ${DateFormat('MMM d').format(picked)}.',
                );
              },
            ),
            const SizedBox(height: AppTokens.sm),
          ],
        ),
      ),
    ),
  );
}

Future<void> _apply(
  BuildContext sheetContext,
  TaskStore store,
  TodoTask task,
  DateTime newDate,
  String confirmation,
) async {
  // Capture the root messenger before the sheet route closes, so the
  // confirmation snackbar can safely outlive the sheet's context.
  final messenger = ScaffoldMessenger.maybeOf(sheetContext);

  final previous = await store.rescheduleTask(task.id, newDate);
  if (sheetContext.mounted) Navigator.of(sheetContext).pop();

  if (previous == null || messenger == null) return;

  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(confirmation),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            await store.rescheduleTask(task.id, previous);
          },
        ),
      ),
    );
}
