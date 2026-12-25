import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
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
  String _pinInput = '';
  DateTime? _pausedAt;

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
      _pinInput = '';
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
          _pinInput = '';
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

  void _onDigitPressed(String digit) {
    if (_pinInput.length >= 8) return;
    setState(() {
      _pinError = null;
      _pinInput += digit;
    });
    if (_pinInput.length >= 4) {
      _tryAutoVerifyPin();
    }
  }

  void _onBackspacePressed() {
    if (_pinInput.isEmpty) return;
    setState(() {
      _pinError = null;
      _pinInput = _pinInput.substring(0, _pinInput.length - 1);
    });
  }

  Future<void> _tryAutoVerifyPin() async {
    final candidate = _pinInput;
    try {
      final ok = await ref.read(appLockServiceProvider).verifyPin(candidate);
      if (!mounted || _pinInput != candidate) return;
      if (ok) {
        setState(() {
          _isLocked = false;
          _pinInput = '';
          _pinError = null;
        });
      }
    } catch (_) {}
  }

  Future<void> _verifyPinExplicit() async {
    if (_pinInput.isEmpty) {
      setState(() => _pinError = 'Enter your PIN to unlock.');
      return;
    }
    try {
      final ok = await ref.read(appLockServiceProvider).verifyPin(_pinInput);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _isLocked = false;
          _pinInput = '';
          _pinError = null;
        });
      } else {
        setState(() {
          _pinInput = '';
          _pinError = 'Incorrect PIN. Please try again.';
        });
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
        ref
            .read(telemetryServiceProvider)
            .evaluateSmartAlerts(peer)
            .catchError((_) {});
      }
    });

    final lockEnabled = ref.watch(
      appSettingsProvider.select((s) => s.appLockEnabled),
    );
    final showLockOverlay = _isLocked && lockEnabled;

    return Stack(
      children: [
        Scaffold(
          extendBody: true,
          backgroundColor: AppTheme.bg,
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
        ),
        if (showLockOverlay) _buildLockOverlay(),
      ],
    );
  }

  Widget _buildLockOverlay() {
    final neitherConfigured = !_bioAvailable && !_hasPin;
    final dotCount = _pinInput.length > 4 ? _pinInput.length.clamp(4, 8) : 4;

    return Positioned.fill(
      child: Material(
        color: AppTheme.bg,
        child: Stack(
          children: [
            // Radial purple & blue ambient glow behind emblem
            Positioned(
              top: 40,
              left: 0,
              right: 0,
              height: 280,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      radius: 0.65,
                      colors: [
                        AppTheme.purple.withValues(alpha: 0.28),
                        AppTheme.blue.withValues(alpha: 0.14),
                        AppTheme.bg.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Center(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 340),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 84,
                          height: 84,
                          decoration: BoxDecoration(
                            color: const Color(0xFF141926),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppTheme.blueBright.withValues(alpha: 0.5),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.purple.withValues(alpha: 0.35),
                                blurRadius: 28,
                              ),
                            ],
                          ),
                          alignment: Alignment.center,
                          child: const NotifySyncLogo(
                            size: 46,
                            showBadge: false,
                          ),
                        ),
                        const Gap(20),
                        const Text(
                          'NotifySync Locked',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const Gap(6),
                        const Text(
                          'Unlock to access encrypted notifications and live device status.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const Gap(24),

                        if (_hasPin) ...[
                          // Visual PIN Dots
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: List.generate(dotCount, (i) {
                              final filled = i < _pinInput.length;
                              return AnimatedContainer(
                                duration: const Duration(milliseconds: 140),
                                width: 14,
                                height: 14,
                                margin:
                                    const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: filled
                                      ? AppTheme.blueBright
                                      : const Color(0xFF1A1F2B),
                                  border: Border.all(
                                    color: filled
                                        ? AppTheme.blueBright
                                        : const Color(0xFF343D52),
                                    width: 1.5,
                                  ),
                                  boxShadow: filled
                                      ? [
                                          BoxShadow(
                                            color: AppTheme.blue
                                                .withValues(alpha: 0.7),
                                            blurRadius: 10,
                                          ),
                                        ]
                                      : null,
                                ),
                              );
                            }),
                          ),
                          if (_pinError != null) ...[
                            const Gap(12),
                            Text(
                              _pinError!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: AppTheme.redSoft,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const Gap(22),

                          // 3x4 Dark Bento Numeric Keypad
                          _LockKeypad(
                            bioAvailable: _bioAvailable,
                            onDigit: _onDigitPressed,
                            onBackspace: _onBackspacePressed,
                            onBio: _tryBiometricUnlock,
                          ),
                          const Gap(18),
                          SizedBox(
                            width: double.infinity,
                            child: FilledButton.icon(
                              onPressed: _verifyPinExplicit,
                              icon: const Icon(Icons.lock_open_rounded, size: 18),
                              label: const Text('Unlock with PIN'),
                            ),
                          ),
                        ],

                        if (_bioAvailable) ...[
                          const Gap(12),
                          SizedBox(
                            width: double.infinity,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [AppTheme.blue, Color(0xFF6366F1)],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.blue.withValues(alpha: 0.4),
                                    blurRadius: 18,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(16),
                                  onTap: _isAuthenticating
                                      ? null
                                      : _tryBiometricUnlock,
                                  child: const Padding(
                                    padding: EdgeInsets.symmetric(vertical: 14),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.fingerprint_rounded,
                                          color: Colors.white,
                                          size: 20,
                                        ),
                                        Gap(8),
                                        Text(
                                          'Unlock with Biometrics',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],

                        if (!_hasPin && _pinError != null) ...[
                          const Gap(12),
                          Text(
                            _pinError!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: AppTheme.redSoft,
                              fontSize: 13,
                            ),
                          ),
                        ],

                        if (neitherConfigured) ...[
                          const Text(
                            'No biometric hardware or PIN is configured. Set a PIN in Settings to protect the app.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: AppTheme.amber,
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
          ],
        ),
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
    final bottomInset = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset : 12),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.card.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.border, width: 1),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.55),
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
                return const TextStyle(
                  color: AppTheme.textPrimary,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                );
              }
              return const TextStyle(
                color: AppTheme.textSecondary,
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
                  accent: AppTheme.green,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.home_rounded,
                  accent: AppTheme.green,
                  active: true,
                ),
                label: 'Home',
              ),
              NavigationDestination(
                icon: _NavGlowIcon(
                  icon: Icons.notifications_none_rounded,
                  accent: AppTheme.blue,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.notifications_rounded,
                  accent: AppTheme.blue,
                  active: true,
                ),
                label: 'Feed',
              ),
              NavigationDestination(
                icon: _NavGlowIcon(
                  icon: Icons.settings_outlined,
                  accent: AppTheme.pink,
                  active: false,
                ),
                selectedIcon: _NavGlowIcon(
                  icon: Icons.settings_rounded,
                  accent: AppTheme.pink,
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
                      color: accent.withValues(alpha: 0.85),
                      blurRadius: 8,
                    ),
                  ]
                : null,
          ),
        ),
        Icon(
          icon,
          size: 22,
          color: active ? accent : AppTheme.textSecondary,
        ),
      ],
    );
  }
}

