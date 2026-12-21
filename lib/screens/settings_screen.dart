import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../services/excel_service.dart';
import '../services/sync_service.dart';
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
      final result = await ExcelService.importTasks(widget.store.now);
      if (result == null) return;
      if (result.tasks.isEmpty && result.skippedRows.isEmpty) {
        _showSnack('No tasks found in the Excel file');
        return;
      }
      final summary = await widget.store.importTasks(result.tasks);
      final parts = <String>[];
      if (summary.added > 0) {
        parts.add(
          'Added ${summary.added} '
          '${summary.added == 1 ? 'task' : 'tasks'}',
        );
      }
      if (summary.updated > 0) {
        parts.add(
          'Updated ${summary.updated} '
          '${summary.updated == 1 ? 'task' : 'tasks'}',
        );
      }
      if (result.skippedRows.isNotEmpty) {
        final skippedCount = result.skippedRows.length;
        final preview = result.skippedRows
            .take(2)
            .map((r) => 'row ${r.rowNumber}: ${r.reason}')
            .join('; ');
        parts.add(
          'Skipped $skippedCount '
          '${skippedCount == 1 ? 'row' : 'rows'} ($preview)',
        );
      }
      _showSnack(
        parts.isEmpty ? 'No tasks found in the Excel file' : parts.join(' · '),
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
      message:
          'All completed tasks will be permanently removed from this device.',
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
      message: 'This will permanently delete every task stored on this device.',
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
                ? FilledButton.styleFrom(backgroundColor: ctx.clrDanger)
                : null,
            child: Text(action),
          ),
        ],
      ),
    );
  }

  Future<T?> _showPicker<T>({
    required String title,
    required List<T> items,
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
              ...items.map((item) {
                final active = item == selected;
                return ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  title: Text(
                    labelOf(item),
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                      color: active ? ctx.clrPrimary : ctx.clrTextPrimary,
                    ),
                  ),
                  trailing: active
                      ? Icon(Icons.check_rounded, color: ctx.clrPrimary)
                      : null,
                  onTap: () => Navigator.of(ctx).pop(item),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  void _showSnack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _editName() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: 'Your name',
        labelText: 'Name (optional)',
        hintText: 'e.g. Alex',
        initialValue: widget.store.userName,
        textCapitalization: TextCapitalization.words,
      ),
    );
    if (result != null) {
      await widget.store.setUserName(result);
    }
  }

  Future<void> _testSyncConnection() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await widget.store.testSyncConnection();
      _showSnack(
        result.ok
            ? 'Connection successful'
            : (result.errorMessage ?? 'Connection failed'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editSyncUrl() async {
    if (_busy) return;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => _TextInputDialog(
        title: 'Google Apps Script URL',
        labelText: 'HTTPS Web App URL',
        hintText: 'https://script.google.com/macros/s/…/exec',
        initialValue: widget.store.syncService.webAppUrl,
      ),
    );
    if (value == null) return;

    setState(() => _busy = true);
    try {
      await widget.store.configureSync(url: value);
      _showSnack(value.trim().isEmpty ? 'Sync URL cleared' : 'Sync URL saved');
    } on FormatException {
      _showSnack('Enter a valid HTTPS Google Apps Script URL.');
    } catch (_) {
      _showSnack('Unable to save sync settings.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editSyncToken() async {
    if (_busy) return;
    final value = await showDialog<String>(
      context: context,
      builder: (_) => const _TextInputDialog(
        title: 'Google Apps Script token',
        labelText: 'Secret token',
        hintText: 'Leave empty to remove the saved token',
        obscureText: true,
      ),
    );
    if (value == null) return;

    setState(() => _busy = true);
    try {
      await widget.store.configureSync(
        url: widget.store.syncService.webAppUrl,
        token: value,
      );
      _showSnack(
        value.trim().isEmpty ? 'Sync token removed' : 'Sync token saved',
      );
    } catch (_) {
      _showSnack('Unable to save sync settings.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result = await widget.store.syncNow();
      if (result.ok) {
        _showSnack(
          'Synced · pushed ${result.pushed}, pulled ${result.pulled}'
          '${result.conflicts > 0 ? ', ${result.conflicts} resolved' : ''}',
        );
      } else {
        _showSnack(result.errorMessage ?? 'Sync failed');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _formatLastSynced(DateTime? dt) {
    if (dt == null) return 'Never';
    return DateFormat('MMM d, h:mm a').format(dt);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppTokens.xl,
          AppTokens.sm,
          AppTokens.xl,
          116,
        ),
        children: [
          // ── Brand row (mobile; desktop shows it in sidebar) ────────────
          if (!isDesktop)
            Padding(
              padding: const EdgeInsets.only(top: 4, bottom: 18),
              child: Row(
                children: [
                  ClipOval(
                    child: Image.asset(
                      'assets/images/app_logo.jpg',
                      width: 34,
                      height: 34,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'DPS TODO',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                      color: context.clrTextPrimary,
                    ),
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: AppTokens.sm),

          // ── Heading ────────────────────────────────────────────────────
          Text(
            'Settings',
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.7,
              color: context.clrTextPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Preferences, notifications and data.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 14.5,
              color: context.clrTextSecondary,
            ),
          ),
          const SizedBox(height: AppTokens.lg),

          // ── Profile card ───────────────────────────────────────────────
          _SurfaceCard(
            child: InkWell(
              onTap: _editName,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 16,
                ),
                child: Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        'assets/images/app_logo.jpg',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            store.userName.isEmpty
                                ? 'Your name'
                                : store.userName,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: context.clrTextPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            store.userName.isEmpty
                                ? 'Tap to set up'
                                : 'Tap to edit',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: context.clrTextSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: context.clrTextSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── Appearance ─────────────────────────────────────────────────
          const _SectionHeading('Appearance'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const _IconBadge(icon: Icons.palette_outlined),
                  const SizedBox(width: 12),
                  Text(
                    'Theme',
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                      color: context.clrTextPrimary,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _ThemeSegmentedControl(
                      selected: store.themePreference,
                      onChanged: store.setThemePreference,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── Notifications ──────────────────────────────────────────────
          const _SectionHeading('Notifications'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      const _IconBadge(icon: Icons.notifications_none_rounded),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Task reminders',
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: context.clrTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              store.notificationPermissionDenied
                                  ? 'Permission denied — enable in device Settings'
                                  : 'Get notified when tasks are due',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: store.notificationPermissionDenied
                                    ? context.clrDanger
                                    : context.clrTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _TealSwitch(
                        value: store.notificationsEnabled,
                        onChanged: store.setNotificationsEnabled,
                      ),
                    ],
                  ),
                ),
                if (store.notificationPermissionDenied) ...[
                  const _RowDivider(),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: context.clrDanger.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: context.clrDanger.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.notifications_off_outlined,
                            size: 16,
                            color: context.clrDanger,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Notification permission was denied. Enable it '
                              'in your device Settings to receive reminders.',
                              style: TextStyle(
                                fontSize: 12,
                                color: context.clrDanger,
                                height: 1.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (store.notificationsEnabled) ...[
                  const _RowDivider(),
                  _SettingsValueRow(
                    icon: Icons.calendar_today_outlined,
                    title: 'Remind for',
                    value: store.notificationScope.label,
                    onTap: () async {
                      final chosen = await _showPicker<NotificationScope>(
                        title: 'Remind for',
                        items: NotificationScope.values,
                        selected: store.notificationScope,
                        labelOf: (s) => s.label,
                      );
                      if (chosen != null) {
                        await store.setNotificationScope(chosen);
                      }
                    },
                  ),
                  if (store.notificationScope ==
                      NotificationScope.allTasks) ...[
                    const _RowDivider(),
                    _SettingsValueRow(
                      icon: Icons.access_time_rounded,
                      title: 'Default reminder',
                      value: store.defaultReminderTime.label,
                      onTap: () async {
                        final chosen = await _showPicker<TaskReminder>(
                          title: 'Default reminder',
                          items: TaskReminder.values
                              .where((r) => r != TaskReminder.none)
                              .toList(),
                          selected: store.defaultReminderTime,
                          labelOf: (r) => r.label,
                        );
                        if (chosen != null) {
                          await store.setDefaultReminderTime(chosen);
                        }
                      },
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: context.clrTextSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Not getting notifications? Check permission in device Settings.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.clrTextSecondary,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── Task defaults ──────────────────────────────────────────────
          const _SectionHeading('Task Defaults'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            child: Column(
              children: [
                _SettingsValueRow(
                  icon: Icons.label_outline_rounded,
                  title: 'Default category',
                  value: store.defaultCategory.label,
                  onTap: () async {
                    final chosen = await _showPicker<TaskCategory>(
                      title: 'Default category',
                      items: TaskCategory.values,
                      selected: store.defaultCategory,
                      labelOf: (c) => c.label,
                    );
                    if (chosen != null) {
                      await store.setDefaultCategory(chosen);
                    }
                  },
                ),
                const _RowDivider(),
                _SettingsValueRow(
                  icon: Icons.flag_outlined,
                  title: 'Default priority',
                  value: store.defaultPriority.label,
                  onTap: () async {
                    final chosen = await _showPicker<TaskPriority>(
                      title: 'Default priority',
                      items: TaskPriority.values,
                      selected: store.defaultPriority,
                      labelOf: (p) => p.label,
                    );
                    if (chosen != null) {
                      await store.setDefaultPriority(chosen);
                    }
                  },
                ),
                const _RowDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      const _IconBadge(icon: Icons.visibility_outlined),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Show completed on Home',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.clrTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              "Keep finished tasks below today's list",
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.clrTextSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _TealSwitch(
                        value: store.showCompletedOnHome,
                        onChanged: store.setShowCompletedOnHome,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── Google Sheets Sync ─────────────────────────────────────────
          const _SectionHeading('Google Sheets Sync'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            child: Column(
              children: [
                _SettingsValueRow(
                  icon: Icons.link_rounded,
                  title: 'Apps Script URL',
                  value: SyncService.isValidWebAppUrl(
                    store.syncService.webAppUrl,
                  )
                      ? 'Configured'
                      : 'Not set',
                  onTap: _editSyncUrl,
                ),
                const _RowDivider(),
                _SettingsValueRow(
                  icon: Icons.key_rounded,
                  title: 'Secret token',
                  value: store.syncService.hasToken
                      ? 'Saved securely'
                      : 'Not set',
                  onTap: _editSyncToken,
                ),
                const _RowDivider(),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      _IconBadge(
                        icon:
                            store.syncService.status == SyncStatus.error ||
                                store.syncService.status == SyncStatus.offline
                            ? Icons.cloud_off_outlined
                            : Icons.cloud_done_outlined,
                        color: store.syncService.status == SyncStatus.error
                            ? context.clrDanger
                            : (store.syncService.status == SyncStatus.offline
                                  ? AppColors.warning
                                  : context.clrPrimary),
                        backgroundColor:
                            store.syncService.status == SyncStatus.error
                            ? context.clrDangerSoft
                            : (store.syncService.status == SyncStatus.offline
                                  ? AppColors.warningSoft
                                  : context.clrPrimarySoft),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              store.syncService.status.label,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: context.clrTextPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Last synced: '
                              '${_formatLastSynced(store.syncService.lastSyncedAt)}'
                              '${store.syncService.pendingCount > 0 ? ' · ${store.syncService.pendingCount} pending' : ''}',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: context.clrTextSecondary,
                              ),
                            ),
                            if (store.syncService.lastError != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                store.syncService.lastError!,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: context.clrDanger,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const _RowDivider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _busy ? null : _testSyncConnection,
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          child: const Text('Test connection'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _busy || store.syncService.isSyncing
                              ? null
                              : _syncNow,
                          style: FilledButton.styleFrom(
                            backgroundColor: context.clrPrimary,
                            foregroundColor: Colors.white,
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(11),
                            ),
                          ),
                          icon: store.syncService.isSyncing
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: const Text('Sync now'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── Data Management ────────────────────────────────────────────
          const _SectionHeading('Data Management'),
          const SizedBox(height: AppTokens.sm + 2),
          _SurfaceCard(
            child: Column(
              children: [
                _SettingsActionRow(
                  icon: Icons.file_download_outlined,
                  title: 'Export tasks to Excel',
                  subtitle:
                      'Save or share ${store.tasks.length} '
                      '${store.tasks.length == 1 ? 'task' : 'tasks'} as .xlsx',
                  trailing: _busy
                      ? SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: context.clrPrimary,
                          ),
                        )
                      : null,
                  onTap: _busy ? null : _exportExcel,
                ),
                const _RowDivider(),
                _SettingsActionRow(
                  icon: Icons.file_upload_outlined,
                  title: 'Import tasks from Excel',
                  subtitle: 'Load tasks from an .xlsx spreadsheet',
                  onTap: _busy ? null : _importExcel,
                ),
                const _RowDivider(),
                _SettingsActionRow(
                  icon: Icons.check_circle_outline_rounded,
                  iconColor: context.clrSuccess,
                  iconBg: context.clrSuccessSoft,
                  title: 'Clear completed tasks',
                  subtitle: 'Remove all finished tasks from this device',
                  onTap: _confirmClearCompleted,
                ),
                const _RowDivider(),
                _SettingsActionRow(
                  icon: Icons.delete_outline_rounded,
                  iconColor: context.clrDanger,
                  iconBg: context.clrDangerSoft,
                  title: 'Clear all tasks',
                  titleColor: context.clrDanger,
                  subtitle: 'Permanently delete all stored tasks',
                  onTap: _confirmClearAll,
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTokens.xxl),

          // ── About card ─────────────────────────────────────────────────
          _SurfaceCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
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
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: context.clrTextPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Saved locally · No login required',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: context.clrTextSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'v1.1.1',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      color: context.clrTextMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Shared Settings UI helpers ────────────────────────────────────────────

class _TextInputDialog extends StatefulWidget {
  const _TextInputDialog({
    required this.title,
    required this.labelText,
    required this.hintText,
    this.initialValue = '',
    this.textCapitalization = TextCapitalization.none,
    this.obscureText = false,
  });

  final String title;
  final String labelText;
  final String hintText;
  final String initialValue;
  final TextCapitalization textCapitalization;
  final bool obscureText;

  @override
  State<_TextInputDialog> createState() => _TextInputDialogState();
}

class _TextInputDialogState extends State<_TextInputDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: widget.textCapitalization,
        obscureText: widget.obscureText,
        decoration: InputDecoration(
          labelText: widget.labelText,
          hintText: widget.hintText,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop();
          },
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final value = _controller.text.trim();
            FocusScope.of(context).unfocus();
            Navigator.of(context).pop(value);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 17.5,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: context.clrTextPrimary,
      ),
    );
  }
}

class _SurfaceCard extends StatelessWidget {
  const _SurfaceCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: context.clrSurface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: context.clrBorder.withValues(alpha: 0.7)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(
              alpha: context.isDark ? 0.25 : 0.045,
            ),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(color: Colors.transparent, child: child),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, this.color, this.backgroundColor});

  final IconData icon;
  final Color? color;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: backgroundColor ?? context.clrPrimarySoft,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, size: 20, color: color ?? context.clrPrimary),
    );
  }
}

class _RowDivider extends StatelessWidget {
  const _RowDivider();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 14,
      endIndent: 14,
      color: context.clrBorder,
    );
  }
}

class _ThemeSegmentedControl extends StatelessWidget {
  const _ThemeSegmentedControl({
    required this.selected,
    required this.onChanged,
  });

  final ThemePreference selected;
  final ValueChanged<ThemePreference> onChanged;

  String _shortLabel(ThemePreference p) {
    switch (p) {
      case ThemePreference.system:
        return 'System';
      case ThemePreference.light:
        return 'Light';
      case ThemePreference.dark:
        return 'Dark';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: context.clrSurfaceSubtle,
        borderRadius: BorderRadius.circular(11),
      ),
      child: Row(
        children: ThemePreference.values.map((p) {
          final active = p == selected;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(p),
              child: AnimatedContainer(
                duration: AppTokens.fast,
                padding: const EdgeInsets.symmetric(vertical: 7),
                decoration: BoxDecoration(
                  color: active ? context.clrPrimary : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Text(
                  _shortLabel(p),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                    color: active ? Colors.white : context.clrTextPrimary,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _TealSwitch extends StatelessWidget {
  const _TealSwitch({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Switch(
      value: value,
      onChanged: onChanged,
      activeThumbColor: Colors.white,
      activeTrackColor: context.clrPrimary,
      inactiveThumbColor: Colors.white,
      inactiveTrackColor: context.clrTextMuted.withValues(alpha: 0.45),
      trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
    );
  }
}

class _SettingsValueRow extends StatelessWidget {
  const _SettingsValueRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _IconBadge(icon: icon),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                title,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: context.clrTextPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              value,
              style: TextStyle(fontSize: 13.5, color: context.clrTextSecondary),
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

class _SettingsActionRow extends StatelessWidget {
  const _SettingsActionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.iconColor,
    this.iconBg,
    this.titleColor,
    this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color? iconColor;
  final Color? iconBg;
  final Color? titleColor;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _IconBadge(icon: icon, color: iconColor, backgroundColor: iconBg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: titleColor ?? context.clrTextPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: context.clrTextSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: titleColor ?? context.clrTextSecondary,
                ),
          ],
        ),
      ),
    );
  }
}
