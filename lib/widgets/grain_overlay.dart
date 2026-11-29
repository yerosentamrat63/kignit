import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Subtle deterministic grain texture over the parchment/obsidian background.
class GrainOverlay extends StatefulWidget {
  const GrainOverlay({super.key, required this.isDark});

  final bool isDark;

  @override
  State<GrainOverlay> createState() => _GrainOverlayState();
}

class _GrainOverlayState extends State<GrainOverlay> {
  static ui.Image? _cachedLight;
  static ui.Image? _cachedDark;

  @override
  void initState() {
    super.initState();
    _ensureTile();
  }

  @override
  void didUpdateWidget(covariant GrainOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isDark != widget.isDark) {
      _ensureTile();
    }
  }

  Future<void> _ensureTile() async {
    if (widget.isDark && _cachedDark != null) return;
    if (!widget.isDark && _cachedLight != null) return;

    const size = 96;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final rng = math.Random(widget.isDark ? 42 : 17);
    final baseColor =
        widget.isDark ? const Color(0xFFD8D0BC) : const Color(0xFF11120D);
    final maxAlpha = widget.isDark ? 0.045 : 0.055;

    final paint = Paint();
    for (var y = 0; y < size; y += 2) {
      for (var x = 0; x < size; x += 2) {
        final v = rng.nextDouble();
        if (v > 0.45) {
          paint.color = baseColor.withValues(alpha: (v - 0.45) * maxAlpha * 2);
          canvas.drawRect(
            Rect.fromLTWH(x.toDouble(), y.toDouble(), 1.5, 1.5),
            paint,
          );
        }
      }
    }

    final picture = recorder.endRecording();
    final img = await picture.toImage(size, size);
    if (!mounted) return;
    setState(() {
      if (widget.isDark) {
        _cachedDark = img;
      } else {
        _cachedLight = img;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final img = widget.isDark ? _cachedDark : _cachedLight;
    if (img == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _TilePainter(img),
          size: Size.infinite,
        ),
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  _TilePainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      Matrix4.identity().storage,
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()..shader = shader,
    );
  }

  @override
  bool shouldRepaint(covariant _TilePainter oldDelegate) =>
      oldDelegate.image != image;
}
