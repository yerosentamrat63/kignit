import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';
import '../widgets/grain_overlay.dart';
import '../widgets/kignit_header.dart';
import '../widgets/tuner_gauge.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.strings,
    required this.themeMode,
    required this.onSelectTheme,
    required this.onComplete,
    required this.onOpenLanguage,
  });

  final AppStrings strings;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onSelectTheme;
  final VoidCallback onComplete;
  final VoidCallback onOpenLanguage;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  int _step = 0;
  late final PageController _pageController;
  late final AnimationController _pluckController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _pluckController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _pluckController.dispose();
    super.dispose();
  }

  void _goNext() {
    final lastIdx = widget.strings.onboardingSlides.length - 1;
    if (_step < lastIdx) {
      _pageController.animateToPage(
        _step + 1,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    } else {
      widget.onComplete();
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final slides = s.onboardingSlides;
    final dotInactive = c.isDark
        ? const Color.fromRGBO(255, 251, 244, 0.22)
        : const Color.fromRGBO(17, 18, 13, 0.20);
    final topPad = MediaQuery.viewPaddingOf(context).top;
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
          SafeArea(
            top: false,
            bottom: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(0, topPad + 20, 0, bottomPad + 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Top bar: Skip + Globe
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: SizedBox(
                      height: 44,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: widget.onComplete,
                            style: TextButton.styleFrom(
                              foregroundColor: c.mute,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 10,
                              ),
                            ),
                            child: Text(
                              s.isAmharic
                                  ? s.onboardingSkip
                                  : s.onboardingSkip.toUpperCase(),
                              style: KignitTheme.mono(
                                fontSize: s.isAmharic ? 14 : 11,
                                fontWeight: FontWeight.w500,
                                color: c.mute,
                                letterSpacing: s.isAmharic ? 0.4 : 1.76,
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: s.langLabel,
                            child: Material(
                              key: const Key('onboarding-lang-button'),
                              color: c.card,
                              shape: CircleBorder(
                                side: BorderSide(color: c.line, width: 1),
                              ),
                              child: InkWell(
                                onTap: widget.onOpenLanguage,
                                customBorder: const CircleBorder(),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: Center(
                                    child: CustomPaint(
                                      size: const Size.square(22),
                                      painter: GlobeIconPainter(c.ink),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Swipable slides
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: slides.length,
                      onPageChanged: (idx) => setState(() => _step = idx),
                      itemBuilder: (context, idx) {
                        final slide = slides[idx];
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                height: 310,
                                width: double.infinity,
                                decoration: BoxDecoration(
                                  color: c.card,
                                  borderRadius: BorderRadius.circular(32),
                                  border: Border.all(color: c.line, width: 1),
                                ),
                                child: Center(
                                  child: switch (idx) {
                                    0 => AnimatedBuilder(
                                        animation: _pluckController,
                                        builder: (context, _) => CustomPaint(
                                          size: const Size.square(220),
                                          painter: _PluckingLyrePainter(
                                            color: c.acc,
                                            progress: _pluckController.value,
                                          ),
                                        ),
                                      ),
                                    1 => AnimatedBuilder(
                                        animation: _pluckController,
                                        builder: (context, _) => _LiveTunerDemo(
                                          strings: s,
                                          progress: _pluckController.value,
                                        ),
                                      ),
                                    2 => CustomPaint(
                                        size: const Size.square(220),
                                        painter: _OnboardingRingPainter(
                                          acc: c.acc,
                                          dot: dotInactive,
                                        ),
                                      ),
                                    _ => Padding(
                                        padding: const EdgeInsets.all(20),
                                        child: _ThemePickerStage(
                                          strings: s,
                                          isDarkSelected:
                                              widget.themeMode == ThemeMode.dark,
                                          onSelectTheme: widget.onSelectTheme,
                                        ),
                                      ),
                                  },
                                ),
                              ),
                              const SizedBox(height: 30),
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 4),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      slide.title,
                                      style: KignitTheme.display(
                                        fontSize: s.isAmharic ? 36 : 40,
                                        fontWeight: FontWeight.w800,
                                        color: c.ink,
                                        height: 1.05,
                                        letterSpacing:
                                            s.isAmharic ? -0.36 : -1.6,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Text(
                                      slide.body,
                                      style: KignitTheme.mono(
                                        fontSize: s.isAmharic ? 14.5 : 13,
                                        color: c.mute,
                                        height: s.isAmharic ? 1.75 : 1.65,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),

                  // Footer: Dots + Next / Get started
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            for (var i = 0; i < slides.length; i++) ...[
                              if (i > 0) const SizedBox(width: 8),
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: i == _step ? 28 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: i == _step ? c.acc : dotInactive,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ],
                          ],
                        ),
                        SizedBox(
                          height: 56,
                          child: ElevatedButton(
                            onPressed: _goNext,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.acc,
                              foregroundColor: c.onAcc,
                              elevation: 0,
                              minimumSize: const Size(140, 56),
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 26),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _step < slides.length - 1
                                      ? s.onboardingNext
                                      : s.onboardingStart,
                                  style: KignitTheme.display(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: c.onAcc,
                                    letterSpacing: -0.17,
                                  ),
                                ),
                                if (_step < slides.length - 1) ...[
                                  const SizedBox(width: 10),
                                  Icon(
                                    Icons.arrow_forward_rounded,
                                    size: 20,
                                    color: c.onAcc,
                                  ),
                                ],
                              ],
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
        ],
      ),
    );
  }
}

class _PluckingLyrePainter extends CustomPainter {
  _PluckingLyrePainter({required this.color, required this.progress});

  final Color color;
  final double progress;

  static const _stringConfigs = [
    (x: 33.0, bottomY: 58.0, delay: 0.20 / 3.2),
    (x: 40.5, bottomY: 64.0, delay: 0.34 / 3.2),
    (x: 48.0, bottomY: 66.0, delay: 0.48 / 3.2),
    (x: 55.5, bottomY: 64.0, delay: 0.62 / 3.2),
    (x: 63.0, bottomY: 58.0, delay: 0.76 / 3.2),
  ];

  // Keyframe offsets matching Onboarding.dc.html line 46
  static const _keyTimes = [
    0.0,
    0.06,
    0.12,
    0.20,
    0.28,
    0.38,
    0.48,
    0.58,
    0.68,
    0.78,
    0.88,
    1.0,
  ];
  static const _keyDx = [
    0.0,
    7.0,
    -7.0,
    5.0,
    -5.0,
    3.5,
    -3.5,
    2.0,
    -2.0,
    1.0,
    -1.0,
    0.0,
  ];

  double _sampleDx(double t) {
    for (var i = 0; i < _keyTimes.length - 1; i++) {
      if (t >= _keyTimes[i] && t <= _keyTimes[i + 1]) {
        final local =
            (t - _keyTimes[i]) / (_keyTimes[i + 1] - _keyTimes[i]);
        return _keyDx[i] + (_keyDx[i + 1] - _keyDx[i]) * local;
      }
    }
    return 0.0;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 96.0;
    canvas.save();
    canvas.scale(s, s);

    final framePaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final bodyPath = Path()
      ..moveTo(24, 16)
      ..cubicTo(24, 46, 30, 64, 48, 72)
      ..cubicTo(66, 64, 72, 46, 72, 16);
    canvas.drawPath(bodyPath, framePaint);
    canvas.drawLine(const Offset(16, 18), const Offset(80, 18), framePaint);
    canvas.drawLine(const Offset(40, 80), const Offset(56, 80), framePaint);

    final stringPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round;

    for (final cfg in _stringConfigs) {
      final localT = (progress - cfg.delay + 1.0) % 1.0;
      final dx = _sampleDx(localT);
      final midY = (20.0 + cfg.bottomY) / 2.0;
      final path = Path()
        ..moveTo(cfg.x, 20.0)
        ..quadraticBezierTo(cfg.x + dx, midY, cfg.x, cfg.bottomY);
      canvas.drawPath(path, stringPaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _PluckingLyrePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.progress != progress;
}

class _LiveTunerDemo extends StatelessWidget {
  const _LiveTunerDemo({
    required this.strings,
    required this.progress,
  });

  final AppStrings strings;
  final double progress;

  static const _times = [0.0, 0.22, 0.44, 0.62, 0.88, 1.0];
  static const _cents = [-32.0, 18.0, -7.0, 0.0, 0.0, -32.0];

  double _sampleCents(double t) {
    for (var i = 0; i < _times.length - 1; i++) {
      if (t >= _times[i] && t <= _times[i + 1]) {
        final span = _times[i + 1] - _times[i];
        final local = span == 0 ? 0.0 : (t - _times[i]) / span;
        final eased = Curves.easeInOut.transform(local.clamp(0.0, 1.0));
        return _cents[i] + (_cents[i + 1] - _cents[i]) * eased;
      }
    }
    return 0.0;
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final smoothCents = _sampleCents(progress);
    final roundedCents = smoothCents.round();
    final inTune = roundedCents.abs() <= 3;
    final freq = 440.0 * math.pow(2.0, smoothCents / 1200.0);
    final centsText = '${roundedCents > 0 ? '+' : ''}$roundedCents¢';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 250),
            child: TunerGauge(
              active: true,
              note: strings.pitchNames[9], // A / ላ
              octave: 4,
              cents: roundedCents,
              smoothCents: smoothCents,
            ),
          ),
          const SizedBox(height: 14),
          AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: inTune ? c.sage.withValues(alpha: 0.14) : c.card2,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: inTune ? c.sage.withValues(alpha: 0.5) : c.line,
                width: 1,
              ),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: inTune ? c.sage : c.acc,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    strings.centsStatusLabel(roundedCents).toUpperCase(),
                    style: KignitTheme.mono(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: inTune ? c.sage : c.mute,
                      letterSpacing: strings.isAmharic ? 0.4 : 1.2,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$centsText · ${freq.toStringAsFixed(1)} ${strings.hzUnit}',
                    style: KignitTheme.mono(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: c.ink,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingRingPainter extends CustomPainter {
  _OnboardingRingPainter({required this.acc, required this.dot});

  final Color acc;
  final Color dot;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 220.0;
    canvas.save();
    canvas.scale(s, s);

    const cx = 110.0;
    const cy = 110.0;
    const r = 80.0;
    const active = {0, 2, 4, 7, 9};

    final poly = Path();
    var started = false;
    for (var i = 0; i < 12; i++) {
      if (!active.contains(i)) continue;
      final a = -math.pi / 2 + i * (2 * math.pi / 12);
      final pt = Offset(cx + r * math.cos(a), cy + r * math.sin(a));
      if (!started) {
        poly.moveTo(pt.dx, pt.dy);
        started = true;
      } else {
        poly.lineTo(pt.dx, pt.dy);
      }
    }
    poly.close();
    canvas.drawPath(
      poly,
      Paint()
        ..color = acc
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );

    final activePaint = Paint()..color = acc;
    final inactivePaint = Paint()..color = dot;
    for (var i = 0; i < 12; i++) {
      final a = -math.pi / 2 + i * (2 * math.pi / 12);
      final pt = Offset(cx + r * math.cos(a), cy + r * math.sin(a));
      final isOn = active.contains(i);
      canvas.drawCircle(pt, isOn ? 9.0 : 5.0, isOn ? activePaint : inactivePaint);
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _OnboardingRingPainter oldDelegate) =>
      oldDelegate.acc != acc || oldDelegate.dot != dot;
}

class _ThemePickerStage extends StatelessWidget {
  const _ThemePickerStage({
    required this.strings,
    required this.isDarkSelected,
    required this.onSelectTheme,
  });

  final AppStrings strings;
  final bool isDarkSelected;
  final ValueChanged<ThemeMode> onSelectTheme;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ThemePreviewCard(
            label: strings.lightModeLabel,
            bgColor: KignitColors.light.bg,
            cardColor: KignitColors.light.card,
            inkColor: KignitColors.light.ink,
            accColor: KignitColors.light.acc,
            selected: !isDarkSelected,
            icon: Icons.light_mode_rounded,
            onTap: () => onSelectTheme(ThemeMode.light),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: _ThemePreviewCard(
            label: strings.darkModeLabel,
            bgColor: KignitColors.dark.bg,
            cardColor: KignitColors.dark.card,
            inkColor: KignitColors.dark.ink,
            accColor: KignitColors.dark.acc,
            selected: isDarkSelected,
            icon: Icons.dark_mode_rounded,
            onTap: () => onSelectTheme(ThemeMode.dark),
          ),
        ),
      ],
    );
  }
}

class _ThemePreviewCard extends StatelessWidget {
  const _ThemePreviewCard({
    required this.label,
    required this.bgColor,
    required this.cardColor,
    required this.inkColor,
    required this.accColor,
    required this.selected,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final Color bgColor;
  final Color cardColor;
  final Color inkColor;
  final Color accColor;
  final bool selected;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: bgColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(
          color: selected ? c.acc : c.line,
          width: selected ? 2.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, size: 22, color: inkColor),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected ? accColor : Colors.transparent,
                      border: Border.all(
                        color: selected ? accColor : inkColor.withValues(alpha: 0.25),
                        width: 1.5,
                      ),
                    ),
                    child: selected
                        ? Icon(
                            Icons.check_rounded,
                            size: 14,
                            color: bgColor,
                          )
                        : null,
                  ),
                ],
              ),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: 8,
                      width: 48,
                      decoration: BoxDecoration(
                        color: inkColor,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 6,
                      width: 72,
                      decoration: BoxDecoration(
                        color: accColor,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                label,
                style: KignitTheme.display(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: inkColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
