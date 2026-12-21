import 'package:flutter/material.dart';

import '../state/task_store.dart';
import '../theme/app_theme.dart';
import '../widgets/add_task_sheet.dart';
import '../widgets/voice_capture_sheet.dart';
import 'calendar_screen.dart';
import 'home_screen.dart';
import 'insights_screen.dart';
import 'settings_screen.dart';
import 'tasks_screen.dart';

class _NavItem {
  const _NavItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

const List<_NavItem> _navItems = [
  _NavItem(
    label: 'Home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
  ),
  _NavItem(
    label: 'Tasks',
    icon: Icons.check_circle_outline_rounded,
    selectedIcon: Icons.check_circle_rounded,
  ),
  _NavItem(
    label: 'Calendar',
    icon: Icons.calendar_month_outlined,
    selectedIcon: Icons.calendar_month_rounded,
  ),
  _NavItem(
    label: 'Insights',
    icon: Icons.bar_chart_outlined,
    selectedIcon: Icons.bar_chart_rounded,
  ),
  _NavItem(
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.store});
  final TaskStore store;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> with WidgetsBindingObserver {
  int _selectedIndex = 0;
  bool _voiceAvailable = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final warning = widget.store.loadWarning;
      if (warning != null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(warning),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 6),
          ),
        );
        widget.store.clearLoadWarning();
      }
      // Prompt for notification permission first so Android does not drop it
      // behind a concurrent speech_to_text initialization request.
      () async {
        await widget.store.ensureNotificationPermissionPrompted();
        if (!mounted) return;
        await _checkVoiceAvailability();
        if (!mounted) return;
        // Defer startup notification reconciliation and Sheets bootstrap to
        // after the first frame so the app is interactive before those run.
        await widget.store.runStartupSync();
        if (widget.store.syncService.isConfigured) {
          widget.store.syncNow();
        }
      }();
    });
  }

  Future<void> _checkVoiceAvailability() async {
    final available = await VoiceInputService.instance.checkAvailability();
    if (mounted && available != _voiceAvailable) {
      setState(() => _voiceAvailable = available);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      widget.store.refreshNotifications();
      if (widget.store.syncService.isConfigured) {
        widget.store.syncNow();
      }
    }
  }

  Widget _buildScreen() {
    // Each screen reads from the store; this ListenableBuilder ensures only
    // the active screen subtree rebuilds when the store notifies — not the
    // shell chrome (nav bar, sidebar, FABs).
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        switch (_selectedIndex) {
          case 0:
            return HomeScreen(store: widget.store);
          case 1:
            return TasksScreen(store: widget.store);
          case 2:
            return CalendarScreen(store: widget.store);
          case 3:
            return InsightsScreen(store: widget.store);
          case 4:
            return SettingsScreen(store: widget.store);
          default:
            return HomeScreen(store: widget.store);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    // The shell chrome (nav bar / sidebar / FABs) does not depend on task
    // data, so it must NOT be wrapped in a ListenableBuilder that rebuilds
    // it on every task mutation. Only the active screen widget rebuilds when
    // the store notifies.
    final isDesktop =
        MediaQuery.sizeOf(context).width >= AppTokens.desktopBreakpoint;

    if (isDesktop) {
      return _DesktopLayout(
        store: widget.store,
        selectedIndex: _selectedIndex,
        voiceAvailable: _voiceAvailable,
        onSelect: (i) => setState(() => _selectedIndex = i),
        screen: _buildScreen(),
      );
    }

    return _MobileLayout(
      store: widget.store,
      selectedIndex: _selectedIndex,
      voiceAvailable: _voiceAvailable,
      onSelect: (i) => setState(() => _selectedIndex = i),
      screen: _buildScreen(),
    );
  }
}

// ── Mobile layout ──────────────────────────────────────────────────────────

class _MobileLayout extends StatelessWidget {
  const _MobileLayout({
    required this.store,
    required this.selectedIndex,
    required this.voiceAvailable,
    required this.onSelect,
    required this.screen,
  });

