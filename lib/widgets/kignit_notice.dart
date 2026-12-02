import 'package:flutter/material.dart';

import '../theme/kignit_theme.dart';

enum KignitNoticeTone { tip, warning, good }

/// Calm, scannable callout banner with a subtle left accent bar and icon badge.
class KignitNoticeBanner extends StatelessWidget {
  const KignitNoticeBanner({
    super.key,
    required this.icon,
    required this.title,
    this.body,
    this.tone = KignitNoticeTone.tip,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? body;
  final KignitNoticeTone tone;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final Color bg;
    final Color border;
    final Color accent;
    final Color titleColor;
    final Color bodyColor;

    switch (tone) {
      case KignitNoticeTone.warning:
        bg = c.dangerBg;
        border = c.dangerBorder;
        accent = c.dangerFg;
        titleColor = c.dangerFg;
        bodyColor = c.dangerFg.withValues(alpha: 0.88);
        break;
      case KignitNoticeTone.good:
        bg = c.sage.withValues(alpha: c.isDark ? 0.16 : 0.10);
        border = c.sage.withValues(alpha: 0.35);
        accent = c.sage;
        titleColor = c.sage;
        bodyColor = c.mute;
        break;
      case KignitNoticeTone.tip:
        bg = c.card2;
        border = c.line;
        accent = c.acc;
        titleColor = c.ink;
        bodyColor = c.mute;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 1),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 3,
              decoration: BoxDecoration(
                color: accent,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 11),
            Align(
              alignment: Alignment.topCenter,
              child: Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 15, color: accent),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: KignitTheme.display(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                      height: 1.25,
                      letterSpacing: -0.15,
                    ),
                  ),
                  if (body != null && body!.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      body!,
                      style: KignitTheme.mono(
                        fontSize: 11.5,
                        color: bodyColor,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: 8),
              Center(child: trailing!),
            ],
          ],
        ),
      ),
    );
  }
}

/// Compact 1-line tip pill that expands smoothly on tap, keeping screens uncluttered.
class CollapsibleTipBanner extends StatefulWidget {
  const CollapsibleTipBanner({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.initiallyExpanded = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool initiallyExpanded;

  @override
  State<CollapsibleTipBanner> createState() => _CollapsibleTipBannerState();
}

class _CollapsibleTipBannerState extends State<CollapsibleTipBanner> {
  late bool _expanded = widget.initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;

    return Material(
      color: c.card2,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: c.line, width: 1),
      ),
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 3,
                height: 28,
                decoration: BoxDecoration(
                  color: c.acc,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 11),
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: c.acc.withValues(alpha: 0.13),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(widget.icon, size: 15, color: c.acc),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 28,
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              widget.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: KignitTheme.display(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: c.ink,
                                letterSpacing: -0.15,
                              ),
                            ),
                          ),
                          AnimatedRotation(
                            turns: _expanded ? 0.5 : 0.0,
                            duration: const Duration(milliseconds: 180),
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 18,
                              color: c.mute,
                            ),
                          ),
                        ],
                      ),
                    ),
                    AnimatedCrossFade(
                      duration: const Duration(milliseconds: 180),
                      crossFadeState: _expanded
                          ? CrossFadeState.showSecond
                          : CrossFadeState.showFirst,
                      firstChild: const SizedBox.shrink(),
                      secondChild: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 2),
                        child: Text(
                          widget.body,
                          style: KignitTheme.mono(
                            fontSize: 11.5,
                            color: c.mute,
                            height: 1.5,
                          ),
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
    );
  }
}

/// Visual tone-count progress banner shown inside Pitch Distribution.
class ToneConfidenceBanner extends StatelessWidget {
  const ToneConfidenceBanner({
    super.key,
    required this.totalNotes,
    required this.title,
    required this.subtitle,
  });

  final int totalNotes;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final isStrong = totalNotes >= 600;
    final accent = isStrong ? c.sage : c.acc;
    final bg = isStrong ? c.sage.withValues(alpha: c.isDark ? 0.16 : 0.10) : c.card2;
    final border = isStrong ? c.sage.withValues(alpha: 0.35) : c.line;
    final ratio = (totalNotes / 900.0).clamp(0.05, 1.0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isStrong ? Icons.verified_rounded : Icons.graphic_eq_rounded,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  title,
                  style: KignitTheme.display(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isStrong ? c.sage : c.ink,
                    letterSpacing: -0.1,
                  ),
                ),
              ),
            ],
          ),
          if (!isStrong) ...[
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: ratio,
                minHeight: 4,
                backgroundColor: c.track,
                valueColor: AlwaysStoppedAnimation<Color>(c.acc),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              style: KignitTheme.mono(
                fontSize: 11,
                color: c.mute,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
