import 'dart:async';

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
  bool _peerRinging = false;
  bool _stoppingRemoteRing = false;
  bool _togglingService = false;
  Timer? _peerRingTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkSystemState();
  }

  @override
  void dispose() {
    _peerRingTimer?.cancel();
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
        ref.read(telemetryServiceProvider).uploadMyTelemetry(force: true),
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
      _peerRingTimer?.cancel();
      _peerRingTimer = Timer(const Duration(seconds: 30), () {
        if (mounted) setState(() => _peerRinging = false);
      });
      if (mounted) {
        setState(() => _peerRinging = true);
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

  Future<void> _stopRemoteRing() async {
    if (_stoppingRemoteRing) return;
    setState(() => _stoppingRemoteRing = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(pairingServiceProvider).requestPeerStopRing();
      _peerRingTimer?.cancel();
      if (mounted) {
        setState(() => _peerRinging = false);
        messenger.showSnackBar(
          const SnackBar(content: Text('Stopped ringing on paired phone')),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not stop remote ring: $e')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _stoppingRemoteRing = false);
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
    final bento = context.bento;
    final settings = ref.watch(appSettingsProvider);
    final serviceRunning = ref.watch(serviceRunningProvider);
    final peerAsync = ref.watch(peerDeviceProvider);
    final feedAsync = ref.watch(notificationFeedProvider);
    final peer = peerAsync.valueOrNull;

    return Scaffold(
      backgroundColor: bento.bg,
      body: SafeArea(
        bottom: false,
        child: Stack(
          children: [
            if (bento.isDark)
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
                          bento.bg.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            RefreshIndicator(
              color: bento.blueBright,
              backgroundColor: bento.cardAlt,
              onRefresh: () async {
                await _checkSystemState();
                await _refreshPeerStatus();
              },
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
                children: [
                  _DashboardHeader(serviceRunning: serviceRunning),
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
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Gap(12),

                  _PeerStatusCard(
                    peer: peer,
                    remoteMuted: settings.remotePeerMuted,
                    refreshing: _refreshingPeer,
                    ringingPeer: _ringingPeer,
                    peerRinging: _peerRinging,
                    stoppingRemoteRing: _stoppingRemoteRing,
                    onRefresh: _refreshPeerStatus,
                    onToggleMute: _togglePeerMuted,
                    onRingPeer: _ringPeerDevice,
                    onStopRemoteRing: _stopRemoteRing,
                    onStopRing: _stopLocalRing,
                    onRepair: _repairOrShowCode,
                  ),
                  const Gap(12),

                  feedAsync.when(
                    data: (items) => _RecentNotificationsCard(
                      items: items,
                      onOpenFeed: widget.onOpenFeed,
                    ),
                    loading: () => BentoCard(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: bento.blueBright,
                          ),
                        ),
                      ),
                    ),
                    error: (_, _) => BentoCard(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        'Unable to load recent notifications.',
                        style: TextStyle(
                          color: bento.textSecondary,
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

  const _DashboardHeader({required this.serviceRunning});

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Row(
      children: [
        const NotifySyncLogo(size: 40, showBadge: true, badgeRadius: 13),
        const Gap(12),
        Expanded(
          child: Text(
            'NotifySync',
            style: TextStyle(
              color: bento.textPrimary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
            ),
          ),
        ),
        _GlowingStatusPill(
          label: serviceRunning ? 'Active' : 'Stopped',
          color: serviceRunning ? bento.green : bento.textSecondary,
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
    final bento = context.bento;
    return BentoCard(
      color: bento.isDark ? const Color(0xFF211A0E) : const Color(0xFFFFFBEB),
      borderColor: bento.amber.withValues(alpha: 0.45),
      borderRadius: 18,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: bento.amber.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              Icons.warning_amber_rounded,
              color: bento.amber,
              size: 20,
            ),
          ),
          const Gap(12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Notification Access Needed',
                  style: TextStyle(
                    color: bento.textPrimary,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Gap(2),
                Text(
                  'Grant access so this phone can sync alerts.',
                  style: TextStyle(
                    color: bento.textSecondary,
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
              foregroundColor: bento.amber,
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
    final bento = context.bento;
    final accent = serviceRunning ? bento.pink : bento.blue;
    return BentoCard(
      borderColor: serviceRunning
          ? bento.pink.withValues(alpha: bento.isDark ? 0.35 : 0.25)
          : bento.border,
      glowColor: accent,
      glowAlignment: const Alignment(0.85, -0.9),
      glowOpacity: serviceRunning ? 0.38 : 0.2,
      secondaryGlowColor: bento.blue,
      secondaryGlowAlignment: const Alignment(-0.9, 0.9),
      secondaryGlowOpacity: 0.16,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  'SYNC\nENGINE',
                  style: TextStyle(
                    color: bento.textPrimary,
                    fontSize: 15,
                    height: 1.15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                  ),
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
                          : (bento.isDark
                              ? const [Color(0xFF283042), Color(0xFF1B202C)]
                              : const [Color(0xFFE2E8F0), Color(0xFFCBD5E1)]),
                    ),
                    border: serviceRunning
                        ? null
                        : Border.all(color: bento.border, width: 1.2),
                    boxShadow: serviceRunning
                        ? [
                            BoxShadow(
                              color: bento.pink
                                  .withValues(alpha: 0.55 * bento.glowMult),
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
                          color: serviceRunning || bento.isDark
                              ? Colors.white
                              : bento.textPrimary,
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
                style: TextStyle(
                  color: bento.textPrimary,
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
                style: TextStyle(
                  color: bento.textSecondary,
                  fontSize: 10.5,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
          const Gap(12),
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
                      accentColor: bento.amber,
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
  final Color? accentColor;
  final VoidCallback onTap;

  const _DirectionPill({
    required this.label,
    required this.selected,
    this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final accent = accentColor ?? bento.blue;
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
                ? accent.withValues(alpha: bento.isDark ? 0.2 : 0.14)
                : bento.cardAlt,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.72)
                  : bento.border,
              width: 1,
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                style: TextStyle(
                  color: selected
                      ? (bento.isDark ? bento.textPrimary : accent)
                      : bento.textSecondary,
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

  const _BatteryHeroCard({required this.telemetry});

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final level = telemetry?.batteryLevel ?? -1;
    final charging = telemetry?.isCharging ?? false;
    final chargingType = (telemetry?.chargingType ?? 'none').toLowerCase();
    final levelColor = AnimatedBatteryMeter.colorForLevel(level, bento);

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
          Text(
            'BATTERY',
            style: TextStyle(
              color: bento.textSecondary,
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
              color: level >= 0 ? bento.textPrimary : bento.textSecondary,
              fontSize: 22,
              fontWeight: FontWeight.w800,
              height: 1.0,
            ),
          ),
          const Gap(4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: (charging ? bento.green : bento.cardAlt)
                  .withValues(alpha: charging ? 0.14 : 1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: charging
                    ? bento.green.withValues(alpha: 0.45)
                    : bento.border,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                chargeBadge,
                style: TextStyle(
                  color: charging ? bento.green : bento.textSecondary,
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
  final bool peerRinging;
  final bool stoppingRemoteRing;
  final VoidCallback onRefresh;
  final ValueChanged<bool> onToggleMute;
  final VoidCallback onRingPeer;
  final VoidCallback onStopRemoteRing;
  final VoidCallback onStopRing;
  final VoidCallback onRepair;

  const _PeerStatusCard({
    required this.peer,
    required this.remoteMuted,
    required this.refreshing,
    required this.ringingPeer,
    required this.peerRinging,
    required this.stoppingRemoteRing,
    required this.onRefresh,
    required this.onToggleMute,
    required this.onRingPeer,
    required this.onStopRemoteRing,
    required this.onStopRing,
    required this.onRepair,
  });

  String _formatLastSeen(DateTime? lastSeen) {
    if (lastSeen == null) return 'No updates yet';
    final diff = DateTime.now().difference(lastSeen);
    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return DateFormat('MMM d, h:mm a').format(lastSeen.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final telemetry = peer?.telemetry;
    final isOnline = peer?.isOnline ?? false;

    return BentoCard(
      glowColor: isOnline ? bento.green : null,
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
                  color: (isOnline ? bento.green : bento.cardAlt)
                      .withValues(alpha: isOnline ? 0.14 : 1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: isOnline
                        ? bento.green.withValues(alpha: 0.4)
                        : bento.border,
                  ),
                ),
                child: _PairedPhonesIcon(
                  color: isOnline ? bento.green : bento.textSecondary,
                  dotColor: isOnline ? bento.green : bento.dim,
                  size: 22,
                ),
              ),
              const Gap(12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PAIRED PHONE',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.7,
                      ),
                    ),
                    Text(
                      peer?.deviceName ?? 'Waiting for peer...',
                      style: TextStyle(
                        color: bento.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Last seen: ${_formatLastSeen(peer?.lastSeen ?? telemetry?.updatedAt)}',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              _GlowingStatusPill(
                label: isOnline ? 'Online' : 'Offline',
                color: isOnline ? bento.green : bento.textSecondary,
              ),
            ],
          ),
          const Gap(14),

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

          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: refreshing ? null : onRefresh,
                  style: OutlinedButton.styleFrom(
                    backgroundColor: bento.cardAlt,
                    foregroundColor: bento.textPrimary,
                    side: BorderSide(color: bento.border),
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
                        ? bento.blue.withValues(alpha: 0.16)
                        : bento.cardAlt,
                    foregroundColor:
                        remoteMuted ? bento.blueBright : bento.textPrimary,
                    side: BorderSide(
                      color: remoteMuted
                          ? bento.blue.withValues(alpha: 0.65)
                          : bento.border,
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

          Row(
            children: [
              Expanded(
                flex: 3,
                child: peerRinging
                    ? OutlinedButton.icon(
                        onPressed:
                            stoppingRemoteRing ? null : onStopRemoteRing,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: bento.red.withValues(alpha: 0.16),
                          foregroundColor: bento.red,
                          side: BorderSide(
                            color: bento.red.withValues(alpha: 0.6),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 11,
                          ),
                        ),
                        icon: stoppingRemoteRing
                            ? SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: bento.red,
                                ),
                              )
                            : const Icon(
                                Icons.notifications_off_rounded,
                                size: 17,
                              ),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Stop Remote Ring'),
                        ),
                      )
                    : OutlinedButton.icon(
                        onPressed: ringingPeer ? null : onRingPeer,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: bento.amber.withValues(alpha: 0.14),
                          foregroundColor: bento.amber,
                          side: BorderSide(
                            color: bento.amber.withValues(alpha: 0.48),
                          ),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 11,
                          ),
                        ),
                        icon: ringingPeer
                            ? SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: bento.amber,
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
                    backgroundColor: bento.cardAlt,
                    foregroundColor: bento.textSecondary,
                    side: BorderSide(color: bento.border),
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
    final bento = context.bento;
    final level = (telemetry?.signalLevel ?? -1).clamp(-1, 4);
    final simState = (telemetry?.simState ?? 'unknown').toLowerCase();
    final carrier = telemetry?.carrierName.trim() ?? '';
    final noService = simState == 'no_service' || simState == 'absent';

    final color = noService
        ? bento.red
        : level >= 2
            ? bento.green
            : level >= 1
                ? bento.amber
                : bento.textSecondary;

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
        color: bento.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bento.border),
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
              color: noService ? bento.red : bento.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: TextStyle(
              color: bento.textSecondary,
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
    final bento = context.bento;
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
              color: active ? color : bento.unlitBar,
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
    final bento = context.bento;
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
        color: bento.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: bento.border),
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
            color: active ? bento.cyan : bento.textSecondary,
            size: 16,
          ),
          const Gap(8),
          Text(
            value,
            style: TextStyle(
              color: bento.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: TextStyle(
              color: bento.textSecondary,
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
    final bento = context.bento;
    final mode = (telemetry?.ringerMode ?? 'unknown').toLowerCase();
    IconData icon;
    Color color;
    String value;
    String subtitle;

    switch (mode) {
      case 'normal':
        icon = Icons.volume_up_rounded;
        color = bento.green;
        value = 'Normal';
        subtitle = 'Sound on';
        break;
      case 'vibrate':
        icon = Icons.vibration_rounded;
        color = bento.amber;
        value = 'Vibrate';
        subtitle = 'Muted';
        break;
      case 'silent':
        icon = Icons.volume_off_rounded;
        color = bento.red;
        value = 'Silent';
        subtitle = 'DND/Silent';
        break;
      default:
        icon = Icons.volume_mute_rounded;
        color = bento.textSecondary;
        value = '--';
        subtitle = 'Unknown';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: bento.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: mode == 'silent'
              ? bento.red.withValues(alpha: 0.45)
              : bento.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 16),
          const Gap(8),
          Text(
            value,
            style: TextStyle(
              color: bento.textPrimary,
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(2),
          Text(
            subtitle,
            style: TextStyle(
              color: bento.textSecondary,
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
    final bento = context.bento;
    final recent = items.where((item) => !item.isDismissed).take(3).toList();

    return BentoCard(
      glowColor: bento.blue,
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
                  color: bento.blue.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(
                  Icons.inbox_rounded,
                  color: bento.blueBright,
                  size: 18,
                ),
              ),
              const Gap(10),
              Expanded(
                child: Text(
                  'Recent Notifications',
                  style: TextStyle(
                    color: bento.textPrimary,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              TextButton(
                onPressed: onOpenFeed,
                style: TextButton.styleFrom(
                  foregroundColor: bento.blueBright,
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
                color: bento.cardAlt,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: bento.border),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.notifications_none_rounded,
                    color: bento.textSecondary,
                    size: 18,
                  ),
                  const Gap(10),
                  Expanded(
                    child: Text(
                      'No synced notifications yet. New alerts will appear here.',
                      style: TextStyle(
                        color: bento.textSecondary,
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
                Divider(color: bento.divider, height: 12),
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
    final bento = context.bento;
    final timeStr = DateFormat('h:mm a').format(notification.timestamp.toLocal());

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
                          style: TextStyle(
                            color: bento.textPrimary,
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
                        style: TextStyle(
                          color: bento.dim,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const Gap(1),
                  Text(
                    notification.content,
                    style: TextStyle(
                      color: bento.textSecondary,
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
    final bento = context.bento;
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
                  color: color.withValues(alpha: 0.7 * bento.glowMult),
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

/// Crisp dual-smartphone icon representing phone-to-phone pairing.
class _PairedPhonesIcon extends StatelessWidget {
  final Color color;
  final Color dotColor;
  final double size;

  const _PairedPhonesIcon({
    required this.color,
    required this.dotColor,
    this.size = 22,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: CustomPaint(
        size: Size.square(size),
        painter: _PairedPhonesPainter(color: color, dotColor: dotColor),
      ),
    );
  }
}

class _PairedPhonesPainter extends CustomPainter {
  final Color color;
  final Color dotColor;

  const _PairedPhonesPainter({required this.color, required this.dotColor});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;

    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Left phone outline
    final leftRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.05, h * 0.14, w * 0.38, h * 0.72),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(leftRect, stroke);
    canvas.drawLine(
      Offset(w * 0.18, h * 0.74),
      Offset(w * 0.30, h * 0.74),
      stroke,
    );

    // Right phone outline
    final rightRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.57, h * 0.14, w * 0.38, h * 0.72),
      Radius.circular(w * 0.09),
    );
    canvas.drawRRect(rightRect, stroke);
    canvas.drawLine(
      Offset(w * 0.70, h * 0.74),
      Offset(w * 0.82, h * 0.74),
      stroke,
    );

    // Subtle sync dots between the two phones
    final dotPaint = Paint()
      ..color = dotColor
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(Offset(w * 0.50, h * 0.42), w * 0.042, dotPaint);
    canvas.drawCircle(Offset(w * 0.50, h * 0.58), w * 0.032, fill);
  }

  @override
  bool shouldRepaint(covariant _PairedPhonesPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.dotColor != dotColor;
  }
}
