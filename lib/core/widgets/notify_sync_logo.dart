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
  final Color? markColor;
  final Color? backgroundColor;
  final double? badgeRadius;

  const NotifySyncLogo({
    super.key,
    this.size = 40,
    this.showBadge = false,
    this.markColor,
    this.backgroundColor,
    this.badgeRadius,
  });

  @override
  Widget build(BuildContext context) {
    final bento = context.bento;
    final resolvedMark =
        markColor ?? (showBadge ? Colors.white : bento.logoColor);
    final resolvedBg = backgroundColor ??
        (bento.isDark ? const Color(0xFF0A0A0A) : const Color(0xFF0F172A));

    final markSize = showBadge ? size * 0.66 : size;
    final mark = CustomPaint(
      size: Size.square(markSize),
      painter: _SlicedKineticBarsPainter(color: resolvedMark),
    );

    if (!showBadge) return mark;

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: resolvedBg,
        borderRadius: BorderRadius.circular(badgeRadius ?? size * 0.28),
        border: Border.all(
          color: bento.isDark ? bento.border : Colors.transparent,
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
    canvas.rotate(-math.pi / 4);

    final barHeight = dim * 0.17;
    final barGap = dim * 0.045;
    final pitch = barHeight + barGap;
    final halfGap = dim * 0.025;

    final lengths = <double>[
      dim * 0.64,
      dim * 0.90,
      dim * 0.90,
      dim * 0.64,
    ];
    final radius = Radius.circular(barHeight / 2);

    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    for (var i = 0; i < lengths.length; i++) {
      final yCenter = (i - 1.5) * pitch;
      final halfLen = lengths[i] / 2;
      final top = yCenter - barHeight / 2;
      final bottom = yCenter + barHeight / 2;

      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(halfGap, top, halfLen, bottom),
          topRight: radius,
          bottomRight: radius,
        ),
        paint,
      );
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTRB(-halfLen, top, -halfGap, bottom),
          topLeft: radius,
          bottomLeft: radius,
        ),
        paint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SlicedKineticBarsPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
