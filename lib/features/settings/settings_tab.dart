import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/features/settings/app_selection_screen.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:notify_sync/services/update_service.dart';
import 'package:permission_handler/permission_handler.dart';

class SettingsTab extends ConsumerStatefulWidget {
  const SettingsTab({super.key});

  @override
  ConsumerState<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends ConsumerState<SettingsTab>
    with WidgetsBindingObserver {
  bool _listenerEnabled = false;
  bool _postNotificationsGranted = false;
  bool _phoneStateGranted = false;
  bool _locationGranted = false;
  bool _locationServiceEnabled = true;
  bool _hasPin = false;
  bool _checkingUpdate = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshStatuses();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _refreshStatuses();
    }
  }

  Future<void> _refreshStatuses() async {
    bool listener = false;
    bool notifPerm = false;
    bool phonePerm = false;
    bool locationPerm = false;
    bool locationEnabled = true;
    bool hasPin = false;
    final bridge = ref.read(nativeDeviceBridgeProvider);
    try {
      listener = await bridge.isNotificationListenerEnabled();
    } catch (_) {}
    try {
      notifPerm = await Permission.notification.isGranted;
    } catch (_) {}
    try {
      phonePerm = await Permission.phone.isGranted;
    } catch (_) {}
    try {
      final whenInUse = await Permission.locationWhenInUse.isGranted;
      final always = await Permission.locationAlways.isGranted;
      locationPerm = whenInUse || always;
    } catch (_) {}
    try {
      locationEnabled = await bridge.isLocationServiceEnabled();
    } catch (_) {}
    try {
      hasPin = await ref.read(appLockServiceProvider).hasPin();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _listenerEnabled = listener;
      _postNotificationsGranted = notifPerm;
      _phoneStateGranted = phonePerm;
      _locationGranted = locationPerm;
      _locationServiceEnabled = locationEnabled;
      _hasPin = hasPin;
    });
  }

  Future<void> _editDeviceName(String currentName) async {
    final messenger = ScaffoldMessenger.of(context);
    final result = await showDialog<String>(
      context: context,
      builder: (_) => _DeviceNameDialog(initialName: currentName),
    );
    if (result == null || result.isEmpty) return;
    await ref.read(appSettingsProvider.notifier).setDeviceName(result);
    ref.read(telemetryServiceProvider).uploadMyTelemetry().catchError((_) {});
    if (!mounted) return;
    messenger.showSnackBar(
      const SnackBar(content: Text('Device name updated')),
    );
  }

  Future<void> _pickAppLockTimeout(AppLockTimeout current) async {
    final bento = context.bento;
    final selected = await showModalBottomSheet<AppLockTimeout>(
      context: context,
      backgroundColor: bento.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Lock after',
                style: TextStyle(
                  color: bento.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final timeout in AppLockTimeout.values)
              ListTile(
                title: Text(timeout.label),
                trailing: timeout == current
                    ? Icon(Icons.check_rounded, color: bento.blueBright)
                    : null,
                onTap: () => Navigator.pop(ctx, timeout),
              ),
            const Gap(8),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref.read(appSettingsProvider.notifier).setAppLockTimeout(selected);
  }

  Future<void> _pickRetentionPolicy(RetentionPolicy current) async {
    final bento = context.bento;
    final selected = await showModalBottomSheet<RetentionPolicy>(
      context: context,
      backgroundColor: bento.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Text(
                'Keep history for',
                style: TextStyle(
                  color: bento.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            for (final policy in RetentionPolicy.values)
              ListTile(
                title: Text(policy.label),
                trailing: policy == current
                    ? Icon(Icons.check_rounded, color: bento.blueBright)
                    : null,
                onTap: () => Navigator.pop(ctx, policy),
              ),
            const Gap(8),
          ],
        ),
      ),
    );
    if (selected == null) return;
    await ref.read(appSettingsProvider.notifier).setRetentionPolicy(selected);
    await ref.read(syncEngineProvider).runRetentionCleanup();
  }

  Future<void> _confirmClearHistory() async {
    final bento = context.bento;
    final messenger = ScaffoldMessenger.of(context);
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear history'),
        content: const Text(
          'Delete synced notification history from this device only, or from both this device and the cloud?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx, 'local'),
            child: const Text('Local Only'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: bento.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, 'cloud'),
            child: const Text('Local + Cloud'),
          ),
        ],
      ),
    );
    if (choice == null || !mounted) return;
    try {
      await ref
          .read(syncEngineProvider)
          .clearHistory(clearCloud: choice == 'cloud');
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              choice == 'cloud'
                  ? 'Local and cloud history cleared'
                  : 'Local history cleared',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Could not clear history: $e')),
        );
      }
    }
  }

  Future<bool> _showSetPinDialog() async {
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SetPinDialog(
        hasExistingPin: _hasPin,
        onSavePin: (pin) => ref.read(appLockServiceProvider).setPin(pin),
      ),
    );

    if (saved == true && mounted) {
      setState(() => _hasPin = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App PIN saved')),
      );
      return true;
    }
    return false;
  }

  Future<void> _toggleAppLock(bool enable) async {
    if (enable && !_hasPin) {
      final bioAvailable =
          await ref.read(appLockServiceProvider).isBiometricAvailable();
      if (!bioAvailable) {
        final setPinOk = await _showSetPinDialog();
        if (!setPinOk) return;
      }
    }
    await ref.read(appSettingsProvider.notifier).setAppLockEnabled(enable);
  }

  Future<void> _removePin() async {
    final bento = context.bento;
    final messenger = ScaffoldMessenger.of(context);
    final lockEnabled = ref.read(appSettingsProvider).appLockEnabled;
    final lockService = ref.read(appLockServiceProvider);
    if (lockEnabled) {
      bool bioAvailable = false;
      try {
        bioAvailable = await lockService.isBiometricAvailable();
      } catch (_) {}
      if (!bioAvailable && mounted) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Remove PIN & disable lock?'),
            content: const Text(
              'No biometrics are available on this device. Removing your PIN will also turn off App Lock.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: bento.red,
                  foregroundColor: Colors.white,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Remove & Disable'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await ref.read(appSettingsProvider.notifier).setAppLockEnabled(false);
      }
    }
    await lockService.clearPin();
    if (!mounted) return;
    setState(() => _hasPin = false);
    messenger.showSnackBar(
      const SnackBar(content: Text('PIN removed')),
    );
  }

  Future<void> _confirmUnpair() async {
    final bento = context.bento;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unpair & revoke?'),
        content: const Text(
          'This disconnects both phones, removes the pairing key from this device, and stops syncing. You can pair again anytime.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: bento.red,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unpair & Revoke'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(pairingServiceProvider).unpairAndRevoke();
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(
          SnackBar(content: Text('Failed to unpair: $e')),
        );
      }
    }
  }

  Future<void> _requestNotificationPermission() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final status = await Permission.notification.request();
      if (!mounted) return;
      setState(() => _postNotificationsGranted = status.isGranted);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            status.isGranted
                ? 'Notification permission granted'
                : 'Permission denied — enable it in device Settings',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not request permission: $e')),
      );
    }
  }

  Future<void> _requestPhonePermission() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final status = await Permission.phone.request();
      if (!mounted) return;
      setState(() => _phoneStateGranted = status.isGranted);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            status.isGranted
                ? 'Phone state permission granted'
                : 'Permission denied — enable it in device Settings',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not request permission: $e')),
      );
    }
  }

  Future<void> _requestLocationPermission() async {
    final messenger = ScaffoldMessenger.of(context);
    final bridge = ref.read(nativeDeviceBridgeProvider);
    try {
      final whenInUse = await Permission.locationWhenInUse.request();
      bool granted = whenInUse.isGranted;
      if (whenInUse.isGranted) {
        try {
          final always = await Permission.locationAlways.request();
          granted = whenInUse.isGranted || always.isGranted;
        } catch (_) {}
      }
      bool serviceEnabled = true;
      try {
        serviceEnabled = await bridge.isLocationServiceEnabled();
      } catch (_) {}

      ref
          .read(telemetryServiceProvider)
          .uploadMyTelemetry(force: true)
          .catchError((_) {});

      if (!mounted) return;
      setState(() {
        _locationGranted = granted;
        _locationServiceEnabled = serviceEnabled;
      });
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            !granted
                ? 'Permission denied — enable it in device Settings'
                : !serviceEnabled
                    ? 'Enable phone Location toggle to display Wi-Fi name'
                    : 'Wi-Fi network name permission granted',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text('Could not request permission: $e')),
      );
    }
  }

  Future<void> _pickFindDeviceRingtone() async {
    final messenger = ScaffoldMessenger.of(context);
    final currentUri = ref.read(appSettingsProvider).findDeviceRingtoneUri;
    try {
      final picked = await ref
          .read(nativeDeviceBridgeProvider)
          .pickFindDeviceRingtone(currentUri: currentUri);
      if (picked == null || !mounted) return;
      await ref.read(appSettingsProvider.notifier).setFindDeviceRingtone(
            uri: picked['uri'],
            title: (picked['title']?.trim().isNotEmpty ?? false)
                ? picked['title']!.trim()
                : 'Default Alarm',
          );
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Ringtone updated')),
      );
    } catch (_) {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open ringtone picker')),
      );
    }
  }

  Future<void> _openGithubProfile() async {
    const url = 'https://github.com/bytebandit-07';
    final messenger = ScaffoldMessenger.of(context);
    bool opened = false;
    try {
      opened = await ref.read(nativeDeviceBridgeProvider).openUrl(url);
    } catch (_) {
      opened = false;
    }
    if (!opened && mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not open GitHub profile')),
      );
    }
  }

  Future<void> _checkForUpdates() async {
    if (_checkingUpdate) return;
    setState(() => _checkingUpdate = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final info = await ref.read(updateServiceProvider).checkForUpdate();
      if (!mounted) return;
      if (!info.hasUpdate) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'You are on the latest version (v${info.currentVersion})',
            ),
          ),
        );
        return;
      }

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
                                content:
                                    Text('Could not open download link'),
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
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not check for updates right now')),
      );
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final settings = ref.watch(appSettingsProvider);
    final controller = ref.read(appSettingsProvider.notifier);

    return Scaffold(
      backgroundColor: bento.bg,
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 112),
          children: [
            // Clean minimal header
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 22),
              child: Text(
                'Settings',
                style: TextStyle(
                  color: bento.textPrimary,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.4,
                ),
              ),
            ),

            // Appearance (Direct Pill Row — no card wrapper, no icons)
            const _SectionTitle('Appearance'),
            const Gap(12),
            Row(
              children: [
                for (var i = 0; i < AppThemeMode.values.length; i++) ...[
                  if (i > 0) const Gap(8),
                  _AppearancePill(
                    label: AppThemeMode.values[i].label,
                    selected: settings.themeMode == AppThemeMode.values[i],
                    onTap: () =>
                        controller.setThemeMode(AppThemeMode.values[i]),
                  ),
                ],
              ],
            ),
            const Gap(28),

            // Device & Sync
            const _SectionTitle('Device & Sync'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  title: 'Device name',
                  subtitle: settings.deviceName.isEmpty
                      ? 'My Phone'
                      : settings.deviceName,
                  onTap: () => _editDeviceName(settings.deviceName),
                ),
                _SettingsRow(
                  title: 'Synced apps',
                  subtitle: settings.allowAllApps
                      ? 'All apps'
                      : '${settings.allowedPackages.length} app${settings.allowedPackages.length == 1 ? '' : 's'} allowed',
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const AppSelectionScreen(),
                      ),
                    );
                  },
                ),
                _SettingsRow(
                  title: 'Keep history for',
                  subtitle: settings.retentionPolicy.label,
                  onTap: () => _pickRetentionPolicy(settings.retentionPolicy),
                ),
                _SettingsRow(
                  title: 'Clear notification history',
                  subtitle: 'Remove saved notifications from this phone or cloud',
                  onTap: _confirmClearHistory,
                ),
              ],
            ),
            const Gap(28),

            // Notifications
            const _SectionTitle('Notifications'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsToggleRow(
                  title: 'Status bar popups',
                  subtitle:
                      'Turn off to view synced alerts in the Feed tab only',
                  value: settings.showSystemPopups,
                  onChanged: (v) => controller.setShowSystemPopups(v),
                ),
                _SettingsToggleRow(
                  title: 'Popup sound',
                  subtitle: 'Play a sound when synced alerts arrive',
                  value: settings.popupSoundEnabled,
                  onChanged: settings.showSystemPopups
                      ? (v) => controller.setPopupSound(v)
                      : null,
                ),
                _SettingsToggleRow(
                  title: 'Hide content on lockscreen',
                  subtitle: 'Only show the app name until your phone unlocks',
                  value: settings.hideContentOnLockscreen,
                  onChanged: settings.showSystemPopups
                      ? (v) => controller.setHideContentOnLockscreen(v)
                      : null,
                ),
              ],
            ),
            const Gap(28),

            // Alerts & Find Device
            const _SectionTitle('Alerts & Find Device'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsToggleRow(
                  title: 'Low battery alert',
                  subtitle: 'Notify when your paired phone drops below 20%',
                  value: settings.lowBatteryAlert,
                  onChanged: (v) => controller.setLowBatteryAlert(v),
                ),
                _SettingsToggleRow(
                  title: 'Full charge alert',
                  subtitle: 'Notify when your paired phone reaches 100%',
                  value: settings.fullChargeAlert,
                  onChanged: (v) => controller.setFullChargeAlert(v),
                ),
                _SettingsToggleRow(
                  title: 'Device offline alert',
                  subtitle: 'Notify if your paired phone stops checking in',
                  value: settings.offlineAlert,
                  onChanged: (v) => controller.setOfflineAlert(v),
                ),
                _SettingsRow(
                  title: 'Find My Device ringtone',
                  subtitle: settings.findDeviceRingtoneTitle,
                  onTap: _pickFindDeviceRingtone,
                ),
              ],
            ),
            const Gap(28),

            // Security
            const _SectionTitle('Security'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsToggleRow(
                  title: 'App lock',
                  subtitle:
                      'Ask for fingerprint or PIN when opening NotifySync',
                  value: settings.appLockEnabled,
                  onChanged: _toggleAppLock,
                ),
                _SettingsRow(
                  title: 'Lock after',
                  subtitle: settings.appLockTimeout.label,
                  enabled: settings.appLockEnabled,
                  onTap: settings.appLockEnabled
                      ? () => _pickAppLockTimeout(settings.appLockTimeout)
                      : null,
                ),
                _SettingsRow(
                  title: _hasPin ? 'Change PIN' : 'Set PIN',
                  subtitle:
                      _hasPin ? 'PIN fallback is active' : 'No PIN configured',
                  onTap: _showSetPinDialog,
                ),
                if (_hasPin)
                  _SettingsRow(
                    title: 'Remove PIN',
                    subtitle: 'Delete the saved fallback PIN from this phone',
                    onTap: _removePin,
                  ),
              ],
            ),
            const Gap(28),

            // Permissions & Background
            const _SectionTitle('Permissions & Background'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  title: 'Notification access',
                  subtitle: 'Read and share incoming notifications',
                  trailing: _PermissionStatus(
                    granted: _listenerEnabled,
                    label: _listenerEnabled ? 'Granted' : 'Enable',
                  ),
                  onTap: () => ref
                      .read(nativeDeviceBridgeProvider)
                      .openNotificationListenerSettings(),
                ),
                _SettingsRow(
                  title: 'System alerts',
                  subtitle: 'Show synced alerts and status notices',
                  trailing: _PermissionStatus(
                    granted: _postNotificationsGranted,
                    label: _postNotificationsGranted ? 'Allowed' : 'Allow',
                  ),
                  onTap: _requestNotificationPermission,
                ),
                _SettingsRow(
                  title: 'Cellular signal',
                  subtitle: 'Report signal strength and carrier name',
                  trailing: _PermissionStatus(
                    granted: _phoneStateGranted,
                    label: _phoneStateGranted ? 'Granted' : 'Allow',
                  ),
                  onTap: _requestPhonePermission,
                ),
                _SettingsRow(
                  title: 'Wi-Fi network name',
                  subtitle: (_locationGranted && !_locationServiceEnabled)
                      ? 'Enable phone Location toggle to display Wi-Fi name'
                      : 'Show the connected Wi-Fi name on Dashboard',
                  trailing: _PermissionStatus(
                    granted: _locationGranted && _locationServiceEnabled,
                    label: !_locationGranted
                        ? 'Allow'
                        : (!_locationServiceEnabled ? 'GPS Off' : 'Granted'),
                  ),
                  onTap: _requestLocationPermission,
                ),
                _SettingsRow(
                  title: 'Background battery',
                  subtitle: 'Allow unrestricted running so sync stays reliable',
                  trailing: _PermissionStatus(
                    granted: false,
                    label: 'Configure',
                  ),
                  onTap: () => ref
                      .read(nativeDeviceBridgeProvider)
                      .openOemBatterySettings(),
                ),
              ],
            ),
            const Gap(28),

            // About
            const _SectionTitle('About'),
            const Gap(10),
            _SettingsGroup(
              children: [
                _SettingsRow(
                  title: 'Check for updates',
                  subtitle: 'Current version v${UpdateService.currentVersion}',
                  trailing: _checkingUpdate
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : null,
                  onTap: _checkingUpdate ? null : _checkForUpdates,
                ),
              ],
            ),
            const Gap(20),

            // Standalone Destructive Card (matches Sign out reference card)
            BentoCard(
              padding: EdgeInsets.zero,
              borderRadius: 18,
              onTap: _confirmUnpair,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Row(
                  children: [
                    Icon(
                      Icons.link_off_rounded,
                      color: bento.red,
                      size: 20,
                    ),
                    const Gap(14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Unpair & revoke',
                            style: TextStyle(
                              color: bento.red,
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Gap(3),
                          Text(
                            'Disconnects both phones and stops syncing on this device',
                            style: TextStyle(
                              color: bento.textSecondary,
                              fontSize: 12.5,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Gap(8),
                    Icon(
                      Icons.chevron_right_rounded,
                      color: bento.dim,
                      size: 19,
                    ),
                  ],
                ),
              ),
            ),
            const Gap(20),

            // Footer privacy note & version
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Your notifications are encrypted and shared only between your paired phones.',
                    style: TextStyle(
                      color: bento.textSecondary,
                      fontSize: 12.5,
                      height: 1.4,
                    ),
                  ),
                  const Gap(8),
                  Text(
                    'NotifySync ${UpdateService.currentVersion}',
                    style: TextStyle(
                      color: bento.dim,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const Gap(22),

            // Animated GitHub Developer Nameplate
            _AnimatedGithubNameplate(
              username: 'bytebandit-07',
              onTap: _openGithubProfile,
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;

  const _SectionTitle(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: Text(
        title,
        style: TextStyle(
          color: context.bento.textPrimary,
          fontSize: 17.5,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
        ),
      ),
    );
  }
}

class _AppearancePill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _AppearancePill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? bento.textPrimary : bento.card,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? bento.textPrimary : bento.border,
              width: 1,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? bento.bg : bento.textSecondary,
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final List<Widget> children;

  const _SettingsGroup({required this.children});

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return BentoCard(
      padding: EdgeInsets.zero,
      borderRadius: 18,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            children[i],
            if (i < children.length - 1)
              Divider(
                height: 1,
                thickness: 1,
                indent: 18,
                endIndent: 18,
                color: bento.divider,
              ),
          ],
        ],
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool enabled;

  const _SettingsRow({
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: enabled
                        ? bento.textPrimary
                        : bento.textPrimary.withValues(alpha: 0.4),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const Gap(3),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: enabled
                          ? bento.textSecondary
                          : bento.textSecondary.withValues(alpha: 0.4),
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Gap(12),
          trailing ??
              Icon(
                Icons.chevron_right_rounded,
                color: bento.dim,
                size: 19,
              ),
        ],
      ),
    );

    if (onTap == null || !enabled) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: content),
    );
  }
}

