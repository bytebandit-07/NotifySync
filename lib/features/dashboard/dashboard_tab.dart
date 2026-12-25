import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/models/synced_notification.dart';
import 'package:notify_sync/services/app_providers.dart';

class DashboardTab extends ConsumerStatefulWidget {
  final VoidCallback onOpenFeed;

  const DashboardTab({super.key, required this.onOpenFeed});

  @override
  ConsumerState<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends ConsumerState<DashboardTab>
    with WidgetsBindingObserver {
  bool _listenerEnabled = true;
  bool _refreshingPeer = false;
  bool _togglingService = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkSystemState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSystemState();
    }
  }

  Future<void> _checkSystemState() async {
    try {
      final bridge = ref.read(nativeDeviceBridgeProvider);
      final enabled = await bridge.isNotificationListenerEnabled();
      final running = await ref.read(syncEngineProvider).isServiceRunning();
      if (!mounted) return;
      setState(() => _listenerEnabled = enabled);
      ref.read(serviceRunningProvider.notifier).state = running;
    } catch (_) {
      // Ignore on unsupported platforms / tests.
    }
  }

  Future<void> _toggleForegroundSync(bool enable) async {
    if (_togglingService) return;
    setState(() => _togglingService = true);
    try {
      final bridge = ref.read(nativeDeviceBridgeProvider);
      final engine = ref.read(syncEngineProvider);
      if (enable) {
        final hasPermission = await bridge.isNotificationListenerEnabled();
        if (!hasPermission) {
          if (mounted) {
            setState(() => _listenerEnabled = false);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text(
                  'Enable Notification Access for NotifySync to start syncing.',
                ),
              ),
            );
          }
          await bridge.openNotificationListenerSettings();
          return;
        }
        await engine.startForegroundSync();
        if (mounted) {
          ref.read(serviceRunningProvider.notifier).state = true;
        }
      } else {
        await engine.stopForegroundSync();
        if (mounted) {
          ref.read(serviceRunningProvider.notifier).state = false;
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update sync service: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _togglingService = false);
      }
    }
  }

  Future<void> _refreshPeerStatus() async {
    if (_refreshingPeer) return;
    setState(() => _refreshingPeer = true);
    try {
      await Future.wait([
        ref.read(telemetryServiceProvider).uploadMyTelemetry(),
        ref.read(pairingServiceProvider).requestPeerStatusRefresh(),
      ]);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Requested live status update')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Refresh failed: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _refreshingPeer = false);
      }
    }
  }

  Future<void> _togglePeerMuted(bool muted) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(appSettingsProvider.notifier).setRemotePeerMuted(muted);
      await ref.read(pairingServiceProvider).setPeerMuted(muted);
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            muted
                ? 'Muted incoming alerts from peer'
                : 'Unmuted incoming alerts from peer',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not update remote mute: $e')),
      );
    }
  }

  Future<void> _repairOrShowCode() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pairingServiceProvider).unpairAndRevoke();
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not reset pairing: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final serviceRunning = ref.watch(serviceRunningProvider);
    final peerAsync = ref.watch(peerDeviceProvider);
    final feedAsync = ref.watch(notificationFeedProvider);
    final peer = peerAsync.valueOrNull;

    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: [
            Icon(Icons.sync_rounded, color: AppTheme.electricBlue, size: 24),
            Gap(10),
            Text('NotifySync'),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: _StatusPill(
              label: serviceRunning ? 'Active' : 'Stopped',
              color: serviceRunning
                  ? AppTheme.onlineGreen
                  : AppTheme.textSecondary,
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _checkSystemState();
          await _refreshPeerStatus();
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            if (!_listenerEnabled) ...[
              _PermissionBanner(
                onGrant: () async {
                  await ref
                      .read(nativeDeviceBridgeProvider)
                      .openNotificationListenerSettings();
                },
              ),
              const Gap(14),
            ],

            // This Phone Card
            _ThisPhoneCard(
              deviceName: settings.deviceName,
              serviceRunning: serviceRunning,
              togglingService: _togglingService,
              syncDirection: settings.syncDirection,
              onToggleService: _toggleForegroundSync,
              onDirectionChanged: (dir) {
                ref.read(appSettingsProvider.notifier).setSyncDirection(dir);
              },
            ),
            const Gap(16),

            // Paired Phone Live Status Card
            _PeerStatusCard(
              peer: peer,
              remoteMuted: settings.remotePeerMuted,
              refreshing: _refreshingPeer,
              onRefresh: _refreshPeerStatus,
              onToggleMute: _togglePeerMuted,
              onRepair: _repairOrShowCode,
            ),
            const Gap(16),

            // Recent Notifications Preview
            Row(
              children: [
                const Text(
                  'Recent Notifications',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: widget.onOpenFeed,
                  child: const Text('See All'),
                ),
              ],
            ),
            const Gap(6),
            feedAsync.when(
              data: (items) {
                if (items.isEmpty) {
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.inbox_outlined,
                            color: AppTheme.textSecondary.withValues(alpha: 0.7),
                          ),
                          const Gap(12),
                          const Expanded(
                            child: Text(
                              'No synced notifications yet. New notifications will appear here in real time.',
                              style: TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }
                final recent = items.take(3).toList();
                return Card(
                  child: Column(
                    children: [
                      for (var i = 0; i < recent.length; i++) ...[
                        _RecentNotificationRow(
                          notification: recent[i],
                          onTap: widget.onOpenFeed,
                        ),
                        if (i < recent.length - 1) const Divider(indent: 68),
                      ],
                    ],
                  ),
                );
              },
              loading: () => const Card(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                ),
              ),
              error: (_, _) => const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'Unable to load recent notifications.',
                    style: TextStyle(color: AppTheme.textSecondary),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  final VoidCallback onGrant;

  const _PermissionBanner({required this.onGrant});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.neonYellow.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: AppTheme.neonYellow.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppTheme.neonYellow,
            size: 24,
          ),
          const Gap(12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notification Access Required',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Gap(2),
                Text(
                  'Grant permission so this phone can share notifications.',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const Gap(8),
          TextButton(
            onPressed: onGrant,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.neonYellow,
            ),
            child: const Text('Grant'),
          ),
        ],
      ),
    );
  }
}

