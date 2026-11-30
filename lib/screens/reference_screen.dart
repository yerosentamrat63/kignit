import 'package:flutter/material.dart';

import '../core/pitch.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';
import '../widgets/kignit_header.dart';

class ReferenceScreen extends StatefulWidget {
  const ReferenceScreen({
    super.key,
    required this.strings,
    required this.onOpenLanguage,
    this.globeKey,
    this.tonicKey,
    this.scaleCardKey,
  });

  final AppStrings strings;
  final VoidCallback onOpenLanguage;
  final Key? globeKey;
  final Key? tonicKey;
  final Key? scaleCardKey;

  @override
  State<ReferenceScreen> createState() => _ReferenceScreenState();
}

class _ReferenceScreenState extends State<ReferenceScreen> {
  int _tonic = 0;
  bool _pickerOpen = false;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final s = widget.strings;
    final notes = s.pitchNames;

    return ListView(
      padding: EdgeInsets.fromLTRB(
        20,
        MediaQuery.viewPaddingOf(context).top + 20,
        20,
        112 + MediaQuery.viewPaddingOf(context).bottom,
      ),
      children: [
        KignitHeader(
          eyebrow: s.refEyebrow,
          titleA: s.refTitleA,
          titleB: s.refTitleB,
          lead: s.refLead,
          isAmharic: s.isAmharic,
          onLanguageTap: widget.onOpenLanguage,
          langSemanticLabel: s.langLabel,
          globeKey: widget.globeKey,
        ),
        const SizedBox(height: 22),

        // Collapsible Tonic selector matching Reference.dc.html
        Material(
          key: widget.tonicKey,
          color: c.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(color: c.line, width: 1),
          ),
          child: InkWell(
            onTap: () => setState(() => _pickerOpen = !_pickerOpen),
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.tonicLabel.toUpperCase(),
                        style: KignitTheme.mono(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                          color: c.mute,
                          letterSpacing: s.isAmharic ? 0.5 : 1.47,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        notes[_tonic],
                        style: KignitTheme.display(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                          color: c.ink,
                          height: 1.0,
                          letterSpacing: s.isAmharic ? -0.3 : -1.5,
                        ),
                      ),
                    ],
                  ),
                  AnimatedRotation(
                    turns: _pickerOpen ? 0.5 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 26,
                      color: c.mute,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        if (_pickerOpen) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: c.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: c.line, width: 1),
            ),
            child: GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 6,
                crossAxisSpacing: 6,
                mainAxisSpacing: 6,
                mainAxisExtent: 48,
              ),
              itemCount: 12,
              itemBuilder: (context, idx) {
                final selected = idx == _tonic;
                return Material(
                  color: selected ? c.acc : c.chip,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(
                      color: selected ? c.acc : c.chipBorder,
                      width: 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() {
                      _tonic = idx;
                      _pickerOpen = false;
                    }),
                    child: Center(
                      child: Text(
                        notes[idx],
                        style: KignitTheme.display(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: selected ? c.onAcc : c.ink,
                          letterSpacing: -0.3,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],

        const SizedBox(height: 14),

        for (var i = 0; i < kignits.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          _KignitReferenceCard(
            key: i == 0 ? widget.scaleCardKey : null,
            template: kignits[i],
            tonic: _tonic,
            strings: s,
          ),
        ],

        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            s.refTip,
            style: KignitTheme.mono(
              fontSize: 11.5,
              color: c.mute,
              height: 1.6,
            ),
          ),
        ),
      ],
    );
  }
}

class _KignitReferenceCard extends StatelessWidget {
  const _KignitReferenceCard({
    super.key,
    required this.template,
    required this.tonic,
    required this.strings,
  });

  final KignitTemplate template;
  final int tonic;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final intervals = scaleIntervals(template);
    final degrees = scaleDegrees(template);
    final notes = scaleNotes(
      template,
      tonic,
      amharic: strings.isAmharic,
    );

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                template.localizedName(strings.isAmharic),
                style: KignitTheme.display(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: c.ink,
                  height: 1.15,
                  letterSpacing: strings.isAmharic ? -0.2 : -0.72,
                ),
              ),
              if (!strings.isAmharic)
                Text(
                  template.amharic,
                  style: KignitTheme.mono(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: c.acc,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            template.localizedDescription(strings.isAmharic),
            style: KignitTheme.mono(
              fontSize: strings.isAmharic ? 13 : 12.5,
              color: c.mute,
              height: 1.6,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${strings.scaleWord} · ${intervals.join(' – ')} ${strings.semitonesWord}'
                .toUpperCase(),
            style: KignitTheme.mono(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: c.mute,
              letterSpacing: strings.isAmharic ? 0.5 : 1.47,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              for (var i = 0; i < notes.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: i == 0
                          ? c.acc
                          : (i == notes.length - 1
                              ? Colors.transparent
                              : c.chip),
                      borderRadius: BorderRadius.circular(12),
                      border: i == notes.length - 1
                          ? Border.all(color: c.dash, width: 1)
                          : null,
                    ),
                    child: Text(
                      notes[i],
                      style: KignitTheme.display(
                        fontSize: strings.isAmharic ? 15 : 17,
                        fontWeight: FontWeight.w700,
                        color: i == 0
                            ? c.onAcc
                            : (i == notes.length - 1 ? c.mute : c.ink),
                        letterSpacing: -0.34,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          // 12-segment chromatic strip matching Reference.dc.html
          Row(
            children: [
              for (var k = 0; k < 12; k++) ...[
                if (k > 0) const SizedBox(width: 3),
                Expanded(
                  child: Container(
                    height: 8,
                    decoration: BoxDecoration(
                      color: k == 0
                          ? c.ink
                          : (degrees.contains(k) ? c.acc : c.seg),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
