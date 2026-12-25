import 'package:flutter/material.dart';
import 'package:notify_sync/core/theme/app_theme.dart';

/// Dark Obsidian Bento container with optional ambient corner glow or
/// signature icy-white contrast gradient.
class BentoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final Color? glowColor;
  final Alignment glowAlignment;
  final double glowOpacity;
  final double glowRadius;
  final Color? secondaryGlowColor;
  final Alignment secondaryGlowAlignment;
  final double secondaryGlowOpacity;
  final bool isIce;
  final VoidCallback? onTap;

  const BentoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.color,
    this.borderColor,
    this.glowColor,
    this.glowAlignment = Alignment.topRight,
    this.glowOpacity = 0.28,
    this.glowRadius = 1.1,
    this.secondaryGlowColor,
    this.secondaryGlowAlignment = Alignment.bottomLeft,
    this.secondaryGlowOpacity = 0.16,
    this.isIce = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(borderRadius);
    final decoration = isIce
        ? BoxDecoration(
            borderRadius: radius,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [AppTheme.iceTop, AppTheme.iceBot],
            ),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.65),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFB8D4F5).withValues(alpha: 0.14),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          )
        : BoxDecoration(
            color: color ?? AppTheme.card,
            borderRadius: radius,
            border: Border.all(
              color: borderColor ?? AppTheme.border,
              width: 1,
            ),
          );

    Widget content = Padding(padding: padding, child: child);

    if (onTap != null) {
      content = Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: content,
        ),
      );
    }

    if (glowColor == null && secondaryGlowColor == null) {
      return Container(
        decoration: decoration,
        clipBehavior: Clip.antiAlias,
        child: content,
      );
    }

    return Container(
      decoration: decoration,
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          if (glowColor != null)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: glowAlignment,
                      radius: glowRadius,
                      colors: [
                        glowColor!.withValues(alpha: glowOpacity),
                        glowColor!.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          if (secondaryGlowColor != null)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: secondaryGlowAlignment,
                      radius: 0.95,
                      colors: [
                        secondaryGlowColor!
                            .withValues(alpha: secondaryGlowOpacity),
                        secondaryGlowColor!.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          content,
        ],
      ),
    );
  }
}
