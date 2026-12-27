import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/features/dashboard/dashboard_tab.dart';
import 'package:notify_sync/features/notifications/notifications_tab.dart';
import 'package:notify_sync/features/settings/settings_tab.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/update_service.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell>
    with WidgetsBindingObserver {
  int _currentIndex = 0;
  StreamSubscription<void>? _updateTapSub;
  bool _updateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncTelemetry(force: true);
    _bindUpdateNotificationTaps();
  }

  @override
  void dispose() {
    _updateTapSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncTelemetry(force: true);
    }
  }

  void _syncTelemetry({bool force = false}) {
    final telemetry = ref.read(telemetryServiceProvider);
    telemetry.listenForRefreshCommands();
    telemetry.uploadMyTelemetry(force: force).catchError((_) {});
  }

  void _bindUpdateNotificationTaps() {
    _updateTapSub = UpdateService.updateNotificationTappedStream.listen((_) {
      _showUpdateDialogFromTap();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (UpdateService.consumePendingUpdateLaunch()) {
        _showUpdateDialogFromTap();
      }
    });
  }

  Future<void> _showUpdateDialogFromTap() async {
    if (_updateDialogOpen || !mounted) return;
    _updateDialogOpen = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final info = await ref.read(updateServiceProvider).checkForUpdate();
      if (!mounted || !info.hasUpdate) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) {
          final bento = ctx.bento;
          bool opening = false;
          final targetUrl = info.downloadUrl.isNotEmpty
              ? info.downloadUrl
              : info.releaseUrl;
          return StatefulBuilder(
            builder: (ctx, setDialogState) => AlertDialog(
              title: Text('Update available (v${info.latestVersion})'),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Installed: v${info.currentVersion}',
                        style: TextStyle(
                          color: bento.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const Gap(12),
                      Text(
                        info.releaseNotes.trim().isNotEmpty
                            ? info.releaseNotes.trim()
                            : 'Bug fixes and performance improvements.',
                        style: TextStyle(
                          color: bento.textPrimary,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: opening ? null : () => Navigator.pop(ctx),
                  child: const Text('Later'),
                ),
                FilledButton.icon(
                  onPressed: opening
                      ? null
                      : () async {
                          setDialogState(() => opening = true);
                          bool opened = false;
                          try {
                            opened = await ref
                                .read(nativeDeviceBridgeProvider)
                                .openUrl(targetUrl);
                          } catch (_) {
                            opened = false;
                          }
                          if (!ctx.mounted) return;
                          if (opened) {
                            Navigator.pop(ctx);
                          } else {
                            setDialogState(() => opening = false);
                            messenger.showSnackBar(
                              const SnackBar(
                                content: Text('Could not open download link'),
                              ),
                            );
                          }
                        },
                  icon: opening
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.download_rounded, size: 18),
                  label: const Text('Download Update'),
                ),
              ],
            ),
          );
        },
      );
    } catch (_) {
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Could not check for updates right now')),
        );
      }
    } finally {
      _updateDialogOpen = false;
    }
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
