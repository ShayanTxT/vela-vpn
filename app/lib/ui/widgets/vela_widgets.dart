import 'package:flutter/material.dart';

import '../theme/vela_theme.dart';

/// Displays numbers, speeds, IP:port, and latency strictly LTR inside RTL layouts.
class LtrText extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final TextOverflow? overflow;
  final int? maxLines;

  const LtrText(
    this.text, {
    super.key,
    this.style,
    this.overflow,
    this.maxLines,
  });

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      textDirection: TextDirection.ltr,
      overflow: overflow,
      maxLines: maxLines,
      style: style,
    );
  }
}

class VelaCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;

  const VelaCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color ?? VelaColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor ?? VelaColors.hairline),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: child,
      ),
    );
  }
}

class VelaSegmentOption<T> {
  final T value;
  final String label;
  final IconData? icon;

  const VelaSegmentOption({
    required this.value,
    required this.label,
    this.icon,
  });
}

/// Sleek pill-style segmented control with zero chunky material chip borders.
class VelaSegmentedToggle<T> extends StatelessWidget {
  final T value;
  final List<VelaSegmentOption<T>> options;
  final ValueChanged<T> onChanged;
  final bool accentFill;

  const VelaSegmentedToggle({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.accentFill = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFF080C14),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: VelaColors.hairline),
      ),
      child: Row(
        children: options.map((opt) {
          final selected = opt.value == value;
          final activeBg =
              accentFill ? VelaColors.primary : VelaColors.surfaceHover;
          final activeFg =
              accentFill ? const Color(0xFF041A14) : VelaColors.textPrimary;

          return Expanded(
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(opt.value),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: selected ? activeBg : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (opt.icon != null) ...[
                        Icon(
                          opt.icon,
                          size: 15,
                          color: selected
                              ? (accentFill ? activeFg : VelaColors.primary)
                              : VelaColors.textMuted,
                        ),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          opt.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight:
                                selected ? FontWeight.w700 : FontWeight.w500,
                            color: selected ? activeFg : VelaColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class LatencyBadge extends StatelessWidget {
  final int latencyMs;
  const LatencyBadge({super.key, required this.latencyMs});

  @override
  Widget build(BuildContext context) {
    final color = latencyMs < 0
        ? VelaColors.danger
        : (latencyMs < 180 ? VelaColors.primary : VelaColors.warning);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: LtrText(
        latencyMs < 0 ? 'Timeout' : '$latencyMs ms',
        style: TextStyle(
          color: color,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class ProtocolBadge extends StatelessWidget {
  final String label;
  final Color color;

  const ProtocolBadge({
    super.key,
    required this.label,
    this.color = VelaColors.secondary,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(7),
      ),
      child: LtrText(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}

class VelaBrandLogo extends StatelessWidget {
  final double size;
  final bool connected;

  const VelaBrandLogo({
    super.key,
    this.size = 34,
    this.connected = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: connected
              ? [const Color(0xFF0E2925), const Color(0xFF0D1E2E)]
              : [const Color(0xFF131C2D), const Color(0xFF0B101B)],
        ),
        border: Border.all(
          color: connected
              ? VelaColors.primary.withValues(alpha: 0.65)
              : VelaColors.hairline,
          width: 1.2,
        ),
      ),
      child: CustomPaint(
        painter: _VelaLogoPainter(connected: connected),
      ),
    );
  }
}

class _VelaLogoPainter extends CustomPainter {
  final bool connected;
  _VelaLogoPainter({required this.connected});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [VelaColors.primary, VelaColors.secondary],
    ).createShader(Rect.fromLTWH(0, 0, w, h));

    final stroke = Paint()
      ..shader = shader
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.13
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      ..moveTo(w * 0.27, h * 0.30)
      ..lineTo(w * 0.50, h * 0.72)
      ..lineTo(w * 0.73, h * 0.30);

    canvas.drawPath(path, stroke);

    if (connected) {
      final dot = Paint()..color = VelaColors.primary;
      canvas.drawCircle(Offset(w * 0.50, h * 0.32), w * 0.065, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _VelaLogoPainter oldDelegate) =>
      oldDelegate.connected != connected;
}
