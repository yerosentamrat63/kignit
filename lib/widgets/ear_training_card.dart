import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

/// Entry point to the ear-training lessons.
class EarTrainingCard extends StatelessWidget {
  const EarTrainingCard({super.key, required this.strings, required this.onTap});

  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Material(
      color: c.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: c.line),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: c.markBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.hearing_rounded, color: c.markFg, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      strings.earTitle,
                      style: KignitTheme.display(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w700,
                        color: c.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      strings.earCardBody,
                      style: KignitTheme.mono(
                        fontSize: 11.5,
                        color: c.mute,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: c.mute),
            ],
          ),
        ),
      ),
    );
  }
}
