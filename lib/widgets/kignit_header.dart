import 'package:flutter/material.dart';

import '../theme/kignit_theme.dart';
import 'lyre_logo.dart';

class KignitHeader extends StatelessWidget {
  const KignitHeader({
    super.key,
    this.showBrand = false,
    this.brandName,
    this.eyebrow,
    required this.titleA,
    required this.titleB,
    this.lead,
    required this.isAmharic,
    required this.onLanguageTap,
    required this.langSemanticLabel,
    this.globeKey,
    this.instrumentSwitch,
  });

  final bool showBrand;
  final String? brandName;
  final String? eyebrow;
  final String titleA;
  final String titleB;
  final String? lead;
  final bool isAmharic;
  final VoidCallback onLanguageTap;
  final String langSemanticLabel;
  final Key? globeKey;
  final Widget? instrumentSwitch;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (showBrand)
                Row(
                  children: [
                    LyreLogo(size: 30, color: c.acc),
                    const SizedBox(width: 10),
                    Text(
                      brandName ?? '',
                      style: KignitTheme.display(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: c.ink,
                        height: 1.0,
                        letterSpacing: isAmharic ? -0.2 : -0.88,
                      ),
                    ),
                  ],
                )
              else
                Text(
                  (eyebrow ?? '').toUpperCase(),
                  style: KignitTheme.mono(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: c.mute,
                    letterSpacing: isAmharic ? 0.6 : 1.76,
                  ),
                ),
              if (instrumentSwitch != null)
                // Shrinks instead of overflowing on small phones and large text.
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: instrumentSwitch,
                    ),
                  ),
                ),
              Semantics(
                key: const Key('lang-button'),
                button: true,
                label: langSemanticLabel,
                child: Material(
                  key: globeKey,
                  color: c.card,
                  shape: CircleBorder(
                    side: BorderSide(color: c.line, width: 1),
                  ),
                  child: InkWell(
                    onTap: onLanguageTap,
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
        SizedBox(height: showBrand ? 24 : 14),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '$titleA '),
              TextSpan(
                text: titleB,
                style: TextStyle(color: c.acc),
              ),
            ],
          ),
          style: KignitTheme.display(
            fontSize: isAmharic ? (showBrand ? 40 : 38) : (showBrand ? 44 : 42),
            fontWeight: FontWeight.w800,
            color: c.ink,
            height: 1.05,
            letterSpacing: isAmharic ? -0.4 : -1.7,
          ),
        ),
        if (lead != null) ...[
          const SizedBox(height: 12),
          Text(
            lead!,
            style: KignitTheme.mono(
              fontSize: isAmharic ? 13.5 : 12.5,
              fontWeight: FontWeight.w400,
              color: c.mute,
              height: isAmharic ? 1.7 : 1.6,
            ),
          ),
        ],
      ],
    );
  }
}

class GlobeIconPainter extends CustomPainter {
  GlobeIconPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawCircle(Offset(12 * s, 12 * s), 9 * s, paint);
    canvas.drawLine(Offset(3 * s, 12 * s), Offset(21 * s, 12 * s), paint);

    final rightArc = Path()
      ..moveTo(12 * s, 3 * s)
      ..cubicTo(15 * s, 6.5 * s, 15 * s, 17.5 * s, 12 * s, 21 * s);
    canvas.drawPath(rightArc, paint);

    final leftArc = Path()
      ..moveTo(12 * s, 3 * s)
      ..cubicTo(9 * s, 6.5 * s, 9 * s, 17.5 * s, 12 * s, 21 * s);
    canvas.drawPath(leftArc, paint);
  }

  @override
  bool shouldRepaint(covariant GlobeIconPainter oldDelegate) =>
      oldDelegate.color != color;
}
