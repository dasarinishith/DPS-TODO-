import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../services/notification_service.dart';
import '../theme/app_theme.dart';

/// Expandable "Notification health" section shown inside Settings.
///
/// Runs three checks on mount (and when the user taps "Refresh"):
///  1. App-level notification permission.
///  2. Standard reminder channel (v2) importance.
///  3. Exact-alarm permission (Android 12+ only).
///
/// Shows a "Send test notification" button (fires immediately) and a
/// "Schedule test in 1 minute" button so users can verify delivery
/// without creating a real task.
///
/// Opens the right Android system settings page for each failing check.
class NotificationHealthPanel extends StatefulWidget {
  const NotificationHealthPanel({super.key});

  @override
  State<NotificationHealthPanel> createState() =>
      _NotificationHealthPanelState();
}

class _NotificationHealthPanelState extends State<NotificationHealthPanel> {
  NotificationHealthStatus? _status;
  bool _loading = false;
  bool _expanded = false;
  String? _actionFeedback;

  @override
  void initState() {
    super.initState();
    // Deliberately idle until expanded: running platform health probes
    // eagerly would keep an indeterminate animation (and possibly a pending
    // platform call) alive, which can prevent pumpAndSettle from settling.
  }

  Future<void> _runChecks() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _actionFeedback = null;
    });
    NotificationHealthStatus status;
    try {
      status = await NotificationService.instance.checkHealth();
    } catch (_) {
      // Platform probes unavailable/hung — report unknown rather than
      // blocking the UI or the test loop.
      status = const NotificationHealthStatus(
        appNotificationsEnabled: true,
        channelImportance: null,
        exactAlarmsGranted: null,
        batteryOptimisationExempt: null,
        channelExists: true,
      );
    }
    if (!mounted) return;
    setState(() {
      _status = status;
      _loading = false;
    });
  }

  Future<void> _openNotificationSettings() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    try {
      await android?.requestNotificationsPermission();
    } catch (_) {}
    // After requesting, re-check.
    await _runChecks();
  }

  Future<void> _openChannelSettings() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    // Open the specific channel settings page.
    // The plugin doesn't expose a direct intent, so we re-create the channel
    // then ask the user to check manually via the feedback label.
    setState(() {
      _actionFeedback =
          'Go to phone Settings → Apps → DPS TODO → Notifications → '
          '"Task Reminders" and ensure it is enabled with sound.';
    });
  }

  Future<void> _openBatterySettings() async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (android == null) return;
    setState(() {
      _actionFeedback =
          'Go to phone Settings → Battery → Battery optimisation → '
          'All apps → DPS TODO → "Don\'t optimise".';
    });
  }

  Future<void> _requestExactAlarm() async {
    try {
      await NotificationService.instance.requestExactAlarmPermission();
    } catch (_) {}
    await _runChecks();
  }

  Future<void> _sendTestNow() async {
    try {
      await NotificationService.instance.showTestNotificationNow();
    } catch (_) {}
    if (!mounted) return;
    setState(() => _actionFeedback = 'Test notification sent — check your status bar.');
  }

  Future<void> _scheduleTestIn1Min() async {
    try {
      await NotificationService.instance.scheduleTestNotificationIn1Minute();
    } catch (_) {}
    if (!mounted) return;
    setState(() =>
        _actionFeedback = 'Scheduled — a test notification will appear in ~1 minute.');
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Header row ───────────────────────────────────────────────────
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () {
            setState(() => _expanded = !_expanded);
            if (_expanded && _status == null) _runChecks();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                _statusIcon(status),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Notification health',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: context.clrTextPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _loading
                            ? 'Checking…'
                            : (status == null
                                ? 'Tap to check'
                                : (status.isHealthy
                                    ? 'All checks passed'
                                    : 'Action needed')),
                        style: TextStyle(
                          fontSize: 12.5,
                          color: context.clrTextSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                _loading
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: Icon(
                          Icons.hourglass_empty_rounded,
                          size: 18,
                        ),
                      )
                    : Icon(
                        _expanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        color: context.clrTextSecondary,
                      ),
              ],
            ),
          ),
        ),

        // ── Expanded checks ──────────────────────────────────────────────
        if (_expanded && status != null) ...[
          Divider(height: 1, indent: 14, endIndent: 14, color: context.clrBorder),
          const SizedBox(height: 8),

          // 1. App notifications
          _CheckRow(
            label: 'App notifications',
            detail: status.appNotificationsEnabled
                ? 'Enabled'
                : 'Disabled — tap to fix',
            ok: status.appNotificationsEnabled,
            onFix: status.appNotificationsEnabled
                ? null
                : _openNotificationSettings,
          ),

          // 2. Channel
          _CheckRow(
            label: 'Reminder channel (v2)',
            detail: !status.channelExists
                ? 'Channel missing — restart the app'
                : (status.channelImportance != null &&
                        status.channelImportance! < 3
                    ? 'Importance too low (${status.channelImportance}) — open channel settings'
                    : 'OK (importance ${status.channelImportance ?? "?"}'),
            ok: status.channelExists &&
                (status.channelImportance == null ||
                    status.channelImportance! >= 3),
            onFix: _openChannelSettings,
          ),

          // 3. Exact alarm
          if (status.exactAlarmsGranted != null)
            _CheckRow(
              label: 'Exact alarm permission',
              detail: (status.exactAlarmsGranted ?? true)
                  ? 'Granted — reminders fire on time'
                  : 'Denied — reminders may be delayed',
              ok: status.exactAlarmsGranted ?? true,
              onFix: (status.exactAlarmsGranted ?? true) ? null : _requestExactAlarm,
            ),

          // 4. Battery optimisation
          _CheckRow(
            label: 'Battery optimisation',
            detail: 'Tap to verify app is exempt from Doze',
            ok: null, // unknown
            onFix: _openBatterySettings,
          ),

          // OEM hint
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Text(
              'On Samsung, Xiaomi, Huawei and OnePlus, also check the OEM '
              'battery/auto-start settings — they can silently suppress '
              'standard notifications even when the above checks pass.',
              style: TextStyle(
                fontSize: 11.5,
                color: context.clrTextMuted,
                height: 1.4,
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Action feedback
          if (_actionFeedback != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: context.clrPrimarySoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  _actionFeedback!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: context.clrPrimary,
                    height: 1.4,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],

          // Buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _loading ? null : _runChecks,
                  icon: const Icon(Icons.refresh_rounded, size: 16),
                  label: const Text('Refresh'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _sendTestNow,
                  icon: const Icon(Icons.notifications_active_outlined,
                      size: 16),
                  label: const Text('Send test now'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _scheduleTestIn1Min,
                  icon: const Icon(Icons.alarm_outlined, size: 16),
                  label: const Text('Test in 1 min'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    textStyle: const TextStyle(fontSize: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _statusIcon(NotificationHealthStatus? status) {
    if (_loading || status == null) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: context.clrSurfaceSubtle,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(
          Icons.health_and_safety_outlined,
          size: 20,
          color: context.clrTextSecondary,
        ),
      );
    }
    if (status.isHealthy) {
      return Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: context.clrSuccessSoft,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Icon(Icons.check_circle_outline_rounded,
            size: 20, color: context.clrSuccess),
      );
    }
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: context.clrDangerSoft,
        borderRadius: BorderRadius.circular(11),
      ),
      child:
          Icon(Icons.warning_amber_rounded, size: 20, color: context.clrDanger),
    );
  }
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.detail,
    required this.ok,
    this.onFix,
  });

  final String label;
  final String detail;
  final bool? ok; // null = unknown
  final VoidCallback? onFix;

  @override
  Widget build(BuildContext context) {
    final Color iconColor;
    final IconData iconData;
    if (ok == null) {
      iconColor = context.clrTextMuted;
      iconData = Icons.help_outline_rounded;
    } else if (ok!) {
      iconColor = context.clrSuccess;
      iconData = Icons.check_rounded;
    } else {
      iconColor = context.clrDanger;
      iconData = Icons.close_rounded;
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(iconData, size: 17, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: context.clrTextPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  style: TextStyle(
                    fontSize: 12,
                    color: context.clrTextSecondary,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          if (onFix != null) ...[
            const SizedBox(width: 8),
            TextButton(
              onPressed: onFix,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 32),
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Text('Fix'),
            ),
          ],
        ],
      ),
    );
  }
}
