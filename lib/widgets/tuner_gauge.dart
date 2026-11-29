import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme/kignit_theme.dart';

class TunerGauge extends StatelessWidget {
  const TunerGauge({
    super.key,
    required this.active,
    required this.note,
    required this.octave,
    required this.cents,
    required this.smoothCents,
  });

  final bool active;
  final String note;
  final int octave;
  final int cents;
  final double smoothCents;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final hasNote = active && note != '—';
    final inTune = hasNote && cents.abs() <= 3;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 310),
      child: AspectRatio(
        aspectRatio: 320 / 200,
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _TunerGaugePainter(
                  colors: c,
                  hasNote: hasNote,
                  inTune: inTune,
                  smoothCents: smoothCents.clamp(-50.0, 50.0),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 26,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    hasNote ? note : '––',
                    style: KignitTheme.display(
                      fontSize: 72,
                      fontWeight: FontWeight.w800,
                      color: hasNote
                          ? (inTune ? c.sage : c.ink)
                          : c.nonote,
                      height: 0.9,
                      letterSpacing: -3.2,
                    ),
                  ),
                  if (hasNote) ...[
                    const SizedBox(width: 4),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        '$octave',
                        style: KignitTheme.mono(
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                          color: c.mute,
                          height: 1.0,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TunerGaugePainter extends CustomPainter {
  _TunerGaugePainter({
    required this.colors,
    required this.hasNote,
    required this.inTune,
    required this.smoothCents,
  });

  final KignitColors colors;
  final bool hasNote;
  final bool inTune;
  final double smoothCents;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 320.0;
    canvas.save();
    canvas.scale(scale);

    const center = Offset(160, 170);
    const radius = 100.0;
    final rect = Rect.fromCircle(center: center, radius: radius);

    // Track semicircle (pi to 2*pi)
    canvas.drawArc(
      rect,
      math.pi,
      math.pi,
      false,
      Paint()
        ..color = colors.track
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12
        ..strokeCap = StrokeCap.round,
    );

    // Sage in-tune target band at top center
    const bandHalfAngle = 0.1566; // matches 144.4..175.6 at r=100
    canvas.drawArc(
      rect,
      -math.pi / 2 - bandHalfAngle,
      bandHalfAngle * 2,
      false,
      Paint()
        ..color = colors.sage.withValues(alpha: hasNote ? 0.38 : 0.30)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 12,
    );

    // Minor ticks (-40, -30, -20, -10, +10, +20, +30, +40)
    final minorPaint = Paint()
      ..color = colors.tick
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round;
    for (final cVal in const [-40, -30, -20, -10, 10, 20, 30, 40]) {
      final a = -math.pi / 2 + (cVal / 50.0) * (math.pi / 2);
      final p1 = Offset(
        center.dx + 116 * math.cos(a),
        center.dy + 116 * math.sin(a),
      );
      final p2 = Offset(
        center.dx + 130 * math.cos(a),
        center.dy + 130 * math.sin(a),
      );
      canvas.drawLine(p1, p2, minorPaint);
    }

    // Major ticks (-50, 0, +50)
    final majorPaint = Paint()
      ..color = colors.tickMajor
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(const Offset(44, 170), const Offset(30, 170), majorPaint);
    canvas.drawLine(const Offset(276, 170), const Offset(290, 170), majorPaint);
    canvas.drawLine(const Offset(160, 62), const Offset(160, 38), majorPaint);

    // Flat & Sharp labels
    void drawSymbol(String text, Offset pos) {
      final tp = TextPainter(
        text: TextSpan(
          text: text,
          style: KignitTheme.mono(
            fontSize: 15,
            fontWeight: FontWeight.w500,
            color: colors.mute,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
    }

    drawSymbol('♭', const Offset(30, 187));
    drawSymbol('♯', const Offset(290, 187));

    // Active arc + thumb when pitch is present
    if (hasNote) {
      final sweep = (smoothCents / 50.0) * (math.pi / 2);
      final activeColor = inTune ? colors.sage : colors.acc;

      if (sweep.abs() > 0.005) {
        canvas.drawArc(
          rect,
          -math.pi / 2,
          sweep,
          false,
          Paint()
            ..color = activeColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 12
            ..strokeCap = StrokeCap.round,
        );
      }

      final thumbAngle = -math.pi / 2 + sweep;
      final thumbPos = Offset(
        center.dx + radius * math.cos(thumbAngle),
        center.dy + radius * math.sin(thumbAngle),
      );
      canvas.drawCircle(
        thumbPos,
        10,
        Paint()..color = inTune ? colors.sage : colors.thumb,
      );
      canvas.drawCircle(
        thumbPos,
        10,
        Paint()
          ..color = colors.ring
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TunerGaugePainter oldDelegate) =>
      oldDelegate.colors != colors ||
      oldDelegate.hasNote != hasNote ||
      oldDelegate.inTune != inTune ||
      oldDelegate.smoothCents != smoothCents;
}