class _SettingsToggleRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const _SettingsToggleRow({
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final enabled = onChanged != null;
    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: enabled
                        ? bento.textPrimary
                        : bento.textPrimary.withValues(alpha: 0.4),
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const Gap(3),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      color: enabled
                          ? bento.textSecondary
                          : bento.textSecondary.withValues(alpha: 0.4),
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const Gap(12),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );

    if (!enabled) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onChanged!(!value),
        child: content,
      ),
    );
  }
}

class _PermissionStatus extends StatelessWidget {
  final bool granted;
  final String label;

  const _PermissionStatus({required this.granted, required this.label});

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: granted ? bento.green : bento.blueBright,
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (!granted) ...[
          const Gap(2),
          Icon(
            Icons.chevron_right_rounded,
            color: bento.dim,
            size: 18,
          ),
        ],
      ],
    );
  }
}

/// Horizontal Red & Black GitHub nameplate featuring a continuously rotating
/// crimson-red sweep-gradient ring strip around the author handle.
class _AnimatedGithubNameplate extends StatefulWidget {
  final String username;
  final VoidCallback onTap;

  const _AnimatedGithubNameplate({
    required this.username,
    required this.onTap,
  });

  @override
  State<_AnimatedGithubNameplate> createState() =>
      _AnimatedGithubNameplateState();
}

