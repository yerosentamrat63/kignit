import 'package:flutter/material.dart';

import '../core/begena_library.dart';
import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

class KignitTag extends StatelessWidget {
  const KignitTag({
    super.key,
    required this.kignitId,
    required this.isAmharic,
  });

  final String kignitId;
  final bool isAmharic;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final meta = kignitMetaOf(kignitId);
    final (Color bg, Color fg, Color border) = switch (meta.toneStyle) {
      1 => (
          c.sage.withValues(alpha: c.isDark ? 0.22 : 0.14),
          c.sage,
          c.sage.withValues(alpha: 0.28),
        ),
      2 => (
          c.acc.withValues(alpha: c.isDark ? 0.20 : 0.14),
          c.acc,
          c.acc.withValues(alpha: 0.26),
        ),
      _ => (c.chip, c.mute, c.chipBorder),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: border, width: 1),
      ),
      child: Text(
        meta.label(isAmharic),
        style: KignitTheme.mono(
          fontSize: 10.5,
          fontWeight: FontWeight.w500,
          color: fg,
          letterSpacing: isAmharic ? 0.1 : 0.4,
        ),
      ),
    );
  }
}

class DifficultyDots extends StatelessWidget {
  const DifficultyDots({super.key, required this.level});

  final int level;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(3, (i) {
        final on = i < level;
        return Padding(
          padding: EdgeInsets.only(right: i < 2 ? 2.5 : 0),
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              color: on ? c.acc : c.track,
              shape: BoxShape.circle,
            ),
          ),
        );
      }),
    );
  }
}

class KignitCircleBtn extends StatelessWidget {
  const KignitCircleBtn({
    super.key,
    required this.icon,
    required this.onTap,
    this.semanticLabel,
    this.active = false,
    this.badgeCount = 0,
    this.btnKey,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? semanticLabel;
  final bool active;
  final int badgeCount;
  final Key? btnKey;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      label: semanticLabel,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Material(
            key: btnKey,
            color: active ? c.acc : c.card,
            shape: CircleBorder(
              side: BorderSide(
                color: active ? c.acc : c.line,
                width: 1,
              ),
            ),
            child: InkWell(
              onTap: onTap,
              customBorder: const CircleBorder(),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(
                  icon,
                  size: 19,
                  color: active ? c.onAcc : c.ink,
                ),
              ),
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              top: -2,
              right: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: c.sage,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: c.bg, width: 1.5),
                ),
                child: Text(
                  '$badgeCount',
                  style: KignitTheme.mono(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

Future<String?> showNewSetlistDialog(
  BuildContext context,
  AppStrings strings,
) async {
  final c = context.kignit;
  final controller = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        strings.newSetlistPrompt,
        style: KignitTheme.display(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: c.ink,
        ),
      ),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        style: KignitTheme.display(fontSize: 15, color: c.ink),
        decoration: InputDecoration(
          hintText: strings.newSetlistHint,
          hintStyle: KignitTheme.display(fontSize: 14, color: c.dim),
          filled: true,
          fillColor: c.card2,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.line),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.line),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(color: c.acc, width: 1.5),
          ),
        ),
        onSubmitted: (val) {
          if (val.trim().isNotEmpty) Navigator.of(ctx).pop(val.trim());
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(
            strings.cancelBtn,
            style: KignitTheme.display(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: c.mute,
            ),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: c.acc,
            foregroundColor: c.onAcc,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          ),
          onPressed: () {
            final t = controller.text.trim();
            if (t.isNotEmpty) Navigator.of(ctx).pop(t);
          },
          child: Text(
            strings.createBtn,
            style: KignitTheme.display(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: c.onAcc,
            ),
          ),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}
