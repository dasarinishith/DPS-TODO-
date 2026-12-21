import 'package:flutter/material.dart';

import '../models/task.dart';
import '../services/excel_service.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.store});
  final TaskStore store;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  Future<void> _exportExcel() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final msg = await ExcelService.exportTasks(widget.store.tasks);
      _showSnack('Excel exported ($msg)');
    } catch (e) {
      _showSnack('Export failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importExcel() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final imported = await ExcelService.importTasks(widget.store.now);
      if (imported == null) return;
      if (imported.isEmpty) {
        _showSnack('No tasks found in the Excel file');
        return;
      }
      await widget.store.importTasks(imported);
      _showSnack(
        'Imported ${imported.length} '
        '${imported.length == 1 ? 'task' : 'tasks'} from Excel',
      );
    } catch (e) {
      _showSnack('Import failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmClearCompleted() async {
    final confirmed = await _showConfirm(
      title: 'Clear completed tasks?',
      message: 'All completed tasks will be permanently removed from this device.',
      action: 'Clear',
    );
    if (confirmed == true) {
      await widget.store.clearCompleted();
      _showSnack('Completed tasks cleared');
    }
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await _showConfirm(
      title: 'Clear all tasks?',
      message:
          'This will permanently delete every task stored on this device.',
      action: 'Delete All',
      destructive: true,
    );
    if (confirmed == true) {
      await widget.store.clearAllTasks();
      _showSnack('All tasks deleted');
    }
  }

  Future<bool?> _showConfirm({
    required String title,
    required String message,
    required String action,
    bool destructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: context.clrDanger,
                  )
                : null,
            child: Text(action),
          ),
        ],
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _editName() async {
    final controller =
        TextEditingController(text: widget.store.userName);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your name'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(
            labelText: 'Name (optional)',
            hintText: 'e.g. Alex',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) {
      await widget.store.setUserName(result);
    }
    controller.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppTokens.xl,
        AppTokens.xl,
        AppTokens.xl,
        100,
      ),
      children: [
        Text(
          'Settings',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Preferences, notifications and data.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: AppTokens.xl),

        // â”€â”€ Appearance â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        const _SectionLabel('Appearance'),
        const SizedBox(height: AppTokens.sm),
        _Card(
          children: [
            ListTile(
              title: const Text('Your name'),
              subtitle: Text(
                store.userName.isEmpty ? 'Not set' : store.userName,
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _editName,
            ),
            const _Divider(),
            ListTile(
              title: const Text('Theme'),
              subtitle: Text(store.themePreference.label),
              trailing: DropdownButton<ThemePreference>(
                value: store.themePreference,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                items: ThemePreference.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.label),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) store.setThemePreference(val);
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: AppTokens.xxl),

        // â”€â”€ Notifications â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        const _SectionLabel('Notifications'),
        const SizedBox(height: AppTokens.sm),
        _Card(
          children: [
            SwitchListTile(
              title: const Text('Task reminders'),
              subtitle: const Text(
                'Receive notifications when tasks are due',
              ),
              value: store.notificationsEnabled,
              onChanged: store.setNotificationsEnabled,
            ),
            if (store.notificationsEnabled) ...[
              const _Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DropdownRow<NotificationScope>(
                      label: 'Remind for',
                      value: store.notificationScope,
                      items: NotificationScope.values,
                      labelOf: (s) => s.label,
                      onChanged: store.setNotificationScope,
                    ),
                    if (store.notificationScope ==
                        NotificationScope.allTasks) ...[
                      const SizedBox(height: 10),
                      _DropdownRow<TaskReminder>(
                        label: 'Default reminder',
                        value: store.defaultReminderTime,
                        items: TaskReminder.values
                            .where((r) => r != TaskReminder.none)
                            .toList(),
                        labelOf: (r) => r.label,
                        onChanged: store.setDefaultReminderTime,
                      ),
                    ],
                  ],
                ),
              ),
              const _Divider(),
              Padding(
                padding: const EdgeInsets.all(AppTokens.md),
                child: Container(
                  padding: const EdgeInsets.all(AppTokens.md),
                  decoration: BoxDecoration(
                    color: context.clrPrimarySoft,
                    borderRadius:
                        BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(color: context.clrPrimaryBorder),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 16,
                        color: context.clrPrimary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'If notifications don\'t appear, check that the app '
                          'has notification permission in your device Settings.',
                          style: TextStyle(
                            fontSize: 12,
                            color: context.clrPrimary,
                            height: 1.4,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: AppTokens.xxl),

        // â”€â”€ Task defaults â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        const _SectionLabel('Task Defaults'),
        const SizedBox(height: AppTokens.sm),
        _Card(
          children: [
            ListTile(
              title: const Text('Default category'),
              trailing: DropdownButton<TaskCategory>(
                value: store.defaultCategory,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                items: TaskCategory.values
                    .map(
                      (c) => DropdownMenuItem(
                        value: c,
                        child: Text(c.label),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) store.setDefaultCategory(val);
                },
              ),
            ),
            const _Divider(),
            ListTile(
              title: const Text('Default priority'),
              trailing: DropdownButton<TaskPriority>(
                value: store.defaultPriority,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                items: TaskPriority.values
                    .map(
                      (p) => DropdownMenuItem(
                        value: p,
                        child: Text(p.label),
                      ),
                    )
                    .toList(),
                onChanged: (val) {
                  if (val != null) store.setDefaultPriority(val);
                },
              ),
            ),
            const _Divider(),
            SwitchListTile(
              title: const Text('Show completed tasks on Home'),
              subtitle: const Text(
                'Keep finished tasks visible below today\'s list',
              ),
              value: store.showCompletedOnHome,
              onChanged: store.setShowCompletedOnHome,
            ),
          ],
        ),
        const SizedBox(height: AppTokens.xxl),

        // â”€â”€ Data management â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        const _SectionLabel('Data Management'),
        const SizedBox(height: AppTokens.sm),
        _Card(
          children: [
            ListTile(
              leading: Icon(
                Icons.file_download_outlined,
                color: context.clrPrimary,
              ),
              title: const Text('Export tasks to Excel'),
              subtitle: Text(
                'Save or share ${store.tasks.length} '
                '${store.tasks.length == 1 ? 'task' : 'tasks'} as .xlsx',
              ),
              trailing: _busy
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: context.clrPrimary,
                      ),
                    )
                  : const Icon(Icons.chevron_right_rounded),
              onTap: _busy ? null : _exportExcel,
            ),
            const _Divider(),
            ListTile(
              leading: Icon(
                Icons.file_upload_outlined,
                color: context.clrPrimary,
              ),
              title: const Text('Import tasks from Excel'),
              subtitle: const Text('Load tasks from an .xlsx spreadsheet'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _busy ? null : _importExcel,
            ),
            const _Divider(),
            ListTile(
              leading: Icon(
                Icons.check_circle_outline_rounded,
                color: context.clrSuccess,
              ),
              title: const Text('Clear completed tasks'),
              subtitle: const Text(
                'Remove all finished tasks from this device',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _confirmClearCompleted,
            ),
            const _Divider(),
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: context.clrDanger,
              ),
              title: Text(
                'Clear all tasks',
                style: TextStyle(color: context.clrDanger),
              ),
              subtitle: const Text('Permanently delete all stored tasks'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                color: context.clrDanger,
              ),
              onTap: _confirmClearAll,
            ),
          ],
        ),
        const SizedBox(height: AppTokens.xxl),

        // â”€â”€ About â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
        Container(
          padding: const EdgeInsets.all(AppTokens.lg),
          decoration: BoxDecoration(
            color: context.clrSurface,
            borderRadius: BorderRadius.circular(AppTokens.radiusLg),
            border: Border.all(color: context.clrBorder),
          ),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/images/app_logo.jpg',
                  width: 40,
                  height: 40,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DPS TODO',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Saved locally Â· No login required',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Text(
                'v1.1.0',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// â”€â”€ Shared widgets â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: context.clrTextMuted,
        letterSpacing: 0.5,
      ),
    );
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: context.clrSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        side: BorderSide(color: context.clrBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: children),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();
  @override
  Widget build(BuildContext context) {
    return Divider(height: 1, color: context.clrBorder);
  }
}

class _DropdownRow<T> extends StatelessWidget {
  const _DropdownRow({
    required this.label,
    required this.value,
    required this.items,
    required this.labelOf,
    required this.onChanged,
  });

  final String label;
  final T value;
  final List<T> items;
  final String Function(T) labelOf;
  final void Function(T) onChanged;

  @override
  Widget build(BuildContext context) {
    return DropdownButtonFormField<T>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: items
          .map(
            (item) => DropdownMenuItem<T>(
              value: item,
              child: Text(labelOf(item)),
            ),
          )
          .toList(),
      onChanged: (val) {
        if (val != null) onChanged(val);
      },
    );
  }
}
