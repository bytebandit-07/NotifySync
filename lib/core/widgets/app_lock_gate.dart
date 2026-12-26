import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
import 'package:notify_sync/models/device_role_mode.dart';
import 'package:notify_sync/services/app_providers.dart';

enum _CapabilityState { pending, ready, error }

/// Root App Lock gate rendered in [MaterialApp.builder] so it sits above the
/// entire [Navigator] stack, covering pushed routes and open dialogs alike.
class AppLockGate extends ConsumerStatefulWidget {
  final Widget child;

  const AppLockGate({super.key, required this.child});

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate>
    with WidgetsBindingObserver {
  bool _isLocked = false;
  bool _initialLockChecked = false;
  bool _isAuthenticating = false;
  bool _bioAvailable = false;
  bool _hasPin = false;
  _CapabilityState _capabilityState = _CapabilityState.pending;
  String? _pinError;
  String _pinInput = '';
  DateTime? _pausedAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  bool get _isLockActive {
    final isPaired = ref.read(pairSessionProvider).valueOrNull != null;
    final lockEnabled = ref.read(appSettingsProvider).appLockEnabled;
    return isPaired && lockEnabled;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!_isLockActive) {
      _pausedAt = null;
      return;
    }

    final settings = ref.read(appSettingsProvider);
    if (state == AppLifecycleState.paused && !_isAuthenticating) {
      _pausedAt = DateTime.now();
      if (settings.appLockTimeout == AppLockTimeout.immediately) {
        _lockApp(autoPrompt: false);
      }
    } else if (state == AppLifecycleState.resumed) {
      final pausedAt = _pausedAt;
      _pausedAt = null;
      if (!_isLocked &&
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

  Future<void> _lockApp({bool autoPrompt = false}) async {
    if (!mounted) return;
    setState(() {
      _isLocked = true;
      _pinError = null;
      _pinInput = '';
      _capabilityState = _CapabilityState.pending;
    });
    await _refreshAuthCapabilities(autoPrompt: autoPrompt);
  }

  Future<void> _refreshAuthCapabilities({required bool autoPrompt}) async {
    if (mounted) {
      setState(() => _capabilityState = _CapabilityState.pending);
    }

    final lockService = ref.read(appLockServiceProvider);
    try {
      final bio = await lockService.isBiometricAvailable();
      final pin = await lockService.hasPin();
      if (!mounted) return;
      setState(() {
        _bioAvailable = bio;
        _hasPin = pin;
        _capabilityState = _CapabilityState.ready;
      });
      if (autoPrompt && bio && _isLocked) {
        await _tryBiometricUnlock();
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _capabilityState = _CapabilityState.error);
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

  @override
  Widget build(BuildContext context) {
    final isPaired = ref.watch(
      pairSessionProvider.select((s) => s.valueOrNull != null),
    );
    final lockEnabled = ref.watch(
      appSettingsProvider.select((s) => s.appLockEnabled),
    );
    final active = isPaired && lockEnabled;

    if (!active) {
      _pausedAt = null;
      _initialLockChecked = false;
      if (_isLocked) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _isLocked) {
            setState(() {
              _isLocked = false;
              _pinInput = '';
              _pinError = null;
            });
          }
        });
      }
    } else if (!_initialLockChecked) {
      _initialLockChecked = true;
      _isLocked = true;
      _capabilityState = _CapabilityState.pending;
      _pinError = null;
      _pinInput = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _isLockActive) {
          _refreshAuthCapabilities(autoPrompt: true);
        }
      });
    }

    final showOverlay = active && _isLocked;

    return PopScope(
      canPop: !showOverlay,
      child: Stack(
        children: [
          widget.child,
          if (showOverlay) _buildLockOverlay(context),
        ],
      ),
    );
  }

  Widget _buildLockOverlay(BuildContext context) {
    final bento = context.bento;
    final dotCount = _pinInput.length > 4 ? _pinInput.length.clamp(4, 8) : 4;
    final genuinelyUnconfigured =
        _capabilityState == _CapabilityState.ready &&
            !_bioAvailable &&
            !_hasPin;

    return Positioned.fill(
      child: Material(
        color: bento.bg,
        child: Stack(
          children: [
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
                        bento.purple.withValues(alpha: 0.28 * bento.glowMult),
                        bento.blue.withValues(alpha: 0.14 * bento.glowMult),
                        bento.bg.withValues(alpha: 0),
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
                            color: bento.card,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: bento.blueBright.withValues(alpha: 0.5),
                              width: 1.5,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: bento.purple
                                    .withValues(alpha: 0.32 * bento.glowMult),
                                blurRadius: 28,
                              ),
                              ...bento.cardShadows,
                            ],
                          ),
                          alignment: Alignment.center,
                          child: NotifySyncLogo(
                            size: 46,
                            showBadge: false,
                            markColor: bento.logoColor,
                          ),
                        ),
                        const Gap(20),
                        Text(
                          'NotifySync Locked',
                          style: TextStyle(
                            color: bento.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.2,
                          ),
                        ),
                        const Gap(6),
                        Text(
                          'Enter your PIN or use fingerprint to view your notifications and connected phone status.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: bento.textSecondary,
                            fontSize: 12.5,
                            height: 1.4,
                          ),
                        ),
                        const Gap(24),

                        if (_capabilityState == _CapabilityState.pending) ...[
                          SizedBox(
                            width: 26,
                            height: 26,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: bento.blueBright,
                            ),
                          ),
                          const Gap(12),
                          Text(
                            'Checking security...',
                            style: TextStyle(
                              color: bento.textSecondary,
                              fontSize: 13,
                            ),
                          ),
                        ] else if (_capabilityState ==
                            _CapabilityState.error) ...[
                          Text(
                            'Unable to check device security settings.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: bento.red,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Gap(14),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _refreshAuthCapabilities(autoPrompt: true),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('Retry'),
                          ),
                        ] else ...[
                          if (_hasPin) ...[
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
                                        ? bento.blueBright
                                        : bento.cardAlt,
                                    border: Border.all(
                                      color: filled
                                          ? bento.blueBright
                                          : bento.border,
                                      width: 1.5,
                                    ),
                                    boxShadow: filled
                                        ? [
                                            BoxShadow(
                                              color: bento.blue.withValues(
                                                alpha: 0.7 * bento.glowMult,
                                              ),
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
                                style: TextStyle(
                                  color: bento.red,
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                            const Gap(22),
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
                                icon: const Icon(
                                  Icons.lock_open_rounded,
                                  size: 18,
                                ),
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
                                  gradient: LinearGradient(
                                    colors: [
                                      bento.blue,
                                      const Color(0xFF6366F1),
                                    ],
                                  ),
                                  borderRadius: BorderRadius.circular(16),
                                  boxShadow: [
                                    BoxShadow(
                                      color: bento.blue.withValues(
                                        alpha: 0.4 * bento.glowMult,
                                      ),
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
                                      padding:
                                          EdgeInsets.symmetric(vertical: 14),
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
                              style: TextStyle(color: bento.red, fontSize: 13),
                            ),
                          ],

                          if (genuinelyUnconfigured) ...[
                            Text(
                              'No biometric hardware or PIN is configured. Set a PIN in Settings to protect the app.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: bento.amber,
                                fontSize: 13,
                              ),
                            ),
                            const Gap(16),
                            FilledButton(
                              onPressed: () =>
                                  setState(() => _isLocked = false),
                              child: const Text('Continue'),
                            ),
                          ],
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
    final bento = context.bento;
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
                      ? bento.blue.withValues(alpha: 0.14)
                      : bento.card,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: isBio
                          ? bento.blue.withValues(alpha: 0.65)
                          : bento.border,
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
                            ? Icon(
                                Icons.fingerprint_rounded,
                                color: bento.blueBright,
                                size: 26,
                              )
                            : isDel
                                ? Icon(
                                    Icons.backspace_outlined,
                                    color: bento.textSecondary,
                                    size: 22,
                                  )
                                : Text(
                                    key,
                                    style: TextStyle(
                                      color: bento.textPrimary,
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
