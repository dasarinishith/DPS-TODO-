import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Shows a compact floating confirmation with an optional Undo action.
///
/// [onUndo] should be lightweight — typically restoring a previous state.
void showAppSnackBar(
  BuildContext context,
  String message, {
  String undoLabel = 'Undo',
  VoidCallback? onUndo,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        duration: onUndo != null
            ? const Duration(seconds: 5)
            : const Duration(seconds: 2),
        action: onUndo == null
            ? null
            : SnackBarAction(
                label: undoLabel,
                textColor: context.isDark
                    ? AppColors.darkPrimary
                    : AppColors.primary,
                onPressed: onUndo,
              ),
      ),
    );
}
