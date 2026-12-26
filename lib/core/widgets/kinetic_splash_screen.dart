import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:notify_sync/core/theme/app_theme.dart';

/// Animated launch overlay featuring Logo 3 (Sliced Kinetic Bars) executing an
/// outward diagonal kinetic split reveal with the clean `NOTIFYSYNC` wordmark.
class KineticSplashScreen extends StatefulWidget {
  final VoidCallback onCompleted;

  const KineticSplashScreen({super.key, required this.onCompleted});

  @override
  State<KineticSplashScreen> createState() => _KineticSplashScreenState();
}

class _KineticSplashScreenState extends State<KineticSplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _completed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..addStatusListener((status) {
        if (status == AnimationStatus.completed) {
          _notifyDone();
        }
      });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final disableAnims =
          MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (disableAnims) {
        _notifyDone();
      } else {
        _controller.forward();
      }
    });
  }

  void _notifyDone() {
    if (_completed) return;
    _completed = true;
    if (mounted) widget.onCompleted();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;

        // 0.00..0.43 (~0.95s): crisp hold & gentle settle;
        // 0.43..0.84 (~0.90s): smooth outward diagonal kinetic split;
        // 0.84..1.00 (~0.35s): silky fade-out reveal.
        final splitRaw = ((t - 0.43) / 0.41).clamp(0.0, 1.0);
        final split = Curves.easeInOutCubic.transform(splitRaw);
        final fadeRaw = ((t - 0.84) / 0.16).clamp(0.0, 1.0);
        final overlayOpacity = 1.0 - Curves.easeOut.transform(fadeRaw);
        final wordmarkOpacity =
            (1.0 - Curves.easeIn.transform(((t - 0.45) / 0.30).clamp(0.0, 1.0)))
                .clamp(0.0, 1.0);
        final logoScale = 0.96 +
            0.04 * Curves.easeOutCubic.transform((t / 0.25).clamp(0.0, 1.0));

        return IgnorePointer(
          ignoring: fadeRaw > 0.4,
          child: Opacity(
            opacity: overlayOpacity,
            child: Material(
              type: MaterialType.canvas,
              color: bento.bg,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.scale(
                      scale: logoScale,
                      child: SizedBox(
                        width: 156,
                        height: 156,
                        child: CustomPaint(
                          painter: _KineticSplitBarsPainter(
                            color: bento.logoColor,
                            split: split,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    Opacity(
                      opacity: wordmarkOpacity,
                      child: Text(
                        'NOTIFYSYNC',
                        style: TextStyle(
                          color: bento.logoColor,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 4.5,
                          decoration: TextDecoration.none,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Paints Logo 3 as 8 distinct collinear rounded bar-halves (4 upper-right +
/// 4 lower-left) so each half slides cleanly outward along the bar axis during
/// the kinetic split reveal.
class _KineticSplitBarsPainter extends CustomPainter {
  final Color color;
  final double split;

  const _KineticSplitBarsPainter({
    required this.color,
    required this.split,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height) * 0.64;
    if (dim <= 0) return;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    // Align local +X along the upper-right diagonal (bar axis).
    canvas.rotate(-math.pi / 4);

    final barHeight = dim * 0.17;
    final barGap = dim * 0.045;
    final pitch = barHeight + barGap;
    final halfGap = dim * 0.025; // half of the crisp center channel

    final lengths = <double>[
      dim * 0.64,
      dim * 0.90,
      dim * 0.90,
      dim * 0.64,
    ];
    // Staggered outward travel distances (inner bars shoot slightly farther).
    final stagger = <double>[0.85, 1.15, 1.05, 0.78];
    final maxTravel = dim * 0.72;
    final halfAlpha = (1.0 - (split * 0.85)).clamp(0.0, 1.0);
    final radius = Radius.circular(barHeight / 2);

    final paint = Paint()
      ..color = color.withValues(alpha: halfAlpha)
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (var i = 0; i < lengths.length; i++) {
      final yCenter = (i - 1.5) * pitch;
      final halfLen = lengths[i] / 2;
      final slide = split * maxTravel * stagger[i];
      final top = yCenter - barHeight / 2;
      final bottom = yCenter + barHeight / 2;

      // Upper-right half (flat inner edge at +halfGap, rounded outer cap).
      final tr = RRect.fromRectAndCorners(
        Rect.fromLTRB(halfGap + slide, top, halfLen + slide, bottom),
        topRight: radius,
        bottomRight: radius,
      );
      canvas.drawRRect(tr, paint);

      // Lower-left half (flat inner edge at -halfGap, rounded outer cap).
      final bl = RRect.fromRectAndCorners(
        Rect.fromLTRB(-halfLen - slide, top, -halfGap - slide, bottom),
        topLeft: radius,
        bottomLeft: radius,
      );
      canvas.drawRRect(bl, paint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _KineticSplitBarsPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.split != split;
  }
}