class _ThisPhoneCard extends StatelessWidget {
  final String deviceName;
  final bool serviceRunning;
  final bool togglingService;
  final SyncDirection syncDirection;
  final ValueChanged<bool> onToggleService;
  final ValueChanged<SyncDirection> onDirectionChanged;

  const _ThisPhoneCard({
    required this.deviceName,
    required this.serviceRunning,
    required this.togglingService,
    required this.syncDirection,
    required this.onToggleService,
    required this.onDirectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.electricBlue.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.smartphone_rounded,
                    color: AppTheme.electricBlue,
                    size: 22,
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'This Phone',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        deviceName.isEmpty ? 'My Phone' : deviceName,
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (togglingService)
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Switch(
                    value: serviceRunning,
                    onChanged: onToggleService,
                  ),
              ],
            ),
            const Gap(14),
            const Text(
              'Sync Mode',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Gap(8),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<SyncDirection>(
                showSelectedIcon: false,
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  padding: WidgetStatePropertyAll(
                    EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                  ),
                ),
                segments: const [
                  ButtonSegment(
                    value: SyncDirection.bothWays,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Both Ways'),
                    ),
                  ),
                  ButtonSegment(
                    value: SyncDirection.sendOnly,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Send Only'),
                    ),
                  ),
                  ButtonSegment(
                    value: SyncDirection.receiveOnly,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Receive Only'),
                    ),
                  ),
                  ButtonSegment(
                    value: SyncDirection.paused,
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text('Paused'),
                    ),
                  ),
                ],
                selected: {syncDirection},
                onSelectionChanged: (selection) {
                  onDirectionChanged(selection.first);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PeerStatusCard extends StatelessWidget {
  final PairedDeviceInfo? peer;
  final bool remoteMuted;
  final bool refreshing;
  final VoidCallback onRefresh;
  final ValueChanged<bool> onToggleMute;
  final VoidCallback onRepair;

  const _PeerStatusCard({
    required this.peer,
    required this.remoteMuted,
    required this.refreshing,
    required this.onRefresh,
    required this.onToggleMute,
    required this.onRepair,
  });

  String _formatLastSeen(DateTime? lastSeen) {
    if (lastSeen == null) return 'No updates yet';
    final diff = DateTime.now().difference(lastSeen);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d, HH:mm').format(lastSeen.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final telemetry = peer?.telemetry;
    final isOnline = peer?.isOnline ?? false;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (isOnline
                            ? AppTheme.onlineGreen
                            : AppTheme.textSecondary)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.devices_rounded,
                    color: isOnline
                        ? AppTheme.onlineGreen
                        : AppTheme.textSecondary,
                    size: 22,
                  ),
                ),
                const Gap(12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Paired Phone',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        peer?.deviceName ?? 'Waiting for peer...',
                        style: const TextStyle(
                          color: AppTheme.textPrimary,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        'Last seen: ${_formatLastSeen(peer?.lastSeen ?? telemetry?.updatedAt)}',
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
                _StatusPill(
                  label: isOnline ? 'Online' : 'Offline',
                  color: isOnline
                      ? AppTheme.onlineGreen
                      : AppTheme.textSecondary,
                ),
              ],
            ),
            const Gap(14),

            // 2x2 Telemetry Grid
            Row(
              children: [
                Expanded(child: _BatteryTile(telemetry: telemetry)),
                const Gap(10),
                Expanded(child: _SignalTile(telemetry: telemetry)),
              ],
            ),
            const Gap(10),
            Row(
              children: [
                Expanded(child: _NetworkTile(telemetry: telemetry)),
                const Gap(10),
                Expanded(child: _RingerTile(telemetry: telemetry)),
              ],
            ),
            const Gap(14),
            const Divider(),
            const Gap(10),

            // Actions row
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: refreshing ? null : onRefresh,
                    icon: refreshing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded, size: 18),
                    label: const Text('Refresh Now'),
                  ),
                ),
                const Gap(10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => onToggleMute(!remoteMuted),
                    style: remoteMuted
                        ? OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.neonYellow,
                            side: BorderSide(
                              color: AppTheme.neonYellow.withValues(alpha: 0.6),
                            ),
                          )
                        : null,
                    icon: Icon(
                      remoteMuted
                          ? Icons.notifications_off_rounded
                          : Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: Text(remoteMuted ? 'Remote Muted' : 'Mute Remote'),
                  ),
                ),
              ],
            ),
            if (peer == null) ...[
              const Gap(10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onRepair,
                  icon: const Icon(Icons.qr_code_rounded, size: 18),
                  label: const Text('Re-pair / Show Pairing Code'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _BatteryTile extends StatelessWidget {
  final DeviceTelemetry? telemetry;

  const _BatteryTile({required this.telemetry});

  @override
  Widget build(BuildContext context) {
    final level = telemetry?.batteryLevel ?? -1;
    final charging = telemetry?.isCharging ?? false;
    final chargingType = (telemetry?.chargingType ?? 'none').toLowerCase();

    final String chargeBadge;
    if (!charging) {
      chargeBadge = level < 0 ? 'Unknown' : 'Discharging';
    } else if (chargingType == 'ac') {
      chargeBadge = 'AC Charging';
    } else if (chargingType == 'usb') {
      chargeBadge = 'USB Charging';
    } else if (chargingType == 'wireless') {
      chargeBadge = 'Wireless';
    } else {
      chargeBadge = 'Charging';
    }

    Color color = AppTheme.textSecondary;
    if (level >= 0) {
      if (charging) {
        color = AppTheme.onlineGreen;
      } else if (level < 20) {
        color = AppTheme.errorRed;
      } else if (level < 50) {
        color = AppTheme.neonYellow;
      } else {
        color = AppTheme.onlineGreen;
      }
    }

    return _TelemetryBox(
      icon: charging
          ? Icons.battery_charging_full_rounded
          : Icons.battery_std_rounded,
      iconColor: color,
      label: 'Battery',
      value: level >= 0 ? '$level%' : '--',
      subtitle: chargeBadge,
    );
  }
}

class _SignalTile extends StatelessWidget {
  final DeviceTelemetry? telemetry;

  const _SignalTile({required this.telemetry});

  @override
  Widget build(BuildContext context) {
    final level = (telemetry?.signalLevel ?? -1).clamp(-1, 4);
    final simState = (telemetry?.simState ?? 'unknown').toLowerCase();
    final carrier = telemetry?.carrierName.trim() ?? '';
    final noService = simState == 'no_service' || simState == 'absent';

    final String subtitle;
    if (noService) {
      subtitle = simState == 'absent' ? 'No SIM' : 'No Service';
    } else if (carrier.isNotEmpty) {
      subtitle = carrier;
    } else {
      subtitle = level >= 0 ? 'Ready' : 'Unknown';
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SignalBars(
                level: noService ? 0 : level,
                color: noService
                    ? AppTheme.errorRed
                    : level >= 2
                        ? AppTheme.onlineGreen
                        : level >= 1
                            ? AppTheme.neonYellow
                            : AppTheme.textSecondary,
              ),
              const Gap(6),
              const Text(
                'Cellular',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Gap(8),
          Text(
            noService
                ? 'No Service'
                : level >= 0
                    ? '$level / 4'
                    : '--',
            style: TextStyle(
              color: noService ? AppTheme.errorRed : AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Gap(2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _SignalBars extends StatelessWidget {
  final int level;
  final Color color;

  const _SignalBars({required this.level, required this.color});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(4, (index) {
        final active = level > index;
        return Container(
          width: 3,
          height: 5.0 + (index * 3.0),
          margin: const EdgeInsets.only(right: 2),
          decoration: BoxDecoration(
            color: active ? color : Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(1.5),
          ),
        );
      }),
    );
  }
}

class _NetworkTile extends StatelessWidget {
  final DeviceTelemetry? telemetry;

  const _NetworkTile({required this.telemetry});

  @override
  Widget build(BuildContext context) {
    final wifi = telemetry?.wifiConnected ?? false;
    final ssid = telemetry?.wifiSsid?.trim();
    final mobile = telemetry?.mobileDataConnected ?? false;

    final String value;
    final String subtitle;
    if (wifi) {
      value = 'Wi-Fi';
      final wifiLabel = (ssid != null && ssid.isNotEmpty) ? ssid : 'Connected';
      subtitle = mobile ? '$wifiLabel • Data On' : wifiLabel;
    } else if (mobile) {
      value = 'Mobile Data';
      subtitle = 'Wi-Fi Off';
    } else {
      value = 'Off';
      subtitle = 'No active network';
    }

    return _TelemetryBox(
      icon: wifi
          ? Icons.wifi_rounded
          : mobile
              ? Icons.signal_cellular_alt_rounded
              : Icons.wifi_off_rounded,
      iconColor: (wifi || mobile) ? AppTheme.electricBlue : AppTheme.textSecondary,
      label: 'Network',
      value: value,
      subtitle: subtitle,
    );
  }
}

class _RingerTile extends StatelessWidget {
  final DeviceTelemetry? telemetry;

  const _RingerTile({required this.telemetry});

  @override
  Widget build(BuildContext context) {
    final mode = (telemetry?.ringerMode ?? 'unknown').toLowerCase();
    IconData icon;
    Color color;
    String value;
    String subtitle;

    switch (mode) {
      case 'normal':
        icon = Icons.volume_up_rounded;
        color = AppTheme.onlineGreen;
        value = 'Normal';
        subtitle = 'Sound on';
        break;
      case 'vibrate':
        icon = Icons.vibration_rounded;
        color = AppTheme.neonYellow;
        value = 'Vibrate';
        subtitle = 'Ringer muted';
        break;
      case 'silent':
        icon = Icons.volume_off_rounded;
        color = AppTheme.errorRed;
        value = 'Silent';
        subtitle = 'All sound muted';
        break;
      default:
        icon = Icons.volume_mute_rounded;
        color = AppTheme.textSecondary;
        value = '--';
        subtitle = 'Unknown';
        break;
    }

    return _TelemetryBox(
      icon: icon,
      iconColor: color,
      label: 'Ringer Mode',
      value: value,
      subtitle: subtitle,
    );
  }
}

class _TelemetryBox extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String subtitle;

  const _TelemetryBox({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.cardElevated,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: iconColor, size: 17),
              const Gap(6),
              Text(
                label,
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const Gap(8),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 11,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _StatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const Gap(6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentNotificationRow extends StatelessWidget {
  final SyncedNotification notification;
  final VoidCallback onTap;

  const _RecentNotificationRow({
    required this.notification,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final timeStr = DateFormat('HH:mm').format(notification.timestamp.toLocal());

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            AppIconWidget(packageName: notification.packageName, size: 38),
            const Gap(12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          notification.title.isEmpty
                              ? notification.appName
                              : notification.title,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Gap(8),
                      Text(
                        timeStr,
                        style: const TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const Gap(2),
                  Text(
                    notification.content,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