  final TaskStore store;
  final int selectedIndex;
  final bool voiceAvailable;
  final ValueChanged<int> onSelect;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    final surface = context.clrSurface;
    return Scaffold(
      appBar: null,
      body: screen,
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (voiceAvailable) ...[
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black
                        .withValues(alpha: context.isDark ? 0.28 : 0.09),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: FloatingActionButton.small(
                heroTag: 'voice_fab',
                onPressed: () =>
                    showVoiceTaskCapture(context: context, store: store),
                backgroundColor: context.clrSurface,
                foregroundColor: context.clrPrimary,
                elevation: 0,
                tooltip: 'Add task by voice',
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: context.clrPrimaryBorder),
                ),
                child: const Icon(Icons.mic_rounded, size: 21),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.28),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: FloatingActionButton(
              heroTag: 'add_fab',
              onPressed: () => showTaskEditor(context: context, store: store),
              backgroundColor: context.clrPrimary,
              foregroundColor: Colors.white,
              elevation: 0,
              highlightElevation: 2,
              tooltip: 'Add task',
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              child: const Icon(Icons.add_rounded, size: 28),
            ),
          ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: context.isDark ? 0.30 : 0.06),
              blurRadius: 16,
              offset: const Offset(0, -4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          child: NavigationBar(
            selectedIndex: selectedIndex,
            onDestinationSelected: onSelect,
            destinations: _navItems
                .map(
                  (item) => NavigationDestination(
                    icon: Icon(item.icon),
                    selectedIcon: Icon(item.selectedIcon),
                    label: item.label,
                  ),
                )
                .toList(),
          ),
        ),
      ),
    );
  }
}

// ── Desktop layout ─────────────────────────────────────────────────────────

class _DesktopLayout extends StatelessWidget {
  const _DesktopLayout({
    required this.store,
    required this.selectedIndex,
    required this.voiceAvailable,
    required this.onSelect,
    required this.screen,
  });

  final TaskStore store;
  final int selectedIndex;
  final bool voiceAvailable;
  final ValueChanged<int> onSelect;
  final Widget screen;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Row(
        children: [
          _DesktopSidebar(
            selectedIndex: selectedIndex,
            voiceAvailable: voiceAvailable,
            onSelect: onSelect,
            onAddTask: () => showTaskEditor(context: context, store: store),
            onVoiceTask: () =>
                showVoiceTaskCapture(context: context, store: store),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: screen,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.voiceAvailable,
    required this.onSelect,
    required this.onAddTask,
    required this.onVoiceTask,
  });

  final int selectedIndex;
  final bool voiceAvailable;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddTask;
  final VoidCallback onVoiceTask;

  @override
  Widget build(BuildContext context) {
    final surface = context.clrSurface;
    final border = context.clrBorder;
    final primary = context.clrPrimary;
    final primarySoft = context.clrPrimarySoft;
    final textPrimary = context.clrTextPrimary;
    final textSecondary = context.clrTextSecondary;

    return Container(
      width: 240,
      decoration: BoxDecoration(
        color: surface,
        border: Border(right: BorderSide(color: border)),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    ClipOval(
                      child: Image.asset(
                        'assets/images/app_logo.jpg',
                        width: 32,
                        height: 32,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'DPS TODO',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onAddTask,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New Task'),
              ),
              if (voiceAvailable) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: onVoiceTask,
                  icon: Icon(
                    Icons.mic_rounded,
                    size: 18,
                    color: primary,
                  ),
                  label: Text(
                    'Voice Task',
                    style: TextStyle(color: primary),
                  ),
                ),
              ],
              const SizedBox(height: 24),
              ...List.generate(_navItems.length, (i) {
                final item = _navItems[i];
                final selected = i == selectedIndex;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Material(
                    color: selected ? primarySoft : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    child: InkWell(
                      onTap: () => onSelect(i),
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 11,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected ? item.selectedIcon : item.icon,
                              size: AppTokens.iconMd,
                              color: selected ? primary : textSecondary,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              item.label,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: selected
                                    ? FontWeight.w600
                                    : FontWeight.w500,
                                color: selected ? primary : textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}
