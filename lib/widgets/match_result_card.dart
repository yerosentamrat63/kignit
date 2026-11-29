import 'package:flutter/material.dart';

import '../core/pitch.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

/// Compact match bar matching HistoryOpen.dc.html `.res` / `.res.top`.
class CompactMatchBar extends StatelessWidget {
  const CompactMatchBar({
    super.key,
    required this.match,
    required this.isTop,
    required this.strings,
  });

  final KignitMatch match;
  final bool isTop;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final pct = (match.score * 100).clamp(0, 100).round();
    final tonicName = strings.pitchNames[match.tonic];

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: isTop ? c.resTop : c.resBg,
          borderRadius: BorderRadius.circular(14),
          border: isTop ? Border.all(color: c.acc, width: 1) : null,
        ),
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          match.kignit.localizedName(strings.isAmharic),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: c.ink,
                            letterSpacing: strings.isAmharic ? -0.1 : -0.32,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${strings.tonicLabel} $tonicName'.toUpperCase(),
                          style: KignitTheme.mono(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            color: c.mute,
                            letterSpacing: strings.isAmharic ? 0.4 : 1.26,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    '$pct%',
                    style: KignitTheme.display(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: c.ink,
                      height: 1.0,
                      letterSpacing: strings.isAmharic ? -0.2 : -1.1,
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: 3,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (pct / 100.0).clamp(0.0, 1.0),
                child: Container(
                  color: isTop ? c.acc : c.bar,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Detailed match card on Detector results screen (combining HistoryOpen's
/// percentage bar + web app's description, Amharic subtitle, semitones & note pills).
class DetailedMatchCard extends StatelessWidget {
  const DetailedMatchCard({
    super.key,
    required this.match,
    required this.isTop,
    required this.strings,
  });

  final KignitMatch match;
  final bool isTop;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final pct = (match.score * 100).clamp(0, 100).round();
    final tonicName = strings.pitchNames[match.tonic];
    final intervals = scaleIntervals(match.kignit);
    final notes = scaleNotes(
      match.kignit,
      match.tonic,
      amharic: strings.isAmharic,
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        decoration: BoxDecoration(
          color: isTop ? c.resTop : c.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isTop ? c.acc : c.line,
            width: 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  match.kignit.localizedName(strings.isAmharic),
                                  style: KignitTheme.display(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w700,
                                    color: c.ink,
                                    letterSpacing:
                                        strings.isAmharic ? -0.1 : -0.4,
                                  ),
                                ),
                                if (!strings.isAmharic)
                                  Text(
                                    match.kignit.amharic,
                                    style: KignitTheme.mono(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: c.acc,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${strings.tonicLabel} $tonicName'.toUpperCase(),
                              style: KignitTheme.mono(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w500,
                                color: c.mute,
                                letterSpacing: strings.isAmharic ? 0.4 : 1.3,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$pct%',
                            style: KignitTheme.display(
                              fontSize: 30,
                              fontWeight: FontWeight.w800,
                              color: c.ink,
                              height: 1.0,
                              letterSpacing: -1.1,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            strings.matchWord.toUpperCase(),
                            style: KignitTheme.mono(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w500,
                              color: c.mute,
                              letterSpacing: 1.1,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    match.kignit.localizedDescription(strings.isAmharic),
                    style: KignitTheme.mono(
                      fontSize: 12,
                      color: c.mute,
                      height: 1.55,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    '${strings.scaleWord} · ${intervals.join(' – ')} ${strings.semitonesWord}'
                        .toUpperCase(),
                    style: KignitTheme.mono(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: c.mute,
                      letterSpacing: strings.isAmharic ? 0.4 : 1.1,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < notes.length; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Expanded(
                          child: _ScaleNotePill(
                            label: notes[i],
                            isTonic: i == 0,
                            isOctave: i == notes.length - 1,
                            isAmharic: strings.isAmharic,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 3,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: (pct / 100.0).clamp(0.0, 1.0),
                child: Container(color: isTop ? c.acc : c.bar),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScaleNotePill extends StatelessWidget {
  const _ScaleNotePill({
    required this.label,
    required this.isTonic,
    required this.isOctave,
    required this.isAmharic,
  });

  final String label;
  final bool isTonic;
  final bool isOctave;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Container(
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: isTonic
            ? c.acc
            : isOctave
                ? Colors.transparent
                : c.chip,
        borderRadius: BorderRadius.circular(10),
        border: isOctave
            ? Border.all(color: c.dash, width: 1)
            : null,
      ),
      child: Text(
        label,
        style: KignitTheme.display(
          fontSize: isAmharic ? 14 : 15,
          fontWeight: FontWeight.w700,
          color: isTonic
              ? c.onAcc
              : isOctave
                  ? c.mute
                  : c.ink,
        ),
      ),
    );
  }
}
