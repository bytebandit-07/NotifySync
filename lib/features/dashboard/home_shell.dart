import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/features/dashboard/dashboard_tab.dart';
import 'package:notify_sync/features/notifications/notifications_tab.dart';
import 'package:notify_sync/features/settings/settings_tab.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/app_providers.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTelemetry();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTelemetry();
    }
  }

  void _syncTelemetry() {
    final telemetry = ref.read(telemetryServiceProvider);
    telemetry.listenForRefreshCommands();
    telemetry.uploadMyTelemetry().catchError((_) {});
  }

  void _openFeedTab() {
    setState(() => _currentIndex = 1);
  }

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    ref.listen<AsyncValue<PairedDeviceInfo?>>(peerDeviceProvider, (_, next) {
      final peer = next.valueOrNull;
      if (peer != null) {
        ref
            .read(telemetryServiceProvider)
            .evaluateSmartAlerts(peer)
            .catchError((_) {});
      }
    });

    return Scaffold(
      extendBody: true,
      backgroundColor: bento.bg,
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardTab(onOpenFeed: _openFeedTab),
          const NotificationsTab(),
          const SettingsTab(),
        ],
      ),
      bottomNavigationBar: _FloatingBentoNavBar(
        currentIndex: _currentIndex,
        onSelect: (index) => setState(() => _currentIndex = index),
      ),
    );
  }
}

class _FloatingBentoNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onSelect;

  const _FloatingBentoNavBar({
    required this.currentIndex,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset : 12),
      child: Container(
        decoration: BoxDecoration(
          color: bento.card.withValues(alpha: bento.isDark ? 0.96 : 0.98),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: bento.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: bento.isDark
                  ? Colors.black.withValues(alpha: 0.55)
                  : const Color(0xFF0F172A).withValues(alpha: 0.08),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.transparent,
            indicatorColor: Colors.transparent,
            height: 64,
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return TextStyle(
                  color: bento.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                );
              }
              return TextStyle(
                color: bento.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w500,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: currentIndex,
            onDestinationSelected: onSelect,
            elevation: 0,
            destinations: [
              NavigationDestination(
                icon: _NavGlowIcon(
                  icon: Icons.home_outlined,
                  accent: bento.green,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.home_rounded,
                  accent: bento.green,
                  active: true,
                ),
                label: 'Home',
              ),
              NavigationDestination(
                icon: _NavGlowIcon(
                  icon: Icons.notifications_none_rounded,
                  accent: bento.blue,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.notifications_rounded,
                  accent: bento.blue,
                  active: true,
                ),
                label: 'Feed',
              ),
              NavigationDestination(
                icon: _NavGlowIcon(
                  icon: Icons.settings_outlined,
                  accent: bento.pink,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.settings_rounded,
                  accent: bento.pink,
                  active: true,
                ),
                label: 'Settings',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NavGlowIcon extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final bool active;

  const _NavGlowIcon({
    required this.icon,
    required this.accent,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: active ? 22 : 0,
          height: 3,
          margin: const EdgeInsets.only(bottom: 5),
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: accent.withValues(alpha: 0.85 * bento.glowMult),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
        ),
        Icon(
          icon,
          size: 22,
          color: active ? accent : bento.textSecondary,
        ),
      ],
    );
  }
}
