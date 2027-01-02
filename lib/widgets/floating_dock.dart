import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

enum KignitTab { detector, library, scales, tuner, history }

class FloatingDock extends StatelessWidget {
  const FloatingDock({
    super.key,
    required this.activeTab,
    required this.onSelect,
    required this.strings,
    this.showLibrary = true,
    this.dockKey,
  });

  final KignitTab activeTab;
  final ValueChanged<KignitTab> onSelect;
  final AppStrings strings;

  /// The hymn library is for begena only.
  final bool showLibrary;
  final Key? dockKey;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    final items = [
      (KignitTab.detector, strings.navDetector),
      if (showLibrary) (KignitTab.library, strings.navLibrary),
      (KignitTab.scales, strings.navScales),
      (KignitTab.tuner, strings.navTuner),
      (KignitTab.history, strings.navHistory),
    ];

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
      child: Container(
        key: dockKey,
        height: 68,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: c.dockBg,
          borderRadius: BorderRadius.circular(34),
          border: Border.all(color: c.dockLine, width: 1),
          boxShadow: [
            BoxShadow(
              color: c.shadow,
              blurRadius: 24,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: Row(
          children: items.map((item) {
            final tab = item.$1;
            final label = item.$2;
            final isActive = tab == activeTab;

            return Expanded(
              child: Semantics(
                label: label,
                button: true,
                selected: isActive,
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => onSelect(tab),
                  behavior: HitTestBehavior.opaque,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    height: 54,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: isActive ? c.dockActive : Colors.transparent,
                      borderRadius: BorderRadius.circular(26),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        CustomPaint(
                          size: const Size.square(20),
                          painter: _DockIconPainter(
                            tab: tab,
                            color: isActive
                                ? const Color(0xFF11120D)
                                : c.dockInactive,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 10.5,
                            fontWeight:
                                isActive ? FontWeight.w700 : FontWeight.w500,
                            color: isActive
                                ? const Color(0xFF11120D)
                                : c.dockInactive,
                            height: 1.05,
                            letterSpacing: strings.isAmharic ? -0.1 : -0.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _DockIconPainter extends CustomPainter {
  _DockIconPainter({required this.tab, required this.color});

  final KignitTab tab;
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

    switch (tab) {
      case KignitTab.detector:
        final stem = Path()
          ..moveTo(9 * s, 18 * s)
          ..lineTo(9 * s, 5 * s)
          ..lineTo(20 * s, 3 * s)
          ..lineTo(20 * s, 16 * s);
        canvas.drawPath(stem, paint);
        canvas.drawCircle(Offset(6 * s, 18 * s), 3 * s, paint);
        canvas.drawCircle(Offset(17 * s, 16 * s), 3 * s, paint);
        break;
      case KignitTab.library:
        final book = Path()
          ..moveTo(4 * s, 19.5 * s)
          ..lineTo(4 * s, 4.5 * s)
          ..arcToPoint(
            Offset(6.5 * s, 2 * s),
            radius: Radius.circular(2.5 * s),
          )
          ..lineTo(19.5 * s, 2 * s)
          ..lineTo(19.5 * s, 22 * s)
          ..lineTo(6.5 * s, 22 * s)
          ..arcToPoint(
            Offset(6.5 * s, 17 * s),
            radius: Radius.circular(2.5 * s),
          )
          ..lineTo(19.5 * s, 17 * s);
        canvas.drawPath(book, paint);
        break;
      case KignitTab.scales:
        final steps = Path()
          ..moveTo(3 * s, 20 * s)
          ..lineTo(7 * s, 20 * s)
          ..lineTo(7 * s, 16 * s)
          ..lineTo(11 * s, 16 * s)
          ..lineTo(11 * s, 12 * s)
          ..lineTo(15 * s, 12 * s)
          ..lineTo(15 * s, 8 * s)
          ..lineTo(19 * s, 8 * s)
          ..lineTo(19 * s, 4 * s);
        canvas.drawPath(steps, paint);
        break;
      case KignitTab.tuner:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9 * s, paint);
        canvas.drawCircle(Offset(12 * s, 12 * s), 2.5 * s, paint);
        break;
      case KignitTab.history:
        canvas.drawCircle(Offset(12 * s, 12 * s), 9 * s, paint);
        final hands = Path()
          ..moveTo(12 * s, 7 * s)
          ..lineTo(12 * s, 12 * s)
          ..lineTo(15 * s, 14 * s);
        canvas.drawPath(hands, paint);
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _DockIconPainter oldDelegate) =>
      oldDelegate.tab != tab || oldDelegate.color != color;
}
