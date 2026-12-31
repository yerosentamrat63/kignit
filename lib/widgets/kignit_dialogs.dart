import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../theme/kignit_theme.dart';

/// Asks before deleting something for good. Returns true only on "Delete".
Future<bool> confirmDelete(
  BuildContext context, {
  required AppStrings strings,
  required String title,
  required String body,
}) async {
  final c = context.kignit;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        title,
        style: KignitTheme.display(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: c.ink,
        ),
      ),
      content: Text(
        body,
        style: KignitTheme.display(fontSize: 14, color: c.mute, height: 1.45),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(strings.cancelBtn),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(strings.deleteBtn, style: TextStyle(color: c.dangerFg)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Asks for a song's name. Returns null when cancelled or left empty.
Future<String?> askSongName(
  BuildContext context, {
  required AppStrings strings,
  required String initial,
}) async {
  final name = await showDialog<String>(
    context: context,
    builder: (_) => _SongNameDialog(strings: strings, initial: initial),
  );
  final trimmed = name?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

class _SongNameDialog extends StatefulWidget {
  const _SongNameDialog({required this.strings, required this.initial});

  final AppStrings strings;
  final String initial;

  @override
  State<_SongNameDialog> createState() => _SongNameDialogState();
}

class _SongNameDialogState extends State<_SongNameDialog> {
  late final TextEditingController _name =
      TextEditingController(text: widget.initial)
        ..selection = TextSelection(
          baseOffset: 0,
          extentOffset: widget.initial.length,
        );

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return AlertDialog(
      backgroundColor: c.card,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Text(
        widget.strings.songNameTitle,
        style: KignitTheme.display(
          fontSize: 19,
          fontWeight: FontWeight.w700,
          color: c.ink,
        ),
      ),
      content: TextField(
        controller: _name,
        autofocus: true,
        maxLength: 80,
        textInputAction: TextInputAction.done,
        onSubmitted: (v) => Navigator.of(context).pop(v),
        style: KignitTheme.display(fontSize: 16, color: c.ink),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(widget.strings.cancelBtn),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_name.text),
          child: Text(widget.strings.saveNameBtn),
        ),
      ],
    );
  }
}
