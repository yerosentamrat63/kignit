import 'package:flutter/material.dart';

class LyreLogo extends StatelessWidget {
  const LyreLogo({
    super.key,
    required this.size,
    required this.color,
    this.simplified = false,
  });

  final double size;
  final Color color;
  final bool simplified;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LyrePainter(color: color, simplified: simplified),
    );
  }
}

class _LyrePainter extends CustomPainter {
  _LyrePainter({required this.color, required this.simplified});

  final Color color;
  final bool simplified;

  @override
  void paint(Canvas canvas, Size size) {
    final sx = size.width / 96.0;
    final sy = size.height / 96.0;
    canvas.save();
    canvas.scale(sx, sy);

    final framePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = simplified ? 8.0 : 5.0;

    final bodyPath = Path()
      ..moveTo(24, 16)
      ..cubicTo(24, 46, 30, 64, 48, 72)
      ..cubicTo(66, 64, 72, 46, 72, 16);
    canvas.drawPath(bodyPath, framePaint);

    if (simplified) {
      canvas.drawLine(const Offset(14, 18), const Offset(82, 18), framePaint);
      canvas.drawLine(const Offset(38, 82), const Offset(58, 82), framePaint);
    } else {
      canvas.drawLine(const Offset(16, 18), const Offset(80, 18), framePaint);
      canvas.drawLine(const Offset(40, 80), const Offset(56, 80), framePaint);
    }

    final stringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = simplified ? 5.0 : 2.5;

    if (simplified) {
      canvas.drawLine(const Offset(37, 22), const Offset(37, 58), stringPaint);
      canvas.drawLine(const Offset(48, 22), const Offset(48, 66), stringPaint);
      canvas.drawLine(const Offset(59, 22), const Offset(59, 58), stringPaint);
    } else {
      canvas.drawLine(const Offset(33, 20), const Offset(33, 58), stringPaint);
      canvas.drawLine(const Offset(40.5, 20), const Offset(40.5, 64), stringPaint);
      canvas.drawLine(const Offset(48, 20), const Offset(48, 66), stringPaint);
      canvas.drawLine(const Offset(55.5, 20), const Offset(55.5, 64), stringPaint);
      canvas.drawLine(const Offset(63, 20), const Offset(63, 58), stringPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _LyrePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.simplified != simplified;
}
