import 'package:flutter/material.dart';

import '../core/instrument.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

/// Kirar / Begena choice shown in the header of the main screens.
class InstrumentSwitch extends StatelessWidget {
  const InstrumentSwitch({
    super.key,
    required this.value,
    required this.onChanged,
    required this.strings,
  });

  final Instrument value;
  final ValueChanged<Instrument> onChanged;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Container(
      height: 44,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: c.card,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: c.line, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final i in Instrument.values)
            Semantics(
              button: true,
              inMutuallyExclusiveGroup: true,
              selected: i == value,
              label: strings.instrumentName(i),
              excludeSemantics: true,
              child: GestureDetector(
                key: Key('instrument-${i.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: i == value ? c.acc : Colors.transparent,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Text(
                    strings.instrumentName(i),
                    style: KignitTheme.display(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: i == value ? c.onAcc : c.mute,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
