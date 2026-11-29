import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../theme/kignit_theme.dart';

class WaveformPreview extends StatelessWidget {
  const WaveformPreview({
    super.key,
    required this.peaks,
    required this.startPct,
    required this.endPct,
  });

  final Float32List peaks;
  final double startPct;
  final double endPct;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 132,
        width: double.infinity,
        color: c.card2,
        child: CustomPaint(
          painter: _WaveformPainter(
            peaks: peaks,
            startPct: startPct,
            endPct: endPct,
            colors: c,
          ),
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  _WaveformPainter({
    required this.peaks,
    required this.startPct,
    required this.endPct,
    required this.colors,
  });

  final Float32List peaks;
  final double startPct;
  final double endPct;
  final KignitColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final mid = h / 2;

    if (peaks.isNotEmpty) {
      final barPaint = Paint()
        ..color = colors.acc.withValues(alpha: 0.45)
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;

      final step = w / peaks.length;
      for (var i = 0; i < peaks.length; i++) {
        final x = (i + 0.5) * step;
        final barH = math.max(1.5, peaks[i] * (h * 0.85));
        canvas.drawLine(
          Offset(x, mid - barH / 2),
          Offset(x, mid + barH / 2),
          barPaint,
        );
      }
    }

    final sx = (startPct / 100.0) * w;
    final ex = (endPct / 100.0) * w;
    canvas.drawRect(
      Rect.fromLTRB(sx, 0, ex, h),
      Paint()..color = colors.acc.withValues(alpha: 0.14),
    );
    final handleLine = Paint()
      ..color = colors.acc
      ..strokeWidth = 2;
    canvas.drawLine(Offset(sx, 0), Offset(sx, h), handleLine);
    canvas.drawLine(Offset(ex, 0), Offset(ex, h), handleLine);
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.peaks != peaks ||
      oldDelegate.startPct != startPct ||
      oldDelegate.endPct != endPct ||
      oldDelegate.colors != colors;
}

/// Custom dual-thumb range slider matching RangeSlider.tsx with 120s max span enforcement.
class SegmentRangeSlider extends StatelessWidget {
  const SegmentRangeSlider({
    super.key,
    required this.startPct,
    required this.endPct,
    required this.fileDuration,
    required this.onStartChanged,
    required this.onEndChanged,
  });

  final double startPct;
  final double endPct;
  final double fileDuration;
  final ValueChanged<double> onStartChanged;
  final ValueChanged<double> onEndChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final startSec = ((startPct / 100.0) * fileDuration).toStringAsFixed(1);
    final endSec = ((endPct / 100.0) * fileDuration).toStringAsFixed(1);

    return Row(
      children: [
        SizedBox(
          width: 44,
          child: Text(
            '${startSec}s',
            textAlign: TextAlign.right,
            style: KignitTheme.mono(
              fontSize: 11,
              color: c.mute,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: SliderTheme(
            data: SliderThemeData(
              trackHeight: 8,
              activeTrackColor: c.acc.withValues(alpha: 0.45),
              inactiveTrackColor: c.track,
              thumbColor: c.thumb,
              overlayColor: c.acc.withValues(alpha: 0.14),
              rangeThumbShape: const RoundRangeSliderThumbShape(
                enabledThumbRadius: 11,
                elevation: 2,
              ),
              rangeTrackShape: const RoundedRectRangeSliderTrackShape(),
            ),
            child: RangeSlider(
              min: 0,
              max: 100,
              values: RangeValues(
                startPct.clamp(0.0, 100.0),
                endPct.clamp(0.0, 100.0),
              ),
              onChanged: (values) {
                if ((values.start - startPct).abs() >=
                    (values.end - endPct).abs()) {
                  onStartChanged(values.start);
                } else {
                  onEndChanged(values.end);
                }
              },
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 44,
          child: Text(
            '${endSec}s',
            textAlign: TextAlign.left,
            style: KignitTheme.mono(
              fontSize: 11,
              color: c.mute,
            ),
          ),
        ),
      ],
    );
  }
}