class _LockKeypad extends StatelessWidget {
  final bool bioAvailable;
  final ValueChanged<String> onDigit;
  final VoidCallback onBackspace;
  final VoidCallback onBio;

  const _LockKeypad({
    required this.bioAvailable,
    required this.onDigit,
    required this.onBackspace,
    required this.onBio,
  });

  @override
  Widget build(BuildContext context) {
    final rows = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['BIO', '0', 'DEL'],
    ];

    return Column(
      children: rows.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: row.map((key) {
              final isBio = key == 'BIO';
              final isDel = key == 'DEL';
              if (isBio && !bioAvailable) {
                return const SizedBox(width: 72, height: 64);
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Material(
                  color: isBio
                      ? AppTheme.blue.withValues(alpha: 0.16)
                      : AppTheme.cardAlt,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: isBio
                          ? AppTheme.blue.withValues(alpha: 0.65)
                          : AppTheme.border,
                    ),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      if (isBio) {
                        onBio();
                      } else if (isDel) {
                        onBackspace();
                      } else {
                        onDigit(key);
                      }
                    },
                    child: SizedBox(
                      width: 64,
                      height: 64,
                      child: Center(
                        child: isBio
                            ? const Icon(
                                Icons.fingerprint_rounded,
                                color: AppTheme.blueBright,
                                size: 26,
                              )
                            : isDel
                                ? const Icon(
                                    Icons.backspace_outlined,
                                    color: AppTheme.textSecondary,
                                    size: 22,
                                  )
                                : Text(
                                    key,
                                    style: const TextStyle(
                                      color: AppTheme.textPrimary,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }
}
