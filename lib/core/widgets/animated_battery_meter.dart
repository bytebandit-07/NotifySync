import 'package:flutter/material.dart';
import 'package:notify_sync/core/theme/app_theme.dart';

/// Signature Bento vertical segmented battery meter with smooth level animation
/// and continuous upward charging wave glow.
class AnimatedBatteryMeter extends StatefulWidget {
  final int batteryLevel; // 0..100 or -1 for unknown
  final bool isCharging;
  final int segments;
  final double width;
  final double height;

  const AnimatedBatteryMeter({
    super.key,
    required this.batteryLevel,
    required this.isCharging,
    this.segments = 8,
    this.width = 68,
    this.height = 128,
  });

  static Color colorForLevel(int level) {
    if (level < 0) return AppTheme.dim;
    if (level < 20) return AppTheme.red;
    if (level < 50) return AppTheme.amber;
    return AppTheme.green;
  }

  static Color topGradientForLevel(int level) {
    if (level < 0) return AppTheme.textSecondary;
    if (level < 20) return const Color(0xFFFF7A7A);
    if (level < 50) return const Color(0xFFFCD34D);
    return AppTheme.lime;
  }

  @override
  State<AnimatedBatteryMeter> createState() => _AnimatedBatteryMeterState();
}

class _AnimatedBatteryMeterState extends State<AnimatedBatteryMeter>
    with SingleTickerProviderStateMixin {
  late final AnimationController _chargeController;

  @override
  void initState() {
    super.initState();
    _chargeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    );
    if (widget.isCharging) {
      _chargeController.repeat();
    }
  }

  @override
  void didUpdateWidget(covariant AnimatedBatteryMeter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCharging && !_chargeController.isAnimating) {
      _chargeController.repeat();
    } else if (!widget.isCharging && _chargeController.isAnimating) {
      _chargeController.stop();
      _chargeController.value = 0;
    }
  }

  @override
  void dispose() {
    _chargeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetLevel = widget.batteryLevel < 0
        ? 0.0
        : widget.batteryLevel.clamp(0, 100).toDouble();
    final isUnknown = widget.batteryLevel < 0;
    final baseColor = AnimatedBatteryMeter.colorForLevel(widget.batteryLevel);
    final topColor =
        AnimatedBatteryMeter.topGradientForLevel(widget.batteryLevel);

    return SizedBox(
      width: widget.width,
      height: widget.height,
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(end: targetLevel),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeOutCubic,
        builder: (context, animatedLevel, _) {
          final segCount = widget.segments.clamp(6, 12);
          final exactFilled = (animatedLevel / 100.0) * segCount;

          return Column(
            children: [
              // Top battery terminal cap
              Container(
                width: widget.width * 0.42,
                height: 6,
                decoration: BoxDecoration(
                  color: const Color(0xFF1D222B),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(4),
                  ),
                  border: Border.all(
                    color: const Color(0xFF2D3440),
                    width: 1.4,
                  ),
                ),
              ),
              // Main capsule body
              Expanded(
                child: AnimatedBuilder(
                  animation: _chargeController,
                  builder: (context, _) {
                    final wave = _chargeController.value;
                    final pulseOpacity = widget.isCharging
                        ? (0.65 + 0.35 * (1 - (wave - 0.5).abs() * 2))
                        : 1.0;

                    return Container(
                      width: widget.width,
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0D1014),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: widget.isCharging
                              ? baseColor.withValues(alpha: 0.55)
                              : const Color(0xFF2D3440),
                          width: 1.8,
                        ),
                        boxShadow: (!isUnknown && widget.batteryLevel >= 15)
                            ? [
                                BoxShadow(
                                  color: baseColor.withValues(
                                    alpha: widget.isCharging ? 0.24 : 0.12,
                                  ),
                                  blurRadius: 16,
                                  spreadRadius: 0,
                                ),
                              ]
                            : null,
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Column(
                            verticalDirection: VerticalDirection.up,
                            children: List.generate(segCount, (index) {
                              final fillFraction =
                                  (exactFilled - index).clamp(0.0, 1.0);
                              final isLit = !isUnknown && fillFraction > 0.05;

                              // Upward charging wave boost across segments.
                              double waveBoost = 0.0;
                              if (widget.isCharging && segCount > 0) {
                                final wavePos = wave * (segCount + 1.5) - 0.75;
                                final dist = (index - wavePos).abs();
                                if (dist < 1.8) {
                                  waveBoost = (1.0 - dist / 1.8);
                                }
                              }

                              final segmentColor = isLit
                                  ? Color.lerp(
                                        baseColor,
                                        topColor,
                                        (index / segCount) * 0.75 +
                                            waveBoost * 0.25,
                                      ) ??
                                      baseColor
                                  : (widget.isCharging && waveBoost > 0.35
                                      ? baseColor.withValues(
                                          alpha: waveBoost * 0.28,
                                        )
                                      : const Color(0xFF181C22));

                              return Expanded(
                                child: Container(
                                  margin: EdgeInsets.only(
                                    top: index == segCount - 1 ? 0 : 3.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isLit
                                        ? segmentColor.withValues(
                                            alpha: (0.45 + 0.55 * fillFraction)
                                                .clamp(0.0, 1.0),
                                          )
                                        : segmentColor,
                                    borderRadius: BorderRadius.circular(4),
                                    boxShadow: (isLit && waveBoost > 0.25)
                                        ? [
                                            BoxShadow(
                                              color: topColor.withValues(
                                                alpha: waveBoost * 0.65,
                                              ),
                                              blurRadius: 8,
                                            ),
                                          ]
                                        : null,
                                  ),
                                ),
                              );
                            }),
                          ),
                          if (widget.isCharging)
                            Opacity(
                              opacity: pulseOpacity,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0A0C10)
                                      .withValues(alpha: 0.78),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: topColor.withValues(alpha: 0.7),
                                    width: 1,
                                  ),
                                ),
                                child: Icon(
                                  Icons.bolt_rounded,
                                  size: 16,
                                  color: topColor,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