class _AnimatedGithubNameplateState extends State<_AnimatedGithubNameplate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4800),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final disableAnims =
        MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (disableAnims) {
      if (_controller.isAnimating) _controller.stop();
      _controller.value = 0.0;
    } else if (!_controller.isAnimating) {
      _controller.repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(24);
    const matteBlack = Color(0xFF0D0D0F);
    const redBright = Color(0xFFFF1F40);

    return Container(
      height: 92,
      decoration: BoxDecoration(
        color: matteBlack,
        borderRadius: radius,
        border: Border.all(
          color: const Color(0xFF232329),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.55),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          children: [
            // Rotating 360-degree crimson-red ring strip
            Positioned.fill(
              child: AnimatedBuilder(
                animation: _controller,
                builder: (context, _) => CustomPaint(
                  painter: _RotatingCrimsonRingPainter(
                    progress: _controller.value,
                  ),
                ),
              ),
            ),
            // Matte black left-side readability scrim
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    stops: [0.0, 0.48, 0.68],
                    colors: [
                      Color(0xF20D0D0F),
                      Color(0xC80D0D0F),
                      Color(0x000D0D0F),
                    ],
                  ),
                ),
              ),
            ),
            // Subtle top inner glass hairline
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.14),
                      redBright.withValues(alpha: 0.35),
                    ],
                  ),
                ),
              ),
            ),
            // Subtle crimson outer hairline border accent
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: radius,
                    border: Border.all(
                      color: redBright.withValues(alpha: 0.22),
                      width: 1,
                    ),
                  ),
                ),
              ),
            ),
            Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: widget.onTap,
                borderRadius: radius,
                splashColor: redBright.withValues(alpha: 0.16),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF141418),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: redBright.withValues(alpha: 0.45),
                            width: 1,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: redBright.withValues(alpha: 0.22),
                              blurRadius: 12,
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 26,
                          height: 26,
                          child: CustomPaint(
                            painter: _GithubMarkPainter(color: Colors.white),
                          ),
                        ),
                      ),
                      const Gap(15),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'MADE BY',
                              style: TextStyle(
                                color: Color(0xFFA1A1AA),
                                fontSize: 9.5,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.4,
                              ),
                            ),
                            const Gap(2),
                            Text(
                              widget.username,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.3,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              'github.com/${widget.username}',
                              style: const TextStyle(
                                color: Color(0xFFA1A1AA),
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: matteBlack.withValues(alpha: 0.78),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: redBright.withValues(alpha: 0.5),
                            width: 1,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.north_east_rounded,
                          color: Colors.white,
                          size: 16,
                        ),
                      ),
                    ],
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

