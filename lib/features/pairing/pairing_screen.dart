import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gap/gap.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/core/widgets/bento_card.dart';
import 'package:notify_sync/core/widgets/notify_sync_logo.dart';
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
      setState(
        () => _joinError =
            'Please enter the pairing code shown on your other phone.',
      );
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
      backgroundColor: AppTheme.bg,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 20, 18, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Brand header with Logo 3
              Row(
                children: [
                  const NotifySyncLogo(
                    size: 48,
                    showBadge: true,
                    badgeRadius: 15,
                  ),
                  const Gap(14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Pair Your Phones',
                          style: TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const Gap(2),
                        Text(
                          _selectedMode == 0
                              ? 'E2E ENCRYPTED • HOST'
                              : 'SCAN OR ENTER • JOIN',
                          style: TextStyle(
                            color: _selectedMode == 0
                                ? AppTheme.green
                                : AppTheme.cyan,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const Gap(22),

              // Device nickname
              const Padding(
                padding: EdgeInsets.only(left: 4, bottom: 8),
                child: Text(
                  "THIS PHONE'S NAME",
                  style: TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              TextField(
                controller: _deviceNameController,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'e.g. Samsung S10 or Work Phone',
                  prefixIcon: Icon(
                    Icons.smartphone_rounded,
                    color: AppTheme.blueBright,
                    size: 20,
                  ),
                ),
                onSubmitted: (_) => _persistDeviceName(),
              ),
              const Gap(16),

              // Mode switcher (Show Code / Connect)
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF11141B),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.border),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: _ModeTab(
                        label: 'Show Code (Host)',
                        icon: Icons.qr_code_2_rounded,
                        selected: _selectedMode == 0,
                        accent: AppTheme.blue,
                        onTap: () {
                          if (_cameraEnabled) _disableCameraScanner();
                          setState(() => _selectedMode = 0);
                        },
                      ),
                    ),
                    const Gap(4),
                    Expanded(
                      child: _ModeTab(
                        label: 'Connect (Join)',
                        icon: Icons.qr_code_scanner_rounded,
                        selected: _selectedMode == 1,
                        accent: AppTheme.cyan,
                        onTap: () => setState(() => _selectedMode = 1),
                      ),
                    ),
                  ],
                ),
              ),
              const Gap(18),

              if (_selectedMode == 0) _buildHostCard() else _buildJoinCard(),

              const Gap(16),
              // E2E Notice Bento Strip
              BentoCard(
                color: const Color(0xFF101A15),
                borderColor: AppTheme.green.withValues(alpha: 0.32),
                borderRadius: 16,
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: AppTheme.green.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: AppTheme.green,
                        size: 16,
                      ),
                    ),
                    const Gap(12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'End-to-End Encrypted Pairing',
                            style: TextStyle(
                              color: AppTheme.green,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Gap(1),
                          Text(
                            'AES-256-GCM keys are exchanged directly between your phones.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 11,
                              height: 1.3,
                            ),
                          ),
                        ],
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

    return BentoCard(
      glowColor: AppTheme.green,
      glowAlignment: Alignment.topCenter,
      glowOpacity: 0.12,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Share this code with your other phone',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const Gap(6),
          const Text(
            'Open NotifySync → Connect (Join) and scan the QR code or enter the manual code below.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 12,
              height: 1.4,
            ),
          ),
          const Gap(18),

          if (_hostError != null) ...[
            _ErrorBanner(message: _hostError!),
            const Gap(14),
          ],

          if (_isGeneratingInvite) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Column(
                children: [
                  CircularProgressIndicator(color: AppTheme.blueBright),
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
            // Signature Icy-White QR Bento Card
            Center(
              child: Opacity(
                opacity: isExpired ? 0.3 : 1.0,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [AppTheme.iceTop, AppTheme.iceBot],
                    ),
                    borderRadius: BorderRadius.circular(22),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.white.withValues(alpha: 0.1),
                        blurRadius: 22,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: QrImageView(
                    data: invite.qrPayload,
                    version: QrVersions.auto,
                    size: 192,
                    backgroundColor: Colors.transparent,
                    eyeStyle: const QrEyeStyle(
                      eyeShape: QrEyeShape.square,
                      color: AppTheme.iceText,
                    ),
                    dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square,
                      color: AppTheme.iceText,
                    ),
                  ),
                ),
              ),
            ),
            const Gap(14),

            // Amber Expiry Badge
            Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: (isExpired ? AppTheme.red : AppTheme.amber)
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (isExpired ? AppTheme.red : AppTheme.amber)
                        .withValues(alpha: 0.48),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isExpired
                          ? Icons.timer_off_outlined
                          : Icons.timer_outlined,
                      size: 15,
                      color: isExpired ? AppTheme.red : AppTheme.amber,
                    ),
                    const Gap(6),
                    Text(
                      isExpired
                          ? 'Code expired'
                          : 'Expires in ${_formatCountdown(_remaining)}',
                      style: TextStyle(
                        color: isExpired ? AppTheme.red : AppTheme.amber,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Gap(16),

            // Dark Obsidian Copyable Manual Code Box
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.bg,
                borderRadius: BorderRadius.circular(15),
                border: Border.all(color: AppTheme.border),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'MANUAL CODE',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                        const Gap(4),
                        SelectableText(
                          invite.manualCode,
                          style: const TextStyle(
                            color: AppTheme.textPrimary,
                            fontSize: 23,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 3,
                          ),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () => _copyCode(invite.manualCode),
                    style: OutlinedButton.styleFrom(
                      backgroundColor: AppTheme.blue.withValues(alpha: 0.16),
                      foregroundColor: AppTheme.blueBright,
                      side: BorderSide(
                        color: AppTheme.blue.withValues(alpha: 0.5),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                    child: const Text(
                      'COPY',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (!isExpired) ...[
              const Gap(14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: AppTheme.cardAlt,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.border),
                ),
                child: const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppTheme.green,
                      ),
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
              ),
            ],
            const Gap(14),

            OutlinedButton.icon(
              onPressed: _generateInvite,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: Text(isExpired ? 'Generate New Code' : 'Refresh Code'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildJoinCard() {
    return BentoCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_joinError != null) ...[
            _ErrorBanner(message: _joinError!),
            const Gap(14),
          ],

          // Viewfinder area with neon-green corner brackets
          Container(
            height: 256,
            decoration: BoxDecoration(
              color: const Color(0xFF0B0D12),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_cameraEnabled && _scannerController != null)
                  MobileScanner(
                    controller: _scannerController!,
                    onDetect: _onBarcodeDetected,
                  )
                else
                  Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.qr_code_scanner_rounded,
                          size: 46,
                          color: AppTheme.green.withValues(alpha: 0.7),
                        ),
                        const Gap(10),
                        const Text(
                          'Point camera at Host phone QR code',
                          style: TextStyle(
                            color: AppTheme.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                        const Gap(14),
                        OutlinedButton.icon(
                          onPressed: _isJoining ? null : _enableCameraScanner,
                          style: OutlinedButton.styleFrom(
                            backgroundColor:
                                AppTheme.green.withValues(alpha: 0.14),
                            foregroundColor: AppTheme.green,
                            side: BorderSide(
                              color: AppTheme.green.withValues(alpha: 0.55),
                            ),
                          ),
                          icon: const Icon(Icons.camera_alt_outlined, size: 18),
                          label: const Text('Scan QR Code with Camera'),
                        ),
                      ],
                    ),
                  ),

                // Neon-green corner bracket overlay
                IgnorePointer(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: CustomPaint(
                      painter: _ScannerBracketsPainter(
                        color: AppTheme.green,
                        showScanLine: _cameraEnabled,
                      ),
                    ),
                  ),
                ),

                if (_isJoining && _cameraEnabled)
                  Container(
                    color: Colors.black.withValues(alpha: 0.65),
                    child: const Center(
                      child: CircularProgressIndicator(color: AppTheme.green),
                    ),
                  ),

                if (_cameraEnabled)
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Row(
                      children: [
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => _scannerController?.toggleTorch(),
                          icon: const Icon(Icons.flash_on_rounded, size: 18),
                          tooltip: 'Toggle flash',
                        ),
                        const Gap(4),
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: Colors.black54,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: _disableCameraScanner,
                          icon: const Icon(Icons.close_rounded, size: 18),
                          tooltip: 'Close camera',
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          if (_cameraPermissionDenied) ...[
            const Gap(8),
            const Text(
              'Camera permission was denied. Enable it in Settings or use the manual code below.',
              style: TextStyle(color: AppTheme.amber, fontSize: 12),
            ),
          ],

          const Gap(18),
          const Row(
            children: [
              Expanded(child: Divider()),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'OR',
                  style: TextStyle(
                    color: AppTheme.dim,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              Expanded(child: Divider()),
            ],
          ),
          const Gap(16),

          const Text(
            'ENTER MANUAL PAIRING CODE',
            style: TextStyle(
              color: AppTheme.textSecondary,
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.7,
            ),
          ),
          const Gap(8),
          TextField(
            controller: _manualCodeController,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            decoration: const InputDecoration(
              hintText: 'Enter code from other phone',
              prefixIcon: Icon(Icons.pin_outlined),
            ),
            onSubmitted: (_) => _joinByManualCode(),
          ),
          const Gap(14),

          DecoratedBox(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppTheme.blue, Color(0xFF2563EB)],
              ),
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.blue.withValues(alpha: 0.35),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                shadowColor: Colors.transparent,
              ),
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
          ),
        ],
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _ModeTab({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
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
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.16)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? accent.withValues(alpha: 0.65)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? accent : AppTheme.textSecondary,
              ),
              const Gap(6),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      color: selected
                          ? AppTheme.textPrimary
                          : AppTheme.textSecondary,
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

class _ScannerBracketsPainter extends CustomPainter {
  final Color color;
  final bool showScanLine;

  const _ScannerBracketsPainter({
    required this.color,
    required this.showScanLine,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final len = 24.0;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final w = size.width;
    final h = size.height;

    // Top-left
    canvas.drawLine(const Offset(0, 0), Offset(len, 0), paint);
    canvas.drawLine(const Offset(0, 0), Offset(0, len), paint);
    // Top-right
    canvas.drawLine(Offset(w - len, 0), Offset(w, 0), paint);
    canvas.drawLine(Offset(w, 0), Offset(w, len), paint);
    // Bottom-left
    canvas.drawLine(Offset(0, h), Offset(len, h), paint);
    canvas.drawLine(Offset(0, h - len), Offset(0, h), paint);
    // Bottom-right
    canvas.drawLine(Offset(w - len, h), Offset(w, h), paint);
    canvas.drawLine(Offset(w, h - len), Offset(w, h), paint);

    if (showScanLine) {
      final linePaint = Paint()
        ..shader = const LinearGradient(
          colors: [AppTheme.green, AppTheme.cyan],
        ).createShader(Rect.fromLTWH(12, h / 2, w - 24, 3))
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(12, h / 2), Offset(w - 12, h / 2), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _ScannerBracketsPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.showScanLine != showScanLine;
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
        color: AppTheme.red.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.red.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppTheme.redSoft,
            size: 18,
          ),
          const Gap(10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: AppTheme.textPrimary,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
