import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:intl/intl.dart';
import 'package:notify_sync/core/app_icon_widget.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/animated_battery_meter.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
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
  bool _ringingPeer = false;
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      final bridge = ref.read(nativeDeviceBridgeProvider);
      final engine = ref.read(syncEngineProvider);
      if (enable) {
        final hasPermission = await bridge.isNotificationListenerEnabled();
        if (!hasPermission) {
          if (mounted) {
            setState(() => _listenerEnabled = false);
            messenger.showSnackBar(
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
        messenger.showSnackBar(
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
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Future.wait([
        ref.read(telemetryServiceProvider).uploadMyTelemetry(),
        ref.read(pairingServiceProvider).requestPeerStatusRefresh(),
      ]);
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Requested live status update')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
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

  Future<void> _ringPeerDevice() async {
    if (_ringingPeer) return;
    setState(() => _ringingPeer = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pairingServiceProvider).requestPeerRing();
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Ringing paired device...')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not ring device: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _ringingPeer = false);
      }
    }
  }

  Future<void> _stopLocalRing() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(telemetryServiceProvider).stopRinging();
      if (mounted) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Stopped ringing on this device')),
        );
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final serviceRunning = ref.watch(serviceRunningProvider);
    final peerAsync = ref.watch(peerDeviceProvider);
    final feedAsync = ref.watch(notificationFeedProvider);
    final peer = peerAsync.valueOrNull;

    return Scaffold(
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            // Subtle top ambient obsidian sheen
            Positioned(
              top: -90,
              left: 40,
              right: 40,
              height: 200,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        const Color(0xFF2A334A).withValues(alpha: 0.28),
                        AppTheme.bg.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            RefreshIndicator(
              color: AppTheme.blueBright,
              backgroundColor: AppTheme.cardAlt,
              onRefresh: () async {
                await _checkSystemState();
                await _refreshPeerStatus();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                children: [
                  // Obsidian Header
                  _DashboardHeader(
                    serviceRunning: serviceRunning,
                    onOpenFeed: widget.onOpenFeed,
                  ),
                  const Gap(16),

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

                  // Asymmetric 2-Column Hero Bento Row
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          flex: 6,
                          child: _SyncEngineHeroCard(
                            deviceName: settings.deviceName,
                            serviceRunning: serviceRunning,
                            togglingService: _togglingService,
                            syncDirection: settings.syncDirection,
                            onToggleService: _toggleForegroundSync,
                            onDirectionChanged: (dir) {
                              ref
                                  .read(appSettingsProvider.notifier)
                                  .setSyncDirection(dir);
                            },
                          ),
                        ),
                        const Gap(12),
                        Expanded(
                          flex: 4,
                          child: _BatteryHeroCard(
                            telemetry: peer?.telemetry,
                            peerName: peer?.deviceName,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(12),

                  // Paired Phone Live Telemetry Bento Card
                  _PeerStatusCard(
                    peer: peer,
                    remoteMuted: settings.remotePeerMuted,
                    refreshing: _refreshingPeer,
                    ringingPeer: _ringingPeer,
                    onRefresh: _refreshPeerStatus,
                    onToggleMute: _togglePeerMuted,
                    onRingPeer: _ringPeerDevice,
                    onStopRing: _stopLocalRing,
                    onRepair: _repairOrShowCode,
                  ),
                  const Gap(12),

                  // Recent Notifications Bento Card
                  feedAsync.when(
                    data: (items) => _RecentNotificationsCard(
                      items: items,
                      onOpenFeed: widget.onOpenFeed,
                    ),
                    loading: () => const BentoCard(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: AppTheme.blueBright,
                          ),
                        ),
                      ),
                    ),
                    error: (_, _) => const BentoCard(
                      padding: EdgeInsets.all(18),
                      child: Text(
                        'Unable to load recent notifications.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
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

class _DashboardHeader extends StatelessWidget {
  final bool serviceRunning;
  final VoidCallback onOpenFeed;

  const _DashboardHeader({
    required this.serviceRunning,
    required this.onOpenFeed,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const NotifySyncLogo(size: 42, showBadge: true, badgeRadius: 14),
        const Gap(12),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'NotifySync',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                ),
              ),
              Gap(1),
              Text(
                'Two-way device sync',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
        _GlowingStatusPill(
          label: serviceRunning ? 'Active' : 'Stopped',
          color: serviceRunning ? AppTheme.green : AppTheme.textSecondary,
        ),
      ],
    );
  }
}

class _PermissionBanner extends StatelessWidget {
  final VoidCallback onGrant;

  const _PermissionBanner({required this.onGrant});

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      color: const Color(0xFF211A0E),
      borderColor: AppTheme.amber.withValues(alpha: 0.45),
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppTheme.amber.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: AppTheme.amber,
              size: 20,
            ),
          ),
          const Gap(12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notification Access Needed',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Gap(2),
                Text(
                  'Grant access so this phone can sync alerts.',
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const Gap(8),
          TextButton(
            onPressed: onGrant,
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.amber,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            ),
            child: const Text('Grant'),
          ),
        ],
      ),
    );
  }
}

class _SyncEngineHeroCard extends StatelessWidget {
  final String deviceName;
  final bool serviceRunning;
  final bool togglingService;
  final SyncDirection syncDirection;
  final ValueChanged<bool> onToggleService;
  final ValueChanged<SyncDirection> onDirectionChanged;

  const _SyncEngineHeroCard({
    required this.deviceName,
    required this.serviceRunning,
    required this.togglingService,
    required this.syncDirection,
    required this.onToggleService,
    required this.onDirectionChanged,
  });

  @override
  Widget build(BuildContext context) {
    final accent = serviceRunning ? AppTheme.pink : AppTheme.blue;
    return BentoCard(
      color: const Color(0xFF12141B),
      borderColor: serviceRunning
          ? const Color(0xFF332333)
          : AppTheme.border,
      glowColor: accent,
      glowAlignment: const Alignment(0.85, -0.9),
      glowOpacity: serviceRunning ? 0.38 : 0.2,
      secondaryGlowColor: const Color(0xFF3B5BDB),
      secondaryGlowAlignment: const Alignment(-0.9, 0.9),
      secondaryGlowOpacity: 0.2,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SYNC\nENGINE',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        height: 1.15,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ],
                ),
              ),
              GestureDetector(
                onTap: togglingService
                    ? null
                    : () => onToggleService(!serviceRunning),
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: serviceRunning
                          ? const [Color(0xFFFF7597), Color(0xFFE11D62)]
                          : const [Color(0xFF283042), Color(0xFF1B202C)],
                    ),
                    border: serviceRunning
                        ? null
                        : Border.all(color: AppTheme.border, width: 1.2),
                    boxShadow: serviceRunning
                        ? [
                            BoxShadow(
                              color: AppTheme.pink.withValues(alpha: 0.55),
                              blurRadius: 16,
                              spreadRadius: 0,
                            ),
                          ]
                        : null,
                  ),
                  child: togglingService
                      ? const Padding(
                          padding: EdgeInsets.all(11),
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          serviceRunning
                              ? Icons.stop_rounded
                              : Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                ),
              ),
            ],
          ),
          const Gap(12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                deviceName.isEmpty ? 'My Phone' : deviceName,
                style: const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const Gap(2),
              Text(
                serviceRunning
                    ? 'Tap button to stop sync'
                    : 'Tap button to start sync',
                style: const TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 10.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          const Gap(12),
          // Compact 2x2 SyncDirection pills so labels never overflow on 360px
          Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: _DirectionPill(
                      label: 'Both Ways',
                      selected: syncDirection == SyncDirection.bothWays,
                      onTap: () => onDirectionChanged(SyncDirection.bothWays),
                    ),
                  ),
                  const Gap(6),
                  Expanded(
                    child: _DirectionPill(
                      label: 'Send Only',
                      selected: syncDirection == SyncDirection.sendOnly,
                      onTap: () => onDirectionChanged(SyncDirection.sendOnly),
                    ),
                  ),
                ],
              ),
              const Gap(6),
              Row(
                children: [
                  Expanded(
                    child: _DirectionPill(
                      label: 'Receive Only',
                      selected: syncDirection == SyncDirection.receiveOnly,
                      onTap: () =>
                          onDirectionChanged(SyncDirection.receiveOnly),
                    ),
                  ),
                  const Gap(6),
                  Expanded(
                    child: _DirectionPill(
                      label: 'Paused',
                      selected: syncDirection == SyncDirection.paused,
                      accentColor: AppTheme.amber,
                      onTap: () => onDirectionChanged(SyncDirection.paused),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DirectionPill extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  const _DirectionPill({
    required this.label,
    required this.selected,
    this.accentColor = AppTheme.blue,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? accentColor.withValues(alpha: 0.2)
                : AppTheme.cardAlt,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accentColor.withValues(alpha: 0.75)
                  : AppTheme.border,
              width: 1,
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BatteryHeroCard extends StatelessWidget {
  final DeviceTelemetry? telemetry;
  final String? peerName;

  const _BatteryHeroCard({
    required this.telemetry,
    required this.peerName,
  });

  @override
  Widget build(BuildContext context) {
    final level = telemetry?.batteryLevel ?? -1;
    final charging = telemetry?.isCharging ?? false;
    final chargingType = (telemetry?.chargingType ?? 'none').toLowerCase();
    final levelColor = AnimatedBatteryMeter.colorForLevel(level);

    final String chargeBadge;
    if (!charging) {
      chargeBadge = level < 0 ? 'Unknown' : 'Discharging';
    } else if (chargingType == 'ac') {
      chargeBadge = 'AC Charge';
    } else if (chargingType == 'usb') {
      chargeBadge = 'USB Charge';
    } else if (chargingType == 'wireless') {
      chargeBadge = 'Wireless';
    } else {
      chargeBadge = 'Charging';
    }

    return BentoCard(
      glowColor: level >= 0 ? levelColor : null,
      glowAlignment: Alignment.bottomCenter,
      glowOpacity: 0.18,
      glowRadius: 1.0,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'BATTERY',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
            ),
          ),
          const Gap(8),
          AnimatedBatteryMeter(
            batteryLevel: level,
            isCharging: charging,
            segments: 8,
            width: 54,
            height: 104,
          ),
          const Gap(8),
          Text(
            level >= 0 ? '$level%' : '--',
            style: TextStyle(
              color: level >= 0 ? AppTheme.textPrimary : AppTheme.textSecondary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
          const Gap(4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (charging ? AppTheme.green : AppTheme.cardAlt)
                  .withValues(alpha: charging ? 0.16 : 1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: charging
                    ? AppTheme.green.withValues(alpha: 0.4)
                    : AppTheme.border,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                chargeBadge,
                style: TextStyle(
                  color: charging ? AppTheme.green : AppTheme.textSecondary,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PeerStatusCard extends StatelessWidget {
  final PairedDeviceInfo? peer;
  final bool remoteMuted;
  final bool refreshing;
  final bool ringingPeer;
  final VoidCallback onRefresh;
  final ValueChanged<bool> onToggleMute;
  final VoidCallback onRingPeer;
  final VoidCallback onStopRing;
  final VoidCallback onRepair;

  const _PeerStatusCard({
    required this.peer,
    required this.remoteMuted,
    required this.refreshing,
    required this.ringingPeer,
    required this.onRefresh,
    required this.onToggleMute,
    required this.onRingPeer,
    required this.onStopRing,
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

    return BentoCard(
      glowColor: isOnline ? AppTheme.green : null,
      glowAlignment: Alignment.topLeft,
      glowOpacity: 0.12,
      glowRadius: 0.9,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (isOnline ? AppTheme.green : AppTheme.cardAlt)
                      .withValues(alpha: isOnline ? 0.15 : 1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: isOnline
                        ? AppTheme.green.withValues(alpha: 0.4)
                        : AppTheme.border,
                  ),
                ),
                child: Icon(
                  Icons.devices_rounded,
                  color: isOnline ? AppTheme.green : AppTheme.textSecondary,
                  size: 20,
                ),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'PAIRED PHONE',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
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
              _GlowingStatusPill(
                label: isOnline ? 'Online' : 'Offline',
                color: isOnline ? AppTheme.green : AppTheme.textSecondary,
              ),
            ],
          ),
          const Gap(14),

          // 3-Tile Bento Telemetry Row (Cellular, Network, Ringer)
          Row(
            children: [
              Expanded(child: _SignalTile(telemetry: telemetry)),
              const Gap(8),
              Expanded(child: _NetworkTile(telemetry: telemetry)),
              const Gap(8),
              Expanded(child: _RingerTile(telemetry: telemetry)),
            ],
          ),
          const Gap(12),

          // Action Row: Refresh Now + Mute Remote
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: refreshing ? null : onRefresh,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.cardAlt,
                    side: const BorderSide(color: AppTheme.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                  ),
                  icon: refreshing
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Refresh Now'),
                  ),
                ),
              ),
              const Gap(8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => onToggleMute(!remoteMuted),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: remoteMuted
                        ? AppTheme.blue.withValues(alpha: 0.18)
                        : AppTheme.cardAlt,
                    foregroundColor:
                        remoteMuted ? AppTheme.blueBright : AppTheme.textPrimary,
                    side: BorderSide(
                      color: remoteMuted
                          ? AppTheme.blue.withValues(alpha: 0.7)
                          : AppTheme.border,
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                  ),
                  icon: Icon(
                    remoteMuted
                        ? Icons.notifications_off_rounded
                        : Icons.notifications_active_outlined,
                    size: 17,
                  ),
                  label: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(remoteMuted ? 'Remote Muted' : 'Mute Remote'),
                  ),
                ),
              ),
            ],
          ),
          const Gap(8),

          // Find My Device Row
          Row(
            children: [
              Expanded(
                flex: 3,
                child: OutlinedButton.icon(
                  onPressed: ringingPeer ? null : onRingPeer,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.amber.withValues(alpha: 0.14),
                    foregroundColor: AppTheme.amber,
                    side: BorderSide(
                      color: AppTheme.amber.withValues(alpha: 0.48),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                  ),
                  icon: ringingPeer
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppTheme.amber,
                          ),
                        )
                      : const Icon(Icons.ring_volume_rounded, size: 17),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Find Device'),
                  ),
                ),
              ),
              const Gap(8),
              Expanded(
                flex: 2,
                child: OutlinedButton.icon(
                  onPressed: onStopRing,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.cardAlt,
                    foregroundColor: AppTheme.textSecondary,
                    side: const BorderSide(color: AppTheme.border),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 11,
                    ),
                  ),
                  icon: const Icon(Icons.volume_off_outlined, size: 16),
                  label: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Stop Ring'),
                  ),
                ),
              ),
            ],
          ),

          if (peer == null) ...[
            const Gap(8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onRepair,
                icon: const Icon(Icons.qr_code_rounded, size: 17),
                label: const Text('Re-pair / Show Pairing Code'),
              ),
            ),
          ],
        ],
      ),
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

    final color = noService
        ? AppTheme.red
        : level >= 2
            ? AppTheme.green
            : level >= 1
                ? AppTheme.amber
                : AppTheme.textSecondary;

    final String subtitle;
    if (noService) {
      subtitle = simState == 'absent' ? 'No SIM' : 'No Service';
    } else if (carrier.isNotEmpty) {
      subtitle = carrier;
    } else {
      subtitle = level >= 0 ? 'Ready' : 'Unknown';
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SignalBars(level: noService ? 0 : level, color: color),
          const Gap(8),
          Text(
            noService
                ? 'None'
                : level >= 0
                    ? '$level / 4'
                    : '--',
            style: TextStyle(
              color: noService ? AppTheme.red : AppTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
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
    return SizedBox(
      height: 16,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: List.generate(4, (index) {
          final active = level > index;
          return Container(
            width: 3.5,
            height: 5.0 + (index * 3.2),
            margin: const EdgeInsets.only(right: 2.5),
            decoration: BoxDecoration(
              color: active ? color : AppTheme.border,
              borderRadius: BorderRadius.circular(1.5),
            ),
          );
        }),
      ),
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
      subtitle = (ssid != null && ssid.isNotEmpty) ? ssid : 'Connected';
    } else if (mobile) {
      value = 'Mobile';
      subtitle = 'Data On';
    } else {
      value = 'Off';
      subtitle = 'No net';
    }

    final active = wifi || mobile;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            wifi
                ? Icons.wifi_rounded
                : mobile
                    ? Icons.signal_cellular_alt_rounded
                    : Icons.wifi_off_rounded,
            color: active ? AppTheme.cyan : AppTheme.textSecondary,
            size: 16,
          ),
          const Gap(8),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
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
        color = AppTheme.green;
        value = 'Normal';
        subtitle = 'Sound on';
        break;
      case 'vibrate':
        icon = Icons.vibration_rounded;
        color = AppTheme.amber;
        value = 'Vibrate';
        subtitle = 'Muted';
        break;
      case 'silent':
        icon = Icons.volume_off_rounded;
        color = AppTheme.red;
        value = 'Silent';
        subtitle = 'DND/Silent';
        break;
      default:
        icon = Icons.volume_mute_rounded;
        color = AppTheme.textSecondary;
        value = '--';
        subtitle = 'Unknown';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: mode == 'silent'
              ? AppTheme.red.withValues(alpha: 0.4)
              : AppTheme.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const Gap(8),
          Text(
            value,
            style: const TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w500,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}

class _RecentNotificationsCard extends StatelessWidget {
  final List<SyncedNotification> items;
  final VoidCallback onOpenFeed;

  const _RecentNotificationsCard({
    required this.items,
    required this.onOpenFeed,
  });

  @override
  Widget build(BuildContext context) {
    final recent = items.take(3).toList();

    return BentoCard(
      color: AppTheme.card,
      borderColor: AppTheme.border,
      glowColor: AppTheme.blue,
      glowAlignment: Alignment.topRight,
      glowOpacity: 0.14,
      glowRadius: 1.0,
      borderRadius: 22,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppTheme.blue.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.inbox_rounded,
                  color: AppTheme.blueBright,
                  size: 18,
                ),
              ),
              const Gap(10),
              const Expanded(
                child: Text(
                  'Recent Notifications',
                  style: TextStyle(
                    color: AppTheme.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpenFeed,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.blueBright,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                child: const Text('See All'),
              ),
            ],
          ),
          const Gap(12),
          if (recent.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.cardAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppTheme.border),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    color: AppTheme.textSecondary,
                    size: 18,
                  ),
                  Gap(10),
                  Expanded(
                    child: Text(
                      'No synced notifications yet. New alerts will appear here.',
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            for (var i = 0; i < recent.length; i++) ...[
              _RecentNotificationRow(
                notification: recent[i],
                onTap: onOpenFeed,
              ),
              if (i < recent.length - 1)
                const Divider(
                  color: AppTheme.border,
                  height: 12,
                ),
            ],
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
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            AppIconWidget(packageName: notification.packageName, size: 36),
            const Gap(10),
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
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const Gap(6),
                      Text(
                        timeStr,
                        style: const TextStyle(
                          color: AppTheme.dim,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Gap(1),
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

class _GlowingStatusPill extends StatelessWidget {
  final String label;
  final Color color;

  const _GlowingStatusPill({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.42)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.7),
                  blurRadius: 6,
                ),
              ],
            ),
          ),
          const Gap(6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}