class _RotatingCrimsonRingPainter extends CustomPainter {
  final double progress;

  const _RotatingCrimsonRingPainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.62, size.height * 0.50);
    final orbitDiameter = size.width * 1.05;
    final ringRadius = (orbitDiameter * 0.72) / 2;
    const stripWidth = 44.0;
    final ringRect = Rect.fromCircle(center: center, radius: ringRadius);
    final rotation = progress * math.pi * 2;

    const matteBlack = Color(0xFF0D0D0F);
    const redBright = Color(0xFFFF1F40);
    const redGlow = Color(0xFFFF4D6A);
    const redVelvet = Color(0xFFB80D26);
    const redDeep = Color(0xFF5C0613);

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(rotation);
    canvas.translate(-center.dx, -center.dy);

    // 1. Soft crimson glow behind the rotating strip
    final glowPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stripWidth * 1.45
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
      ..shader = const SweepGradient(
        colors: [
          Color(0x8CFF1F40),
          Color(0x47B80D26),
          Color(0x000D0D0F),
          Color(0x4DB80D26),
          Color(0x8CFF1F40),
        ],
        stops: [0.0, 0.24, 0.52, 0.80, 1.0],
      ).createShader(ringRect);
    canvas.drawCircle(center, ringRadius, glowPaint);

    // 2. Main velvety crimson-red sweep-gradient strip ring
    final mainPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stripWidth
      ..shader = SweepGradient(
        colors: [
          redBright.withValues(alpha: 0.96),
          redVelvet.withValues(alpha: 0.92),
          redDeep.withValues(alpha: 0.25),
          matteBlack.withValues(alpha: 0.0),
          redDeep.withValues(alpha: 0.12),
          redVelvet.withValues(alpha: 0.88),
          redBright.withValues(alpha: 0.96),
        ],
        stops: const [0.0, 0.18, 0.36, 0.50, 0.68, 0.85, 1.0],
      ).createShader(ringRect);
    canvas.drawCircle(center, ringRadius, mainPaint);

    // 3. Crisp inner razor crimson highlight edge
    final rimRadius = ringRadius - stripWidth * 0.46;
    final rimPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..shader = SweepGradient(
        colors: [
          redGlow.withValues(alpha: 0.90),
          redBright.withValues(alpha: 0.45),
          matteBlack.withValues(alpha: 0.0),
          matteBlack.withValues(alpha: 0.0),
          redBright.withValues(alpha: 0.70),
          redGlow.withValues(alpha: 0.90),
        ],
        stops: const [0.0, 0.20, 0.45, 0.78, 0.92, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: rimRadius));
    canvas.drawCircle(center, rimRadius, rimPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RotatingCrimsonRingPainter oldDelegate) {
    return oldDelegate.progress != progress;
  }
}

