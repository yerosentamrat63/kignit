import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/pitch.dart';
import '../theme/kignit_theme.dart';

/// 248x248 12-note circular ring from Main.dc.html.
/// In idle mode highlights the classic C Tizita pentatonic polygon;
/// during live capture or results, illuminates active pitch classes and
/// animates the center bars with [liveLevel].
class NoteRingWidget extends StatelessWidget {
  const NoteRingWidget({
    super.key,
    required this.pitchNames,
    this.activeMatch,
    this.histogram,
    this.liveLevel = 0.0,
    this.isRecording = false,
  });

  final List<String> pitchNames;
  final KignitMatch? activeMatch;
  final List<double>? histogram;
  final double liveLevel;
  final bool isRecording;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final litMask = List<bool>.filled(12, false);

    if (activeMatch != null) {
      for (final d in scaleDegrees(activeMatch!.kignit)) {
        litMask[(activeMatch!.tonic + d) % 12] = true;
      }
    } else if (isRecording &&
        histogram != null &&
        histogram!.any((v) => v > 0)) {
      final maxV = histogram!.reduce(math.max);
      final threshold = maxV * 0.25;
      for (var i = 0; i < 12; i++) {
        if (histogram![i] > 0 && histogram![i] >= threshold) {
          litMask[i] = true;
        }
      }
    } else {
      // Default C Tizita pentatonic (C, D, E, G, A) matching Main.dc.html
      for (final i in const [0, 2, 4, 7, 9]) {
        litMask[i] = true;
      }
    }

    return SizedBox(
      width: 248,
      height: 248,
      child: CustomPaint(
        painter: _NoteRingPainter(
          colors: c,
          pitchNames: pitchNames,
          litMask: litMask,
          liveLevel: liveLevel,
          isRecording: isRecording,
        ),
      ),
    );
  }
}

class _NoteRingPainter extends CustomPainter {
  _NoteRingPainter({
    required this.colors,
    required this.pitchNames,
    required this.litMask,
    required this.liveLevel,
    required this.isRecording,
  });

  final KignitColors colors;
  final List<String> pitchNames;
  final List<bool> litMask;
  final double liveLevel;
  final bool isRecording;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 348.0;
    canvas.save();
    canvas.translate(14 * scale, 14 * scale);
    canvas.scale(scale);

    const cx = 160.0;
    const cy = 160.0;
    const trackRadius = 112.0;
    const nodeRadius = 118.0;
    const labelRadius = 140.0;

    // Outer reference circle
    canvas.drawCircle(
      const Offset(cx, cy),
      trackRadius,
      Paint()
        ..color = colors.ink.withValues(alpha: 0.16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );

    // Polygon connecting lit notes in clockwise chromatic order
    final polyPoints = <Offset>[];
    for (var i = 0; i < 12; i++) {
      if (!litMask[i]) continue;
      final angle = -math.pi / 2 + (i * math.pi * 2 / 12);
      polyPoints.add(
        Offset(
          cx + nodeRadius * math.cos(angle),
          cy + nodeRadius * math.sin(angle),
        ),
      );
    }

    if (polyPoints.length >= 2) {
      final path = Path()..moveTo(polyPoints.first.dx, polyPoints.first.dy);
      for (var i = 1; i < polyPoints.length; i++) {
        path.lineTo(polyPoints[i].dx, polyPoints[i].dy);
      }
      if (polyPoints.length >= 3) {
        path.close();
        canvas.drawPath(
          path,
          Paint()
            ..color = colors.acc.withValues(alpha: 0.12)
            ..style = PaintingStyle.fill,
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = colors.acc
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5
          ..strokeJoin = StrokeJoin.round,
      );
    }

    // 12 chromatic nodes + labels
    final dimDotPaint = Paint()..color = colors.dim;
    final litDotPaint = Paint()..color = colors.acc;

    for (var i = 0; i < 12; i++) {
      final angle = -math.pi / 2 + (i * math.pi * 2 / 12);
      final nx = cx + nodeRadius * math.cos(angle);
      final ny = cy + nodeRadius * math.sin(angle);
      final isLit = litMask[i];

      canvas.drawCircle(
        Offset(nx, ny),
        isLit ? 6.5 : 3.0,
        isLit ? litDotPaint : dimDotPaint,
      );

      final lx = cx + labelRadius * math.cos(angle);
      final ly = cy + labelRadius * math.sin(angle);

      final tp = TextPainter(
        text: TextSpan(
          text: pitchNames[i],
          style: KignitTheme.mono(
            fontSize: isLit ? 12.5 : 11.0,
            fontWeight: isLit ? FontWeight.w700 : FontWeight.w500,
            color: isLit ? colors.ink : colors.mute,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();

      tp.paint(canvas, Offset(lx - tp.width / 2, ly - tp.height / 2));
    }

    // Center equalizer bars (9 bars matching Main.dc.html)
    const baseHeights = [10.0, 22.0, 36.0, 24.0, 48.0, 30.0, 40.0, 18.0, 10.0];
    final boost = isRecording ? (0.35 + (liveLevel * 6.0).clamp(0.0, 1.35)) : 1.0;
    final barPaint = Paint()..color = colors.acc;

    for (var i = 0; i < baseHeights.length; i++) {
      final x = 126.0 + i * 8.0;
      final h = (baseHeights[i] * boost).clamp(6.0, 72.0);
      final y = cy - h / 2;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x, y, 4, h),
          const Radius.circular(2),
        ),
        barPaint,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _NoteRingPainter oldDelegate) {
    if (oldDelegate.colors != colors ||
        oldDelegate.liveLevel != liveLevel ||
        oldDelegate.isRecording != isRecording) {
      return true;
    }
    for (var i = 0; i < 12; i++) {
      if (oldDelegate.litMask[i] != litMask[i] ||
          oldDelegate.pitchNames[i] != pitchNames[i]) {
        return true;
      }
    }
    return false;
  }
}
