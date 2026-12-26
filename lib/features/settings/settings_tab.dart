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
    bool hasPin = false;
    try {
      listener = await ref
          .read(nativeDeviceBridgeProvider)
          .isNotificationListenerEnabled();
    } catch (_) {}
    try {
      notifPerm = await Permission.notification.isGranted;
    } catch (_) {}
    try {
      phonePerm = await Permission.phone.isGranted;
    } catch (_) {}
    try {
      locationPerm = await Permission.locationWhenInUse.isGranted;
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
                'Lock After',
                style: TextStyle(
                  color: bento.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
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
                'Auto-Cleanup Retention',
                style: TextStyle(
                  color: bento.textPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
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
        title: const Text('Clear History'),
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

  Future<void> _confirmUnpair() async {
    final bento = context.bento;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Unpair & Revoke?'),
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
    try {
      final status = await Permission.locationWhenInUse.request();
      if (!mounted) return;
      setState(() => _locationGranted = status.isGranted);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            status.isGranted
                ? 'Wi-Fi network name permission granted'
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
              title: Text('Update Available (v${info.latestVersion})'),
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
          children: [
            // Header
            Padding(
              padding: const EdgeInsets.only(bottom: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Settings',
                    style: TextStyle(
                      color: bento.textPrimary,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.3,
                    ),
                  ),
                  const Gap(2),
                  Text(
                    'DEVICE & PRIVACY',
                    style: TextStyle(
                      color: bento.cyan,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                ],
              ),
            ),

            // Appearance (Dark / Light / System)
            const _SectionHeader('Appearance'),
            BentoCard(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _SettingsIconBadge(
                        icon: Icons.palette_outlined,
                        color: bento.purple,
                      ),
                      const Gap(12),
                      Expanded(
                        child: Text(
                          'Theme',
                          style: TextStyle(
                            color: bento.textPrimary,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Gap(12),
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: bento.cardInput,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: bento.border),
                    ),
                    child: Row(
                      children: [
                        for (final mode in AppThemeMode.values)
                          Expanded(
                            child: _ThemeModeChip(
                              label: mode.label,
                              icon: mode == AppThemeMode.dark
                                  ? Icons.dark_mode_rounded
                                  : mode == AppThemeMode.light
                                      ? Icons.light_mode_rounded
                                      : Icons.brightness_auto_rounded,
                              selected: settings.themeMode == mode,
                              onTap: () => controller.setThemeMode(mode),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Gap(20),

            // Device & Sync Filter
            const _SectionHeader('Device & Sync Filter'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.smartphone_rounded,
                      color: bento.blueBright,
                    ),
                    title: const Text(
                      'Device Name',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      settings.deviceName.isEmpty
                          ? 'My Phone'
                          : settings.deviceName,
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.edit_outlined, size: 18),
                    onTap: () => _editDeviceName(settings.deviceName),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.apps_rounded,
                      color: bento.green,
                    ),
                    title: const Text(
                      'Target App Selection',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      settings.allowAllApps
                          ? 'All Apps'
                          : '${settings.allowedPackages.length} app${settings.allowedPackages.length == 1 ? '' : 's'} allowed',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const AppSelectionScreen(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const Gap(20),

            // History & Auto-Cleanup
            const _SectionHeader('History & Auto-Cleanup'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.auto_delete_outlined,
                      color: bento.purple,
                    ),
                    title: const Text(
                      'Keep History For',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      settings.retentionPolicy.label,
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _pickRetentionPolicy(settings.retentionPolicy),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.delete_outline_rounded,
                      color: bento.red,
                    ),
                    title: const Text(
                      'Clear Notification History',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Remove local or cloud history',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    onTap: _confirmClearHistory,
                  ),
                ],
              ),
            ),
            const Gap(20),

            // Receiver Popups
            const _SectionHeader('Receiver Popups'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.notifications_active_outlined,
                      color: bento.blueBright,
                    ),
                    title: const Text(
                      'Show Status Bar Popups',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Turn off to view synced notifications in the app Feed only',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.showSystemPopups,
                    onChanged: (v) => controller.setShowSystemPopups(v),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.volume_up_outlined,
                      color: bento.purple,
                    ),
                    title: const Text(
                      'Popup Sound',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Play a sound when synced alerts arrive',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.popupSoundEnabled,
                    onChanged: settings.showSystemPopups
                        ? (v) => controller.setPopupSound(v)
                        : null,
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.visibility_off_outlined,
                      color: bento.cyan,
                    ),
                    title: const Text(
                      'Hide Content on Lockscreen',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Only show app name until your phone is unlocked',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.hideContentOnLockscreen,
                    onChanged: settings.showSystemPopups
                        ? (v) => controller.setHideContentOnLockscreen(v)
                        : null,
                  ),
                ],
              ),
            ),
            const Gap(20),

            // Smart Alerts
            const _SectionHeader('Smart Alerts'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.battery_alert_outlined,
                      color: bento.amber,
                    ),
                    title: const Text(
                      'Low Battery Alert (<20%)',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Notify when paired phone battery is low',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.lowBatteryAlert,
                    onChanged: (v) => controller.setLowBatteryAlert(v),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.battery_charging_full_rounded,
                      color: bento.green,
                    ),
                    title: const Text(
                      'Full Charge Alert (100%)',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Notify when paired phone is fully charged',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.fullChargeAlert,
                    onChanged: (v) => controller.setFullChargeAlert(v),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.cloud_off_rounded,
                      color: bento.pink,
                    ),
                    title: const Text(
                      'Device Offline Alert',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Notify if paired phone stops checking in',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.offlineAlert,
                    onChanged: (v) => controller.setOfflineAlert(v),
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.music_note_rounded,
                      color: bento.pink,
                    ),
                    title: const Text(
                      'Find My Device Ringtone',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      settings.findDeviceRingtoneTitle,
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _pickFindDeviceRingtone,
                  ),
                ],
              ),
            ),
            const Gap(20),

            // Permissions & Background
            const _SectionHeader('Permissions & Background'),
            BentoCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _WizardItem(
                    icon: Icons.notifications_outlined,
                    accent: bento.blueBright,
                    title: 'Notification Access',
                    description: 'Read and sync incoming notifications.',
                    done: _listenerEnabled,
                    actionLabel: _listenerEnabled ? 'Granted' : 'Enable',
                    onPressed: () => ref
                        .read(nativeDeviceBridgeProvider)
                        .openNotificationListenerSettings(),
                  ),
                  const Gap(10),
                  _WizardItem(
                    icon: Icons.campaign_outlined,
                    accent: bento.purple,
                    title: 'System Alerts',
                    description:
                        'Display mirrored notifications and device alerts.',
                    done: _postNotificationsGranted,
                    actionLabel: _postNotificationsGranted ? 'Allowed' : 'Allow',
                    onPressed: _requestNotificationPermission,
                  ),
                  const Gap(10),
                  _WizardItem(
                    icon: Icons.signal_cellular_alt_rounded,
                    accent: bento.green,
                    title: 'Network & Signal Telemetry',
                    description:
                        'Report cellular signal strength and carrier status.',
                    done: _phoneStateGranted,
                    actionLabel: _phoneStateGranted ? 'Granted' : 'Allow',
                    onPressed: _requestPhonePermission,
                  ),
                  const Gap(10),
                  _WizardItem(
                    icon: Icons.wifi_rounded,
                    accent: bento.cyan,
                    title: 'Wi-Fi Network Name',
                    description: 'Display the connected Wi-Fi network name.',
                    done: _locationGranted,
                    actionLabel: _locationGranted ? 'Granted' : 'Allow',
                    onPressed: _requestLocationPermission,
                  ),
                  const Gap(10),
                  _WizardItem(
                    icon: Icons.bolt_rounded,
                    accent: bento.amber,
                    title: 'Background Activity',
                    description:
                        'Disable battery restrictions to keep sync and Find My Device reliable.',
                    done: false,
                    actionLabel: 'Configure',
                    onPressed: () => ref
                        .read(nativeDeviceBridgeProvider)
                        .openOemBatterySettings(),
                  ),
                ],
              ),
            ),
            const Gap(20),

            // Security
            const _SectionHeader('Security'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  SwitchListTile(
                    secondary: _SettingsIconBadge(
                      icon: Icons.fingerprint_rounded,
                      color: bento.purple,
                    ),
                    title: const Text(
                      'Biometric / PIN App Lock',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      'Require unlock when opening or resuming NotifySync',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 11.5,
                      ),
                    ),
                    value: settings.appLockEnabled,
                    onChanged: _toggleAppLock,
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  ListTile(
                    enabled: settings.appLockEnabled,
                    leading: _SettingsIconBadge(
                      icon: Icons.timer_outlined,
                      color: bento.cyan,
                    ),
                    title: const Text(
                      'Lock After',
                      style:
                          TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                    subtitle: Text(
                      settings.appLockTimeout.label,
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: settings.appLockEnabled
                        ? () => _pickAppLockTimeout(settings.appLockTimeout)
                        : null,
                  ),
                  const Divider(indent: 64, endIndent: 14),
                  ListTile(
                    leading: _SettingsIconBadge(
                      icon: Icons.pin_outlined,
                      color: bento.blueBright,
                    ),
                    title: Text(
                      _hasPin ? 'Change PIN' : 'Set PIN',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Text(
                      _hasPin ? 'PIN fallback is active' : 'No PIN configured',
                      style: TextStyle(
                        color: bento.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: _showSetPinDialog,
                  ),
                  if (_hasPin) ...[
                    const Divider(indent: 64, endIndent: 14),
                    ListTile(
                      leading: _SettingsIconBadge(
                        icon: Icons.lock_reset_rounded,
                        color: bento.amber,
                      ),
                      title: const Text(
                        'Remove PIN',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 14,
                        ),
                      ),
                      onTap: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final lockEnabled =
                            ref.read(appSettingsProvider).appLockEnabled;
                        final lockService = ref.read(appLockServiceProvider);
                        if (lockEnabled) {
                          bool bioAvailable = false;
                          try {
                            bioAvailable =
                                await lockService.isBiometricAvailable();
                          } catch (_) {}
                          if (!bioAvailable && mounted) {
                            final confirmed = await showDialog<bool>(
                              context: this.context,
                              builder: (ctx) => AlertDialog(
                                title:
                                    const Text('Remove PIN & Disable Lock?'),
                                content: const Text(
                                  'No biometrics are available on this device. Removing your PIN will also disable App Lock.',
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
                            await ref
                                .read(appSettingsProvider.notifier)
                                .setAppLockEnabled(false);
                          }
                        }
                        await lockService.clearPin();
                        if (!mounted) return;
                        setState(() => _hasPin = false);
                        messenger.showSnackBar(
                          const SnackBar(content: Text('PIN removed')),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
            const Gap(16),

            // App Updates
            const _SectionHeader('App Updates'),
            BentoCard(
              padding: EdgeInsets.zero,
              child: ListTile(
                leading: _SettingsIconBadge(
                  icon: Icons.system_update_rounded,
                  color: bento.blue,
                ),
                title: const Text(
                  'Check for Updates',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  'Current version v${UpdateService.currentVersion}',
                  style: TextStyle(
                    color: bento.textSecondary,
                    fontSize: 12,
                  ),
                ),
                trailing: _checkingUpdate
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right_rounded),
                onTap: _checkingUpdate ? null : _checkForUpdates,
              ),
            ),
            const Gap(16),

            OutlinedButton.icon(
              onPressed: _confirmUnpair,
              style: OutlinedButton.styleFrom(
                backgroundColor: bento.isDark
                    ? const Color(0xFF1E1316)
                    : const Color(0xFFFEF2F2),
                foregroundColor: bento.red,
                side: BorderSide(
                  color: bento.red.withValues(alpha: 0.55),
                  width: 1.2,
                ),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.link_off_rounded, size: 18),
              label: const Text(
                'Unpair & Revoke',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;

  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: bento.textSecondary,
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

class _SettingsIconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;

  const _SettingsIconBadge({required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: color.withValues(alpha: 0.28),
          width: 1,
        ),
      ),
      child: Icon(icon, color: color, size: 18),
    );
  }
}

class _ThemeModeChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeModeChip({
    required this.label,
    required this.icon,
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
        borderRadius: BorderRadius.circular(9),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? bento.blue.withValues(alpha: bento.isDark ? 0.2 : 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            border: Border.all(
              color: selected
                  ? bento.blue.withValues(alpha: 0.6)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 14,
                color: selected ? bento.blueBright : bento.textSecondary,
              ),
              const Gap(4),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? (bento.isDark ? bento.textPrimary : bento.blue)
                          : bento.textSecondary,
                      fontSize: 12,
                      fontWeight:
                          selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WizardItem extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String title;
  final String description;
  final bool done;
  final String actionLabel;
  final VoidCallback onPressed;

  const _WizardItem({
    required this.icon,
    required this.accent,
    required this.title,
    required this.description,
    required this.done,
    required this.actionLabel,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final badgeColor = done ? bento.green : accent;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bento.cardAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: done ? bento.green.withValues(alpha: 0.4) : bento.border,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _SettingsIconBadge(
                icon: done ? Icons.check_rounded : icon,
                color: badgeColor,
              ),
              const Gap(10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: bento.textPrimary,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const Gap(8),
          Text(
            description,
            style: TextStyle(
              color: bento.textSecondary,
              fontSize: 11.5,
              height: 1.35,
            ),
          ),
          const Gap(10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              ),
              child: Text(actionLabel),
            ),
          ),
        ],
      ),
    );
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
      title: const Text('Device Name'),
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
      title: Text(widget.hasExistingPin ? 'Change App PIN' : 'Set App PIN'),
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
