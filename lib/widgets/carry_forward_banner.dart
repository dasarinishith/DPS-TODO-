import 'package:flutter/material.dart';

import '../state/task_store.dart';
import '../theme/app_theme.dart';
import 'app_snackbar.dart';
import 'carry_forward_review_sheet.dart';

/// Small, once-per-day prompt about unfinished tasks from previous dates.
///
/// Offers three choices and never changes task dates silently:
/// 1. Move all to today.
/// 2. Review individually (bulk selection sheet).
/// 3. Keep their original dates (dismisses the prompt for today).
class CarryForwardBanner extends StatelessWidget {
  const CarryForwardBanner({super.key, required this.store});
  final TaskStore store;

  @override
  Widget build(BuildContext context) {
    if (!store.shouldShowCarryForwardPrompt) {
      return const SizedBox.shrink();
    }

    final overdue = store.allOverdueTasks;
    final yesterdayCount = store.yesterdayUnfinishedTasks.length;
    final olderCount = overdue.length - yesterdayCount;

    final String headline;
    if (yesterdayCount > 0) {
      final noun = yesterdayCount == 1 ? 'task' : 'tasks';
      headline =
          'You have $yesterdayCount unfinished $noun from yesterday.';
    } else {
      final noun = olderCount == 1 ? 'task' : 'tasks';
      headline = 'You have $olderCount overdue $noun from earlier.';
    }

    final warnColor = context.clrWarning;
    final warnSoft = context.clrWarningSoft;
    final warnBorder = context.clrWarningBorder;

    return AnimatedContainer(
      duration: AppTokens.medium,
      decoration: BoxDecoration(
        color: warnSoft,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(color: warnBorder),
      ),
      padding: const EdgeInsets.all(AppTokens.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: warnColor,
                ),
              ),
              const SizedBox(width: AppTokens.sm),
              Expanded(
                child: Text(
                  headline,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: context.clrTextPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppTokens.sm),
          Wrap(
            spacing: AppTokens.sm,
            runSpacing: AppTokens.sm,
            children: [
              _ActionChip(
                label: 'Move all to today',
                isPrimary: true,
                onPressed: () async {
                  final previousDates = await store.moveOverdueToToday();
                  await store.dismissCarryForwardPrompt();
                  if (!context.mounted) return;
                  showAppSnackBar(
                    context,
                    'Moved ${previousDates.length} '
                    '${previousDates.length == 1 ? 'task' : 'tasks'} to today.',
                    onUndo: () async {
                      await store.restoreDueDates(previousDates);
                    },
                  );
                },
              ),
              _ActionChip(
                label: 'Review individually',
                onPressed: () =>
                    showCarryForwardReviewSheet(context: context, store: store),
              ),
              _ActionChip(
                label: 'Keep original dates',
                onPressed: () async {
                  await store.dismissCarryForwardPrompt();
                  if (!context.mounted) return;
                  showAppSnackBar(
                    context,
                    'Left their dates unchanged.',
                  );
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionChip extends StatelessWidget {
  const _ActionChip({
    required this.label,
    required this.onPressed,
    this.isPrimary = false,
  });

  final String label;
  final VoidCallback onPressed;
  final bool isPrimary;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        backgroundColor:
            isPrimary ? context.clrSurface : Colors.transparent,
        foregroundColor:
            isPrimary ? context.clrPrimary : context.clrTextPrimary,
        side: BorderSide(
          color: isPrimary
              ? context.clrPrimaryBorder
              : context.clrWarningBorder,
        ),
        minimumSize: const Size(44, 36),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
        ),
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }
}
