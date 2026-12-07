import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/state/vela_controller.dart';
import '../theme/vela_theme.dart';

class SpeedSparkline extends StatelessWidget {
  final List<SpeedSample> samples;
  final double height;

  const SpeedSparkline({
    super.key,
    required this.samples,
    this.height = 84,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _SparklinePainter(samples),
      ),
    );
  }
}

class _SparklinePainter extends CustomPainter {
  final List<SpeedSample> samples;
  _SparklinePainter(this.samples);

  @override
  void paint(Canvas canvas, Size size) {
    if (samples.length < 2) return;

    var maxVal = 1024;
    for (final s in samples) {
      maxVal = math.max(maxVal, math.max(s.downBps, s.upBps));
    }

    final gridPaint = Paint()
      ..color = VelaColors.border.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    for (var i = 1; i <= 2; i++) {
      final y = size.height * (i / 3);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    _drawSeries(
      canvas,
      size,
      samples.map((s) => s.downBps.toDouble()).toList(),
      maxVal.toDouble(),
      VelaColors.primary,
      fillAlpha: 0.20,
    );
    _drawSeries(
      canvas,
      size,
      samples.map((s) => s.upBps.toDouble()).toList(),
      maxVal.toDouble(),
      VelaColors.secondary,
      fillAlpha: 0.08,
    );
  }

  void _drawSeries(
    Canvas canvas,
    Size size,
    List<double> values,
    double maxVal,
    Color color, {
    required double fillAlpha,
  }) {
    final stepX = size.width / (values.length - 1);
    final linePath = Path();
    final fillPath = Path();

    for (var i = 0; i < values.length; i++) {
      final x = i * stepX;
      final norm = (values[i] / maxVal).clamp(0.0, 1.0);
      final y = size.height - (norm * (size.height - 8)) - 4;
      if (i == 0) {
        linePath.moveTo(x, y);
        fillPath.moveTo(x, size.height);
        fillPath.lineTo(x, y);
      } else {
        final prevX = (i - 1) * stepX;
        final prevNorm = (values[i - 1] / maxVal).clamp(0.0, 1.0);
        final prevY = size.height - (prevNorm * (size.height - 8)) - 4;
        final midX = (prevX + x) / 2;
        linePath.cubicTo(midX, prevY, midX, y, x, y);
        fillPath.cubicTo(midX, prevY, midX, y, x, y);
      }
      if (i == values.length - 1) {
        fillPath.lineTo(x, size.height);
        fillPath.close();
      }
    }

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          color.withValues(alpha: fillAlpha),
          color.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    canvas.drawPath(fillPath, fillPaint);

    final strokePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(linePath, strokePaint);
  }

  @override
  bool shouldRepaint(covariant _SparklinePainter oldDelegate) => true;
}
