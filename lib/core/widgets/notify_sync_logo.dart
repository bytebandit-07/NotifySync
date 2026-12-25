import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:notify_sync/core/theme/app_theme.dart';

/// NotifySync Logo 3 — Sliced Kinetic Bars.
///
/// Four stepped parallel rounded capsule bars angled at 45 degrees forming a
/// balanced circular optical mark, cleanly bisected perpendicular across the
/// center by a crisp negative-space channel.
class NotifySyncLogo extends StatelessWidget {
  final double size;
  final bool showBadge;
  final Color markColor;
  final Color backgroundColor;
  final double? badgeRadius;

  const NotifySyncLogo({
    super.key,
    this.size = 40,
    this.showBadge = false,
    this.markColor = Colors.white,
    this.backgroundColor = const Color(0xFF0A0A0A),
    this.badgeRadius,
  });

  @override
  Widget build(BuildContext context) {
    final markSize = showBadge ? size * 0.66 : size;
    final mark = CustomPaint(
      size: Size.square(markSize),
      painter: _SlicedKineticBarsPainter(color: markColor),
    );

    if (!showBadge) return mark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(badgeRadius ?? size * 0.28),
        border: Border.all(
          color: AppTheme.border,
          width: 1,
        ),
      ),
      alignment: Alignment.center,
      child: mark,
    );
  }
}

class _SlicedKineticBarsPainter extends CustomPainter {
  final Color color;

  const _SlicedKineticBarsPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final dim = math.min(size.width, size.height);
    if (dim <= 0) return;

    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    // Angle bars from bottom-left to top-right (-45 deg).
    canvas.rotate(-math.pi / 4);

    // Geometry normalized to dim.
    final barHeight = dim * 0.17;
    final barGap = dim * 0.045;
    final pitch = barHeight + barGap;
    final sliceGap = dim * 0.05;

    // Symmetrical stepped lengths forming a balanced circular optical silhouette.
    final lengths = <double>[
      dim * 0.64,
      dim * 0.90,
      dim * 0.90,
      dim * 0.64,
    ];

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    // Use saveLayer so the center slice cuts cleanly to true transparency.
    final bounds = Rect.fromCenter(
      center: Offset.zero,
      width: dim * 1.6,
      height: dim * 1.6,
    );
    canvas.saveLayer(bounds, Paint());

    for (var i = 0; i < lengths.length; i++) {
      final yCenter = (i - 1.5) * pitch;
      final halfLen = lengths[i] / 2;
      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTRB(
          -halfLen,
          yCenter - barHeight / 2,
          halfLen,
          yCenter + barHeight / 2,
        ),
        Radius.circular(barHeight / 2),
      );
      canvas.drawRRect(rrect, paint);
    }

    // Cut crisp perpendicular negative-space channel through the center.
    final clearPaint = Paint()
      ..blendMode = BlendMode.clear
      ..isAntiAlias = true;
    canvas.drawRect(
      Rect.fromCenter(
        center: Offset.zero,
        width: sliceGap,
        height: dim * 1.4,
      ),
      clearPaint,
    );

    canvas.restore(); // layer
    canvas.restore(); // transform
  }

  @override
  bool shouldRepaint(covariant _SlicedKineticBarsPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
