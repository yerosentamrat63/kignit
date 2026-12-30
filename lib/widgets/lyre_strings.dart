import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../theme/kignit_theme.dart';

/// A kirar/begena with one string per tone. The string being heard vibrates,
/// and each string fills from the bottom as its tone is heard more often.
class LyreStrings extends StatefulWidget {
  const LyreStrings({
    super.key,
    required this.pitchNames,
    this.levels,
    this.livePitchClass,
    this.pluckCount = 0,
    this.scalePitchClasses,
    this.tonic,
    this.height = 200,
  });

  final List<String> pitchNames;

  /// How much each tone has been heard, 0..1.
  final List<double>? levels;

  /// Tone sounding right now, if any.
  final int? livePitchClass;

  /// Change this whenever [livePitchClass] is heard again, to re-pluck it.
  final int pluckCount;

  /// When set, only these strings are lit (a finished result or a known scale).
  final Set<int>? scalePitchClasses;
  final int? tonic;
  final double height;

  @override
  State<LyreStrings> createState() => _LyreStringsState();
}

class _LyreStringsState extends State<LyreStrings>
    with SingleTickerProviderStateMixin {
  final _motion = _StringMotion();
  late final Ticker _ticker = createTicker(_onTick);
  Duration _last = Duration.zero;

  @override
  void didUpdateWidget(covariant LyreStrings old) {
    super.didUpdateWidget(old);
    final live = widget.livePitchClass;
    if (live == null ||
        (old.pluckCount == widget.pluckCount && old.livePitchClass == live) ||
        MediaQuery.disableAnimationsOf(context)) {
      return;
    }
    _motion.energy[live] = 1.0;
    if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _onTick(Duration elapsed) {
    final dt = (elapsed - _last).inMicroseconds / 1e6;
    _last = elapsed;
    // Stops by itself once every string is still.
    if (!_motion.advance(dt)) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _motion.dispose();
    super.dispose();
  }

  bool _isLit(int i) =>
      widget.scalePitchClasses?.contains(i) ??
      (i == widget.livePitchClass || (widget.levels?[i] ?? 0) >= 0.25);

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: widget.height,
          width: double.infinity,
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _LyrePainter(
                colors: c,
                motion: _motion,
                levels: widget.levels,
                live: widget.livePitchClass,
                scale: widget.scalePitchClasses,
                tonic: widget.tonic,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: _LyrePainter.inset),
          child: Row(
            children: [
              for (var i = 0; i < 12; i++)
                Expanded(
                  child: Text(
                    widget.pitchNames[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    style: KignitTheme.mono(
                      fontSize: 11,
                      fontWeight: _isLit(i) ? FontWeight.w700 : FontWeight.w400,
                      color: i == widget.livePitchClass
                          ? c.sage
                          : (_isLit(i) ? c.ink : c.mute),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StringMotion extends ChangeNotifier {
  final List<double> energy = List<double>.filled(12, 0);
  double time = 0;

  bool advance(double dt) {
    time += dt;
    var moving = false;
    for (var i = 0; i < 12; i++) {
      energy[i] *= math.exp(-3.2 * dt);
      if (energy[i] < 0.02) {
        energy[i] = 0;
      } else {
        moving = true;
      }
    }
    notifyListeners();
    return moving;
  }
}

class _LyrePainter extends CustomPainter {
  _LyrePainter({
    required this.colors,
    required this.motion,
    required this.levels,
    required this.live,
    required this.scale,
    required this.tonic,
  }) : super(repaint: motion);

  static const inset = 22.0;

  final KignitColors colors;
  final _StringMotion motion;
  final List<double>? levels;
  final int? live;
  final Set<int>? scale;
  final int? tonic;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    const yokeY = 14.0;
    final bodyTop = h - 34.0;

    _paintFrame(canvas, w, h, yokeY, bodyTop);

    final slot = (w - inset * 2) / 12;
    for (var i = 0; i < 12; i++) {
      final x = inset + slot * (i + 0.5);
      _paintString(canvas, i, x, yokeY, bodyTop + 14, slot);
    }
  }

  void _paintFrame(
      Canvas canvas, double w, double h, double yokeY, double bodyTop) {
    final wood = Paint()
      ..color = colors.acc
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;

    // Arms lean outward from the sound box to the yoke.
    for (final side in [-1.0, 1.0]) {
      final cx = w / 2;
      final path = Path()
        ..moveTo(cx + side * (w / 2 - 18), bodyTop + 8)
        ..quadraticBezierTo(cx + side * (w / 2 - 14), h * 0.45,
            cx + side * (w / 2 - 7), yokeY);
      canvas.drawPath(path, wood);
    }
    canvas.drawLine(Offset(5, yokeY), Offset(w - 5, yokeY), wood);

    final body = RRect.fromLTRBAndCorners(
      8, bodyTop, w - 8, h,
      topLeft: const Radius.circular(10),
      topRight: const Radius.circular(10),
      bottomLeft: const Radius.circular(24),
      bottomRight: const Radius.circular(24),
    );
    canvas.drawRRect(body, Paint()..color = colors.acc);
    // Bridge the strings rest on.
    canvas.drawLine(
      Offset(inset, bodyTop + 15),
      Offset(w - inset, bodyTop + 15),
      Paint()
        ..color = colors.onAcc.withValues(alpha: 0.55)
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round,
    );
  }

  void _paintString(
      Canvas canvas, int i, double x, double top, double bottom, double slot) {
    final inScale = scale?.contains(i);
    final level = (inScale != null ? (inScale ? 1.0 : 0.0) : (levels?[i] ?? 0.0))
        .clamp(0.0, 1.0);
    final isLive = i == live;
    final energy = motion.energy[i];
    final amp = energy * slot * 0.42;
    final phase = math.sin(motion.time * (46 + i * 1.7));

    Offset at(double t) => Offset(
          x + amp * phase * math.sin(math.pi * t),
          top + (bottom - top) * t,
        );
    Path between(double from, double to) {
      final path = Path()..moveTo(at(from).dx, at(from).dy);
      final steps = amp > 0 ? 18 : 1;
      for (var k = 1; k <= steps; k++) {
        final p = at(from + (to - from) * k / steps);
        path.lineTo(p.dx, p.dy);
      }
      return path;
    }

    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Soft blur of the string's swing while it rings.
    if (energy > 0) {
      canvas.drawPath(
        between(0, 1),
        stroke
          ..color = colors.sage.withValues(alpha: 0.22 * energy)
          ..strokeWidth = slot * 0.7,
      );
    }

    canvas.drawPath(
      between(0, 1),
      stroke
        ..color = isLive ? colors.sage : colors.dim.withValues(alpha: 0.75)
        ..strokeWidth = isLive ? 2.4 : 1.3,
    );

    // Stops above the bridge so the fill is not lost against the sound box.
    if (level > 0) {
      const base = 0.88;
      canvas.drawPath(
        between(base - (base - 0.06) * level, base),
        stroke
          ..color = isLive
              ? colors.sage
              : (i == tonic ? colors.ink : colors.acc)
          ..strokeWidth = i == tonic ? 6.5 : 5,
      );
    }

    // Tuning peg on the yoke.
    canvas.drawCircle(
      Offset(x, top),
      3.2,
      Paint()
        ..color = isLive
            ? colors.sage
            : (level > 0.25 ? colors.ink : colors.onAcc.withValues(alpha: 0.6)),
    );
  }

  @override
  bool shouldRepaint(covariant _LyrePainter old) => true;
}
