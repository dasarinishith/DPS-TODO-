import 'package:flutter/material.dart';

import '../models/task.dart';
import '../services/excel_service.dart';
import '../state/task_store.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    required this.store,
  });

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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Excel exported ($msg)')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Export failed: $e')),
        );
      }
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
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('No tasks found in the Excel file')),
          );
        }
        return;
      }
      await widget.store.importTasks(imported);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${imported.length} ${imported.length == 1 ? 'task' : 'tasks'} from Excel',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Import failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear all tasks?'),
        content: const Text(
          'This will permanently delete all tasks stored on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.danger),
            child: const Text('Delete All'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.store.clearAllTasks();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('All tasks deleted')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 88),
      children: [
        Text(
          'Settings',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 4),
        Text(
          'Local storage & Excel sync for DPS TODO.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 20),

        // Notifications
        const _SectionLabel('Notifications'),
        const SizedBox(height: 8),
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              SwitchListTile(
                title: const Text('Task reminders'),
                subtitle: const Text('Notify on your phone when tasks are due'),
                value: store.notificationsEnabled,
                onChanged: store.setNotificationsEnabled,
              ),
              if (store.notificationsEnabled) ...[
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      DropdownButtonFormField<NotificationScope>(
                        initialValue: store.notificationScope,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Remind for',
                        ),
                        items: NotificationScope.values
                            .map(
                              (s) => DropdownMenuItem(
                                value: s,
                                child: Text(s.label),
                              ),
                            )
                            .toList(),
                        onChanged: (val) {
                          if (val != null) store.setNotificationScope(val);
                        },
                      ),
                      if (store.notificationScope ==
                          NotificationScope.allTasks) ...[
                        const SizedBox(height: 12),
                        DropdownButtonFormField<TaskReminder>(
                          initialValue: store.defaultReminderTime,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Default reminder time',
                          ),
                          items: TaskReminder.values
                              .where((r) => r != TaskReminder.none)
                              .map(
                                (r) => DropdownMenuItem(
                                  value: r,
                                  child: Text(r.label),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val != null) store.setDefaultReminderTime(val);
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Excel Sync
        const _SectionLabel('Excel Sheet (.xlsx)'),
        const SizedBox(height: 8),
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                leading: const Icon(
                  Icons.file_download_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Export tasks to Excel'),
                subtitle: Text(
                  'Save or share ${store.tasks.length} ${store.tasks.length == 1 ? 'task' : 'tasks'} as .xlsx',
                ),
                trailing: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _busy ? null : _exportExcel,
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(
                  Icons.file_upload_outlined,
                  color: AppColors.primary,
                ),
                title: const Text('Import tasks from Excel'),
                subtitle: const Text('Load tasks from an .xlsx spreadsheet'),
                trailing: const Icon(Icons.chevron_right),
                onTap: _busy ? null : _importExcel,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Task Defaults
        const _SectionLabel('Task Defaults'),
        const SizedBox(height: 8),
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                title: const Text('Default category'),
                subtitle: Text(store.defaultCategory.label),
                trailing: DropdownButton<TaskCategory>(
                  value: store.defaultCategory,
                  underline: const SizedBox.shrink(),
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
              const Divider(height: 1),
              ListTile(
                title: const Text('Default priority'),
                subtitle: Text(store.defaultPriority.label),
                trailing: DropdownButton<TaskPriority>(
                  value: store.defaultPriority,
                  underline: const SizedBox.shrink(),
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
              const Divider(height: 1),
              SwitchListTile(
                title: const Text('Show completed tasks on Home'),
                subtitle: const Text('Keep finished tasks visible below today'),
                value: store.showCompletedOnHome,
                onChanged: store.setShowCompletedOnHome,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // Local Data
        const _SectionLabel('Local Data'),
        const SizedBox(height: 8),
        Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: const BorderSide(color: AppColors.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              ListTile(
                title: const Text('Clear completed tasks'),
                subtitle: const Text('Remove finished tasks from this device'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  await store.clearCompleted();
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Completed tasks cleared')),
                    );
                  }
                },
              ),
              const Divider(height: 1),
              ListTile(
                title: const Text(
                  'Clear all tasks',
                  style: TextStyle(color: AppColors.danger),
                ),
                subtitle: const Text('Delete all tasks saved on this device'),
                trailing: const Icon(
                  Icons.delete_outline,
                  color: AppColors.danger,
                ),
                onTap: _confirmClearAll,
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),

        // About
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              ClipOval(
                child: Image.asset(
                  'assets/images/app_logo.jpg',
                  width: 36,
                  height: 36,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DPS TODO',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'Saved locally on device · No login required',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Text(
                'v1.0.0',
                style: TextStyle(
                  fontSize: 13,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.textMuted,
      ),
    );
  }
}
