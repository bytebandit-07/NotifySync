import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/models/pair_models.dart';
import 'package:notify_sync/services/app_providers.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:qr_flutter/qr_flutter.dart';

class PairingScreen extends ConsumerStatefulWidget {
  const PairingScreen({super.key});

  @override
  ConsumerState<PairingScreen> createState() => _PairingScreenState();
}

class _PairingScreenState extends ConsumerState<PairingScreen> {
  int _selectedMode = 0; // 0 = Show Code (Host), 1 = Connect (Join)
  late final TextEditingController _deviceNameController;
  final TextEditingController _manualCodeController = TextEditingController();

  // Host state
  PairingInvite? _invite;
  bool _isGeneratingInvite = false;
  String? _hostError;
  Timer? _countdownTimer;
  Duration _remaining = Duration.zero;

  // Join state
  MobileScannerController? _scannerController;
  bool _cameraEnabled = false;
  bool _cameraPermissionDenied = false;
  bool _isJoining = false;
  String? _joinError;

  @override
  void initState() {
    super.initState();
    final initialName = ref.read(appSettingsProvider).deviceName;
    _deviceNameController = TextEditingController(text: initialName);
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _deviceNameController.dispose();
    _manualCodeController.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  String _resolvedDeviceName() {
    final trimmed = _deviceNameController.text.trim();
    if (trimmed.isNotEmpty) return trimmed;
    return ref.read(appSettingsProvider).deviceName.trim().isNotEmpty
        ? ref.read(appSettingsProvider).deviceName.trim()
        : 'My Phone';
  }

  Future<void> _persistDeviceName() async {
    final name = _resolvedDeviceName();
    await ref.read(appSettingsProvider.notifier).setDeviceName(name);
  }

  Future<void> _generateInvite() async {
    setState(() {
      _isGeneratingInvite = true;
      _hostError = null;
    });
    _countdownTimer?.cancel();

    try {
      await _persistDeviceName();
      final invite = await ref
          .read(pairingServiceProvider)
          .createPairingInvite(deviceName: _resolvedDeviceName());

      if (!mounted) return;
      setState(() {
        _invite = invite;
        _isGeneratingInvite = false;
      });
      _startCountdown(invite.expiresAt);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isGeneratingInvite = false;
        _hostError = _friendlyError(e);
      });
    }
  }

  void _startCountdown(DateTime expiresAt) {
    _countdownTimer?.cancel();
    _updateRemaining(expiresAt);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _updateRemaining(expiresAt);
    });
  }

  void _updateRemaining(DateTime expiresAt) {
    final diff = expiresAt.difference(DateTime.now());
    if (!mounted) return;
    if (diff.isNegative || diff.inSeconds <= 0) {
      _countdownTimer?.cancel();
      setState(() => _remaining = Duration.zero);
    } else {
      setState(() => _remaining = diff);
    }
  }

  String _formatCountdown(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  Future<void> _enableCameraScanner() async {
    setState(() {
      _joinError = null;
      _cameraPermissionDenied = false;
    });
    final status = await Permission.camera.request();
    if (!mounted) return;
    if (!status.isGranted) {
      setState(() {
        _cameraPermissionDenied = true;
        _cameraEnabled = false;
      });
      return;
    }

    _scannerController ??= MobileScannerController(
      detectionSpeed: DetectionSpeed.noDuplicates,
      facing: CameraFacing.back,
    );
    setState(() => _cameraEnabled = true);
  }

  void _disableCameraScanner() {
    _scannerController?.stop();
    setState(() => _cameraEnabled = false);
  }

  Future<void> _onBarcodeDetected(BarcodeCapture capture) async {
    if (_isJoining) return;
    final raw = capture.barcodes.isNotEmpty
        ? capture.barcodes.first.rawValue?.trim()
        : null;
    if (raw == null || raw.isEmpty) return;

    setState(() {
      _isJoining = true;
      _joinError = null;
    });

    try {
      await _persistDeviceName();
      await ref
          .read(pairingServiceProvider)
          .joinByQrPayload(raw, deviceName: _resolvedDeviceName());
      if (!mounted) return;
      _disableCameraScanner();
      setState(() => _isJoining = false);
      _showSnack('Phones paired successfully!');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isJoining = false;
        _joinError = _friendlyError(e);
      });
    }
  }

  Future<void> _joinByManualCode() async {
    final code = _manualCodeController.text.trim();
    if (code.length < 4) {
      setState(() => _joinError = 'Please enter the pairing code shown on your other phone.');
      return;
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _isJoining = true;
      _joinError = null;
    });

    try {
      await _persistDeviceName();
      await ref
          .read(pairingServiceProvider)
          .joinByManualCode(code, deviceName: _resolvedDeviceName());
      if (!mounted) return;
      setState(() => _isJoining = false);
      _showSnack('Phones paired successfully!');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isJoining = false;
        _joinError = _friendlyError(e);
      });
    }
  }

  String _friendlyError(Object e) {
    final raw = e.toString().replaceFirst('Exception: ', '').trim();
    if (raw.isEmpty) return 'Something went wrong. Please try again.';
    return raw;
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _copyCode(String code) async {
    await Clipboard.setData(ClipboardData(text: code));
    if (!mounted) return;
    _showSnack('Pairing code copied');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brand header
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: AppTheme.electricBlue.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppTheme.electricBlue.withValues(alpha: 0.35),
                      ),
                    ),
                    child: const Icon(
                      Icons.sync_rounded,
                      color: AppTheme.electricBlue,
                      size: 28,
                    ),
                  ),
                  const Gap(14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pair Your Phones',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Gap(2),
                        Text(
                          'End-to-end encrypted two-way sync',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(24),

              // Device nickname
              const Text(
                'This phone\'s name',
                style: TextStyle(
                  color: AppTheme.textSecondary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Gap(8),
              TextField(
                controller: _deviceNameController,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'e.g. Samsung S10 or Work Phone',
                  prefixIcon: Icon(Icons.smartphone_rounded),
                ),
                onSubmitted: (_) => _persistDeviceName(),
              ),
              const Gap(20),

              // Mode switcher
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.qr_code_2_rounded),
                    label: Text('Show Code (Host)'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.qr_code_scanner_rounded),
                    label: Text('Connect (Join)'),
                  ),
                ],
                selected: {_selectedMode},
                onSelectionChanged: (selection) {
                  final next = selection.first;
                  if (next == 0 && _cameraEnabled) {
                    _disableCameraScanner();
                  }
                  setState(() => _selectedMode = next);
                },
              ),
              const Gap(20),

              if (_selectedMode == 0) _buildHostCard() else _buildJoinCard(),

              const Gap(18),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.06),
                  ),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.lock_outline_rounded,
                      color: AppTheme.onlineGreen,
                      size: 18,
                    ),
                    Gap(10),
                    Expanded(
                      child: Text(
                        'Notifications and live phone status are encrypted between your paired devices.',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHostCard() {
    final invite = _invite;
    final isExpired = invite != null && _remaining == Duration.zero;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Share this code with your other phone',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Gap(6),
            const Text(
              'Open NotifySync on the other phone, choose "Connect (Join)", and scan the QR code or type the manual code.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const Gap(20),

            if (_hostError != null) ...[
              _ErrorBanner(message: _hostError!),
              const Gap(14),
            ],

            if (_isGeneratingInvite) ...[
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    Gap(14),
                    Text(
                      'Generating encrypted invite...',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ] else if (invite == null) ...[
              FilledButton.icon(
                onPressed: _generateInvite,
                icon: const Icon(Icons.qr_code_rounded),
                label: const Text('Generate Pairing Code'),
              ),
            ] else ...[
              // Scannable QR code on white padded box
              Center(
                child: Opacity(
                  opacity: isExpired ? 0.3 : 1.0,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: QrImageView(
                      data: invite.qrPayload,
                      version: QrVersions.auto,
                      size: 200,
                      backgroundColor: Colors.white,
                    ),
                  ),
                ),
              ),
              const Gap(16),

              // Expiry badge
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: (isExpired ? AppTheme.errorRed : AppTheme.neonYellow)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isExpired
                            ? Icons.timer_off_outlined
                            : Icons.timer_outlined,
                        size: 16,
                        color: isExpired ? AppTheme.errorRed : AppTheme.neonYellow,
                      ),
                      const Gap(6),
                      Text(
                        isExpired
                            ? 'Code expired'
                            : 'Expires in ${_formatCountdown(_remaining)}',
                        style: TextStyle(
                          color: isExpired
                              ? AppTheme.errorRed
                              : AppTheme.neonYellow,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(18),

              // Copyable manual code
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: AppTheme.cardElevated,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.08),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Manual Code',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const Gap(4),
                          SelectableText(
                            invite.manualCode,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 24,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      onPressed: () => _copyCode(invite.manualCode),
                      tooltip: 'Copy code',
                      icon: const Icon(Icons.copy_rounded),
                    ),
                  ],
                ),
              ),
              if (!isExpired) ...[
                const Gap(14),
                const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    Gap(10),
                    Flexible(
                      child: Text(
                        'Waiting for your other phone to connect...',
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const Gap(16),

              OutlinedButton.icon(
                onPressed: _generateInvite,
                icon: const Icon(Icons.refresh_rounded),
                label: Text(isExpired ? 'Generate New Code' : 'Refresh Code'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildJoinCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Scan QR or enter manual code',
              style: TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Gap(6),
            const Text(
              'Point your camera at the QR code on the other phone, or type its manual code below.',
              style: TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 13,
                height: 1.35,
              ),
            ),
            const Gap(16),

            if (_joinError != null) ...[
              _ErrorBanner(message: _joinError!),
              const Gap(14),
            ],

            // QR Scanner Area
            if (_cameraEnabled && _scannerController != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  height: 240,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      MobileScanner(
                        controller: _scannerController!,
                        onDetect: _onBarcodeDetected,
                      ),
                      if (_isJoining)
                        Container(
                          color: Colors.black.withValues(alpha: 0.65),
                          child: const Center(
                            child: CircularProgressIndicator(),
                          ),
                        ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Row(
                          children: [
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: () =>
                                  _scannerController?.toggleTorch(),
                              icon: const Icon(Icons.flash_on_rounded),
                              tooltip: 'Toggle flash',
                            ),
                            const Gap(4),
                            IconButton(
                              style: IconButton.styleFrom(
                                backgroundColor: Colors.black54,
                                foregroundColor: Colors.white,
                              ),
                              onPressed: _disableCameraScanner,
                              icon: const Icon(Icons.close_rounded),
                              tooltip: 'Close camera',
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Gap(16),
            ] else ...[
              OutlinedButton.icon(
                onPressed: _isJoining ? null : _enableCameraScanner,
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Scan QR Code with Camera'),
              ),
              if (_cameraPermissionDenied) ...[
                const Gap(8),
                const Text(
                  'Camera permission was denied. You can enable it in Settings or use the manual code below.',
                  style: TextStyle(
                    color: AppTheme.neonYellow,
                    fontSize: 12,
                  ),
                ),
              ],
              const Gap(16),
            ],

            const Row(
              children: [
                Expanded(child: Divider()),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'OR',
                    style: TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Expanded(child: Divider()),
              ],
            ),
            const Gap(16),

            TextField(
              controller: _manualCodeController,
              textCapitalization: TextCapitalization.characters,
              textInputAction: TextInputAction.done,
              decoration: const InputDecoration(
                labelText: 'Manual Pairing Code',
                hintText: 'Enter code from other phone',
                prefixIcon: Icon(Icons.pin_outlined),
              ),
              onSubmitted: (_) => _joinByManualCode(),
            ),
            const Gap(14),

            FilledButton.icon(
              onPressed: _isJoining ? null : _joinByManualCode,
              icon: _isJoining
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.link_rounded),
              label: Text(_isJoining ? 'Connecting...' : 'Connect'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  final String message;

  const _ErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.errorRed.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: AppTheme.errorRed.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.errorRed,
            size: 18,
          ),
          const Gap(10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
