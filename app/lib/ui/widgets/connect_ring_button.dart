import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/vpn_models.dart';
import '../theme/vela_theme.dart';

class ConnectRingButton extends StatefulWidget {
  final ConnectionStateStatus status;
  final bool isBusy;
  final String label;
  final VoidCallback onPressed;

  const ConnectRingButton({
    super.key,
    required this.status,
    required this.isBusy,
    required this.label,
    required this.onPressed,
  });

  @override
  State<ConnectRingButton> createState() => _ConnectRingButtonState();
}

class _ConnectRingButtonState extends State<ConnectRingButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animCtrl;
  bool _hovered = false;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _syncAnimation();
  }

  @override
  void didUpdateWidget(covariant ConnectRingButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAnimation();
  }

  void _syncAnimation() {
    final active = widget.status == ConnectionStateStatus.connected ||
        widget.status == ConnectionStateStatus.connecting ||
        widget.isBusy;
    if (active && !_animCtrl.isAnimating) {
      _animCtrl.repeat();
    } else if (!active && _animCtrl.isAnimating) {
      _animCtrl.stop();
      _animCtrl.value = 0;
    }
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final targetAccent = switch (widget.status) {
      ConnectionStateStatus.connected => VelaColors.primary,
      ConnectionStateStatus.connecting => VelaColors.warning,
      ConnectionStateStatus.error => VelaColors.danger,
      ConnectionStateStatus.disconnected => VelaColors.secondary,
    };

    final active = widget.status == ConnectionStateStatus.connected ||
        widget.status == ConnectionStateStatus.connecting ||
        widget.isBusy;

    final scale = _pressed ? 0.94 : (_hovered ? 1.035 : 1.0);

    return TweenAnimationBuilder<Color?>(
      tween: ColorTween(end: targetAccent),
      duration: const Duration(milliseconds: 350),
      builder: (context, animatedColor, _) {
        final accent = animatedColor ?? targetAccent;
        return AnimatedBuilder(
          animation: _animCtrl,
          builder: (context, _) {
            final t = _animCtrl.value;
            final pulse =
                active ? (0.5 - 0.5 * math.cos(t * math.pi * 2)) : 0.0;

            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setState(() => _hovered = true),
              onExit: (_) => setState(() {
                _hovered = false;
                _pressed = false;
              }),
              child: GestureDetector(
                onTapDown: (_) => setState(() => _pressed = true),
                onTapUp: (_) => setState(() => _pressed = false),
                onTapCancel: () => setState(() => _pressed = false),
                onTap: widget.isBusy ? null : widget.onPressed,
                child: AnimatedScale(
                  scale: scale,
                  duration: const Duration(milliseconds: 160),
                  curve: Curves.easeOutCubic,
                  child: SizedBox(
                    width: 210,
                    height: 210,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Expanding ripple waves while active
                        if (active)
                          CustomPaint(
                            size: const Size(210, 210),
                            painter: _RippleWavePainter(
                              accent: accent,
                              progress: t,
                            ),
                          ),
                        // Ambient soft halo
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 320),
                          width: 170,
                          height: 170,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color: accent.withValues(
                                  alpha: active
                                      ? 0.22 + pulse * 0.16
                                      : (_hovered ? 0.18 : 0.08),
                                ),
                                blurRadius: active ? 46 + pulse * 20 : 28,
                                spreadRadius: active ? 3 + pulse * 6 : 1,
                              ),
                            ],
                          ),
                        ),
                        // Dual counter-rotating orbital scanner dial
                        CustomPaint(
                          size: const Size(182, 182),
                          painter: _OrbDialPainter(
                            accent: accent,
                            progress: t,
                            active: active,
                          ),
                        ),
                        // Inner glass core
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          width: 138,
                          height: 138,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: active
                                  ? [
                                      Color.lerp(
                                        VelaColors.surfaceElevated,
                                        accent,
                                        0.12,
                                      )!,
                                      const Color(0xFF0A111C),
                                    ]
                                  : [
                                      VelaColors.surfaceElevated,
                                      const Color(0xFF0A0F18),
                                    ],
                            ),
                            border: Border.all(
                              color: accent.withValues(
                                alpha: active ? 0.65 : (_hovered ? 0.42 : 0.24),
                              ),
                              width: 1.6,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: (widget.status ==
                                            ConnectionStateStatus.connecting ||
                                        widget.isBusy)
                                    ? SizedBox(
                                        key: const ValueKey('loader'),
                                        width: 38,
                                        height: 38,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 3,
                                          color: accent,
                                        ),
                                      )
                                    : Icon(
                                        widget.status ==
                                                ConnectionStateStatus.connected
                                            ? Icons.shield_rounded
                                            : Icons.power_settings_new_rounded,
                                        key: ValueKey(widget.status),
                                        size: 44,
                                        color: accent,
                                      ),
                              ),
                              const SizedBox(height: 8),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: Text(
                                  widget.label,
                                  key: ValueKey(widget.label),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? accent
                                        : VelaColors.textSecondary,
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
              ),
            );
          },
        );
      },
    );
  }
}

class _RippleWavePainter extends CustomPainter {
  final Color accent;
  final double progress;
  _RippleWavePainter({required this.accent, required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    for (final offset in [0.0, 0.5]) {
      final p = (progress + offset) % 1.0;
      final radius = 72.0 + p * 32.0;
      final alpha = (1.0 - p) * 0.28;
      final paint = Paint()
        ..color = accent.withValues(alpha: alpha)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(center, radius, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _RippleWavePainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}

class _OrbDialPainter extends CustomPainter {
  final Color accent;
  final double progress;
  final bool active;

  _OrbDialPainter({
    required this.accent,
    required this.progress,
    required this.active,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width / 2 - 4;
    final innerRadius = outerRadius - 7;

    final trackPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.06)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawCircle(center, outerRadius, trackPaint);

    final primaryArc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active ? 3.0 : 1.8
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        transform: GradientRotation(progress * math.pi * 2),
        colors: [
          accent.withValues(alpha: 0.0),
          accent.withValues(alpha: active ? 0.95 : 0.35),
          accent.withValues(alpha: 0.0),
        ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, primaryArc);

    if (active) {
      final counterArc = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..shader = SweepGradient(
          transform: GradientRotation(-progress * math.pi * 2),
          colors: [
            VelaColors.secondary.withValues(alpha: 0.0),
            VelaColors.secondary.withValues(alpha: 0.55),
            VelaColors.secondary.withValues(alpha: 0.0),
          ],
          stops: const [0.0, 0.45, 1.0],
        ).createShader(Rect.fromCircle(center: center, radius: innerRadius));
      canvas.drawCircle(center, innerRadius, counterArc);
    }
  }

  @override
  bool shouldRepaint(covariant _OrbDialPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.active != active ||
      oldDelegate.accent != accent;
}
