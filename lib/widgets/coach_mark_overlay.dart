import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

class CoachMarkStep {
  const CoachMarkStep({
    required this.targetKey,
    required this.title,
    this.body,
    this.summaryRows = const [],
    this.borderRadius = 28.0,
    this.padding = 8.0,
  });

  final GlobalKey targetKey;
  final String title;
  final String? body;
  final List<({String name, String desc})> summaryRows;
  final double borderRadius;
  final double padding;
}

class CoachMarkOverlay extends StatefulWidget {
  const CoachMarkOverlay({
    super.key,
    required this.steps,
    required this.strings,
    required this.onFinish,
  });

  final List<CoachMarkStep> steps;
  final AppStrings strings;
  final VoidCallback onFinish;

  @override
  State<CoachMarkOverlay> createState() => _CoachMarkOverlayState();
}

class _CoachMarkOverlayState extends State<CoachMarkOverlay> {
  int _stepIndex = 0;
  Rect? _targetRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTarget());
  }

  @override
  void didUpdateWidget(covariant CoachMarkOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.steps != widget.steps) {
      _stepIndex = 0;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measureTarget());
  }

  void _measureTarget() {
    if (!mounted || _stepIndex >= widget.steps.length) return;
    final step = widget.steps[_stepIndex];
    final ctx = step.targetKey.currentContext;
    if (ctx == null) {
      if (_targetRect != null) setState(() => _targetRect = null);
      return;
    }
    final renderBox = ctx.findRenderObject() as RenderBox?;
    if (renderBox == null || !renderBox.hasSize) return;
    final topLeft = renderBox.localToGlobal(Offset.zero);
    final raw = topLeft & renderBox.size;
    final padded = Rect.fromLTRB(
      raw.left - step.padding,
      raw.top - step.padding,
      raw.right + step.padding,
      raw.bottom + step.padding,
    );
    if (_targetRect != padded) {
      setState(() => _targetRect = padded);
    }
  }

  void _next() {
    if (_stepIndex < widget.steps.length - 1) {
      setState(() {
        _stepIndex += 1;
        _targetRect = null;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) => _measureTarget());
    } else {
      widget.onFinish();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final step = widget.steps[_stepIndex];
    final media = MediaQuery.of(context);
    final screenW = media.size.width;
    final screenH = media.size.height;

    final tipBg = c.isDark ? const Color(0xFF23241C) : const Color(0xFFFFFBF4);
    final tipInk = c.isDark ? const Color(0xFFFFFBF4) : const Color(0xFF11120D);
    final tipMute =
        c.isDark ? const Color(0xFFB3AC97) : const Color(0xFF565449);
    final rowBg = c.isDark
        ? const Color.fromRGBO(255, 251, 244, 0.07)
        : const Color.fromRGBO(86, 84, 73, 0.10);
    final goBg = c.isDark ? const Color(0xFFD8CFBC) : const Color(0xFF565449);
    final goFg = c.isDark ? const Color(0xFF11120D) : const Color(0xFFFFFBF4);

    // Place tooltip below the spotlight if it fits cleanly; otherwise above.
    final rect = _targetRect;
    final bool placeAbove;
    double? topPos;
    double? bottomPos;

    if (rect == null) {
      placeAbove = false;
      topPos = media.viewPadding.top + 120;
    } else {
      final spaceBelow = screenH - rect.bottom - media.viewPadding.bottom;
      final spaceAbove = rect.top - media.viewPadding.top;
      placeAbove = spaceBelow < 230 && spaceAbove > spaceBelow;
      if (placeAbove) {
        bottomPos = (screenH - rect.top + 16)
            .clamp(media.viewPadding.bottom + 16, screenH - 120);
      } else {
        topPos = (rect.bottom + 16)
            .clamp(media.viewPadding.top + 16, screenH - 220);
      }
    }

    final isLast = _stepIndex == widget.steps.length - 1;

    return Positioned.fill(
      child: Material(
        color: Colors.transparent,
        child: Stack(
          children: [
            // Dimmed scrim with spotlight cutout (blocks underlying taps)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: CustomPaint(
                size: Size(screenW, screenH),
                painter: _SpotlightScrimPainter(
                  hole: rect,
                  borderRadius: step.borderRadius,
                ),
              ),
            ),

            // Tooltip card
            Positioned(
              left: 20,
              right: 20,
              top: topPos,
              bottom: bottomPos,
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: tipBg,
                  borderRadius: BorderRadius.circular(26),
                  boxShadow: const [
                    BoxShadow(
                      color: Color.fromRGBO(0, 0, 0, 0.35),
                      blurRadius: 40,
                      offset: Offset(0, 16),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${_stepIndex + 1} / ${widget.steps.length}',
                      style: KignitTheme.mono(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w500,
                        color: tipMute,
                        letterSpacing: 1.68,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      step.title,
                      style: KignitTheme.display(
                        fontSize: s.isAmharic ? 24 : 26,
                        fontWeight: FontWeight.w800,
                        color: tipInk,
                        height: 1.1,
                        letterSpacing: s.isAmharic ? -0.24 : -0.9,
                      ),
                    ),
                    if (step.body != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        step.body!,
                        style: KignitTheme.mono(
                          fontSize: s.isAmharic ? 14 : 12.5,
                          color: tipMute,
                          height: s.isAmharic ? 1.7 : 1.6,
                        ),
                      ),
                    ],
                    if (step.summaryRows.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      for (var i = 0; i < step.summaryRows.length; i++) ...[
                        if (i > 0) const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: rowBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                step.summaryRows[i].name,
                                style: KignitTheme.display(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: tipInk,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                step.summaryRows[i].desc,
                                style: KignitTheme.mono(
                                  fontSize: s.isAmharic ? 13 : 11.5,
                                  color: tipMute,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton(
                          onPressed: widget.onFinish,
                          style: TextButton.styleFrom(
                            foregroundColor: tipMute,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 10,
                            ),
                          ),
                          child: Text(
                            s.isAmharic ? s.coachSkip : s.coachSkip.toUpperCase(),
                            style: KignitTheme.mono(
                              fontSize: s.isAmharic ? 14 : 11,
                              fontWeight: FontWeight.w500,
                              color: tipMute,
                              letterSpacing: s.isAmharic ? 0.3 : 1.76,
                            ),
                          ),
                        ),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _next,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: goBg,
                              foregroundColor: goFg,
                              elevation: 0,
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 24),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(24),
                              ),
                            ),
                            child: Text(
                              isLast ? s.coachGotIt : s.coachNext,
                              style: KignitTheme.display(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: goFg,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightScrimPainter extends CustomPainter {
  _SpotlightScrimPainter({required this.hole, required this.borderRadius});

  final Rect? hole;
  final double borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final scrimPaint = Paint()
      ..color = const Color.fromRGBO(17, 18, 13, 0.66);

    if (hole == null) {
      canvas.drawPath(full, scrimPaint);
      return;
    }

    final rrect = RRect.fromRectAndRadius(hole!, Radius.circular(borderRadius));
    final holePath = Path()..addRRect(rrect);
    final masked = Path.combine(PathOperation.difference, full, holePath);
    canvas.drawPath(masked, scrimPaint);

    canvas.drawRRect(
      rrect,
      Paint()
        ..color = const Color(0xFFFFFBF4)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _SpotlightScrimPainter oldDelegate) =>
      oldDelegate.hole != hole || oldDelegate.borderRadius != borderRadius;
}
