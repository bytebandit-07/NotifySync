import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:notify_sync/core/theme/app_theme.dart';
import 'package:notify_sync/services/app_providers.dart';

class AppIconWidget extends ConsumerStatefulWidget {
  final String packageName;
  final double size;

  const AppIconWidget({
    super.key,
    required this.packageName,
    this.size = 40,
  });

  /// Clears cached icons if the app list is refreshed.
  static void clearCache() => _AppIconWidgetState._iconCache.clear();

  @override
  ConsumerState<AppIconWidget> createState() => _AppIconWidgetState();
}

class _AppIconWidgetState extends ConsumerState<AppIconWidget> {
  static final Map<String, Uint8List?> _iconCache = <String, Uint8List?>{};
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _loadIcon();
  }

  @override
  void didUpdateWidget(covariant AppIconWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.packageName != widget.packageName) {
      _loadIcon();
    }
  }

  Future<void> _loadIcon() async {
    final pkg = widget.packageName;
    if (pkg.isEmpty) {
      if (mounted) setState(() => _bytes = null);
      return;
    }

    if (_iconCache.containsKey(pkg)) {
      if (mounted) setState(() => _bytes = _iconCache[pkg]);
      return;
    }

    if (mounted) setState(() => _bytes = null);

    try {
      final bridge = ref.read(nativeDeviceBridgeProvider);
      final bytes = await bridge.getAppIcon(pkg);
      _iconCache[pkg] = bytes;
      if (mounted && widget.packageName == pkg) {
        setState(() => _bytes = bytes);
      }
    } catch (_) {
      _iconCache[pkg] = null;
      if (mounted && widget.packageName == pkg) {
        setState(() => _bytes = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.size;
    final bytes = _bytes;
    if (bytes != null && bytes.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.25),
        child: Image.memory(
          bytes,
          width: size,
          height: size,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => _fallbackIcon(size),
        ),
      );
    }

    return _fallbackIcon(size);
  }

  Widget _fallbackIcon(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.electricBlue.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(size * 0.25),
        border: Border.all(
          color: AppTheme.electricBlue.withValues(alpha: 0.28),
        ),
      ),
      child: Icon(
        Icons.notifications_none_rounded,
        color: AppTheme.electricBlue,
        size: size * 0.55,
      ),
    );
  }
}