class _GithubMarkPainter extends CustomPainter {
  final Color color;

  const _GithubMarkPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.width, size.height) / 24.0;
    final path = Path()
      ..moveTo(12 * s, 0.8 * s)
      ..cubicTo(5.7 * s, 0.8 * s, 0.6 * s, 5.9 * s, 0.6 * s, 12.2 * s)
      ..cubicTo(0.6 * s, 17.25 * s, 3.85 * s, 21.5 * s, 8.38 * s, 23.0 * s)
      ..cubicTo(8.95 * s, 23.1 * s, 9.16 * s, 22.76 * s, 9.16 * s, 22.46 * s)
      ..cubicTo(9.16 * s, 22.19 * s, 9.15 * s, 21.3 * s, 9.14 * s, 20.36 * s)
      ..cubicTo(5.98 * s, 21.05 * s, 5.31 * s, 19.02 * s, 5.31 * s, 19.02 * s)
      ..cubicTo(4.79 * s, 17.7 * s, 4.05 * s, 17.35 * s, 4.05 * s, 17.35 * s)
      ..cubicTo(3.02 * s, 16.65 * s, 4.13 * s, 16.66 * s, 4.13 * s, 16.66 * s)
      ..cubicTo(5.27 * s, 16.74 * s, 5.87 * s, 17.83 * s, 5.87 * s, 17.83 * s)
      ..cubicTo(6.88 * s, 19.56 * s, 8.53 * s, 19.06 * s, 9.18 * s, 18.77 * s)
      ..cubicTo(9.28 * s, 18.04 * s, 9.57 * s, 17.54 * s, 9.9 * s, 17.25 * s)
      ..cubicTo(7.37 * s, 16.96 * s, 4.71 * s, 15.99 * s, 4.71 * s, 11.63 * s)
      ..cubicTo(4.71 * s, 10.39 * s, 5.15 * s, 9.37 * s, 5.88 * s, 8.58 * s)
      ..cubicTo(5.76 * s, 8.29 * s, 5.37 * s, 7.13 * s, 5.99 * s, 5.56 * s)
      ..cubicTo(5.99 * s, 5.56 * s, 6.95 * s, 5.25 * s, 9.13 * s, 6.73 * s)
      ..cubicTo(10.04 * s, 6.48 * s, 11.02 * s, 6.35 * s, 12.0 * s, 6.35 * s)
      ..cubicTo(12.98 * s, 6.35 * s, 13.96 * s, 6.48 * s, 14.87 * s, 6.73 * s)
      ..cubicTo(17.05 * s, 5.25 * s, 18.01 * s, 5.56 * s, 18.01 * s, 5.56 * s)
      ..cubicTo(18.63 * s, 7.13 * s, 18.24 * s, 8.29 * s, 18.12 * s, 8.58 * s)
      ..cubicTo(18.85 * s, 9.37 * s, 19.29 * s, 10.39 * s, 19.29 * s, 11.63 * s)
      ..cubicTo(19.29 * s, 16.0 * s, 16.62 * s, 16.96 * s, 14.08 * s, 17.24 * s)
      ..cubicTo(14.49 * s, 17.59 * s, 14.85 * s, 18.29 * s, 14.85 * s, 19.35 * s)
      ..cubicTo(14.85 * s, 20.88 * s, 14.84 * s, 22.11 * s, 14.84 * s, 22.46 * s)
      ..cubicTo(14.84 * s, 22.76 * s, 15.05 * s, 23.11 * s, 15.63 * s, 23.0 * s)
      ..cubicTo(20.16 * s, 21.49 * s, 23.4 * s, 17.24 * s, 23.4 * s, 12.2 * s)
      ..cubicTo(23.4 * s, 5.9 * s, 18.3 * s, 0.8 * s, 12 * s, 0.8 * s)
      ..close();

    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.fill
        ..isAntiAlias = true,
    );
  }

  @override
  bool shouldRepaint(covariant _GithubMarkPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

class _DeviceNameDialog extends StatefulWidget {
  final String initialName;

  const _DeviceNameDialog({required this.initialName});

  @override
  State<_DeviceNameDialog> createState() => _DeviceNameDialogState();
}

class _DeviceNameDialogState extends State<_DeviceNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Device name'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Nickname',
          hintText: 'e.g. Primary Phone',
        ),
        onSubmitted: (value) => Navigator.pop(context, value.trim()),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _SetPinDialog extends StatefulWidget {
  final bool hasExistingPin;
  final Future<void> Function(String pin) onSavePin;

  const _SetPinDialog({
    required this.hasExistingPin,
    required this.onSavePin,
  });

  @override
  State<_SetPinDialog> createState() => _SetPinDialogState();
}

class _SetPinDialogState extends State<_SetPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  final TextEditingController _confirmController = TextEditingController();
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final pin = _pinController.text.trim();
    final confirm = _confirmController.text.trim();
    if (!RegExp(r'^[0-9]{4,8}$').hasMatch(pin)) {
      setState(() => _error = 'PIN must be 4-8 digits (numbers only).');
      return;
    }
    if (pin != confirm) {
      setState(() => _error = 'PINs do not match.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSavePin(pin);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'Failed to save PIN.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.hasExistingPin ? 'Change app PIN' : 'Set app PIN'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _pinController,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            maxLength: 8,
            decoration: const InputDecoration(
              labelText: 'New PIN (4-8 digits)',
              counterText: '',
            ),
          ),
          const Gap(12),
          TextField(
            controller: _confirmController,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            maxLength: 8,
            decoration: InputDecoration(
              labelText: 'Confirm PIN',
              counterText: '',
              errorText: _error,
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save PIN'),
        ),
      ],
    );
  }
}
