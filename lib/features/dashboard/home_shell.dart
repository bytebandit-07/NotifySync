import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/features/dashboard/dashboard_tab.dart';
import 'package:notify_sync/features/notifications/notifications_tab.dart';
import 'package:notify_sync/features/settings/settings_tab.dart';
import 'package:notify_sync/models/device_role_mode.dart';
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
  bool _isLocked = false;
  bool _isAuthenticating = false;
  bool _bioAvailable = false;
  bool _hasPin = false;
  String? _pinError;
  DateTime? _pausedAt;
  final TextEditingController _pinController = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialLock();
    _syncTelemetry();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = ref.read(appSettingsProvider);
    if (state == AppLifecycleState.paused && !_isAuthenticating) {
      if (settings.appLockEnabled) {
        _pausedAt = DateTime.now();
        if (settings.appLockTimeout == AppLockTimeout.immediately) {
          _lockApp(autoPrompt: false);
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      _syncTelemetry();
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (settings.appLockEnabled &&
          !_isLocked &&
          !_isAuthenticating &&
          pausedAt != null &&
          DateTime.now().difference(pausedAt) >=
              settings.appLockTimeout.duration) {
        _lockApp(autoPrompt: true);
      } else if (_isLocked && !_isAuthenticating) {
        _refreshAuthCapabilities(autoPrompt: false);
      }
    }
  }

  void _syncTelemetry() {
    final telemetry = ref.read(telemetryServiceProvider);
    telemetry.listenForRefreshCommands();
    telemetry.uploadMyTelemetry().catchError((_) {});
  }

  Future<void> _checkInitialLock() async {
    final lockEnabled = ref.read(appSettingsProvider).appLockEnabled;
    if (!lockEnabled) return;
    setState(() => _isLocked = true);
    await _refreshAuthCapabilities(autoPrompt: true);
  }

  Future<void> _lockApp({bool autoPrompt = false}) async {
    if (!mounted) return;
    setState(() {
      _isLocked = true;
      _pinError = null;
      _pinController.clear();
    });
    await _refreshAuthCapabilities(autoPrompt: autoPrompt);
  }

  Future<void> _refreshAuthCapabilities({required bool autoPrompt}) async {
    final lockService = ref.read(appLockServiceProvider);
    bool bio = false;
    bool pin = false;
    try {
      bio = await lockService.isBiometricAvailable();
      pin = await lockService.hasPin();
    } catch (_) {
      // Ignore platform errors gracefully.
    }
    if (!mounted) return;
    setState(() {
      _bioAvailable = bio;
      _hasPin = pin;
    });

    if (autoPrompt && bio) {
      await _tryBiometricUnlock();
    }
  }

  Future<void> _tryBiometricUnlock() async {
    if (_isAuthenticating) return;
    setState(() {
      _isAuthenticating = true;
      _pinError = null;
    });
    try {
      final ok = await ref
          .read(appLockServiceProvider)
          .authenticate(reason: 'Unlock NotifySync');
      if (!mounted) return;
      if (ok) {
        setState(() {
          _isLocked = false;
          _pinController.clear();
          _pinError = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _pinError = 'Biometric unlock failed. Try your PIN.');
      }
    } finally {
      if (mounted) {
        setState(() => _isAuthenticating = false);
      }
    }
  }

  Future<void> _verifyPin() async {
    final input = _pinController.text.trim();
    if (input.isEmpty) {
      setState(() => _pinError = 'Enter your PIN to unlock.');
      return;
    }
    try {
      final ok = await ref.read(appLockServiceProvider).verifyPin(input);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _isLocked = false;
          _pinController.clear();
          _pinError = null;
        });
      } else {
        setState(() => _pinError = 'Incorrect PIN. Please try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _pinError = 'Unable to verify PIN.');
      }
    }
  }

  void _openFeedTab() {
    setState(() => _currentIndex = 1);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<PairedDeviceInfo?>>(peerDeviceProvider, (_, next) {
      final peer = next.valueOrNull;
      if (peer != null) {
        ref.read(telemetryServiceProvider).evaluateSmartAlerts(peer).catchError((_) {});
      }
    });

    final lockEnabled = ref.watch(
      appSettingsProvider.select((s) => s.appLockEnabled),
    );
    final showLockOverlay = _isLocked && lockEnabled;

    return Stack(
      children: [
        Scaffold(
          body: IndexedStack(
            index: _currentIndex,
            children: [
              DashboardTab(onOpenFeed: _openFeedTab),
              const NotificationsTab(),
              const SettingsTab(),
            ],
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _currentIndex,
            onDestinationSelected: (index) {
              setState(() => _currentIndex = index);
            },
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home_rounded),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.notifications_none_rounded),
                selectedIcon: Icon(Icons.notifications_rounded),
                label: 'Feed',
              ),
              NavigationDestination(
                icon: Icon(Icons.settings_outlined),
                selectedIcon: Icon(Icons.settings_rounded),
                label: 'Settings',
              ),
            ],
          ),
        ),
        if (showLockOverlay) _buildLockOverlay(),
      ],
    );
  }

  Widget _buildLockOverlay() {
    final neitherConfigured = !_bioAvailable && !_hasPin;

    return Positioned.fill(
      child: Material(
        color: AppTheme.black,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 72,
                      height: 72,
                      decoration: BoxDecoration(
                        color: AppTheme.electricBlue.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: AppTheme.electricBlue.withValues(alpha: 0.35),
                        ),
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        color: AppTheme.electricBlue,
                        size: 34,
                      ),
                    ),
                    const Gap(20),
                    const Text(
                      'NotifySync Locked',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Gap(6),
                    const Text(
                      'Unlock to view synced notifications and device status.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const Gap(28),

                    if (_hasPin) ...[
                      TextField(
                        controller: _pinController,
                        obscureText: true,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.done,
                        maxLength: 8,
                        decoration: InputDecoration(
                          labelText: 'PIN',
                          counterText: '',
                          prefixIcon: const Icon(Icons.pin_outlined),
                          errorText: _pinError,
                        ),
                        onSubmitted: (_) => _verifyPin(),
                      ),
                      const Gap(14),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _verifyPin,
                          icon: const Icon(Icons.lock_open_rounded),
                          label: const Text('Unlock with PIN'),
                        ),
                      ),
                    ],

                    if (_bioAvailable) ...[
                      if (_hasPin) const Gap(12),
                      SizedBox(
                        width: double.infinity,
                        child: _hasPin
                            ? OutlinedButton.icon(
                                onPressed: _isAuthenticating
                                    ? null
                                    : _tryBiometricUnlock,
                                icon: const Icon(Icons.fingerprint_rounded),
                                label: const Text('Use Biometrics'),
                              )
                            : FilledButton.icon(
                                onPressed: _isAuthenticating
                                    ? null
                                    : _tryBiometricUnlock,
                                icon: const Icon(Icons.fingerprint_rounded),
                                label: const Text('Unlock with Biometrics'),
                              ),
                      ),
                    ],

                    if (!_hasPin && _pinError != null) ...[
                      const Gap(12),
                      Text(
                        _pinError!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: AppTheme.errorRed,
                          fontSize: 13,
                        ),
                      ),
                    ],

                    if (neitherConfigured) ...[
                      const Text(
                        'No biometric hardware or PIN is configured. Set a PIN in Settings to protect the app.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: AppTheme.neonYellow,
                          fontSize: 13,
                        ),
                      ),
                      const Gap(16),
                      FilledButton(
                        onPressed: () => setState(() => _isLocked = false),
                        child: const Text('Continue'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
