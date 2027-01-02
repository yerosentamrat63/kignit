import 'dart:async';

import 'package:flutter/material.dart';

import '../core/ear_training.dart';
import '../core/instrument.dart';
import '../core/pluck_synth.dart';
import '../l10n/app_strings.dart';
import '../services/tone_player.dart';
import '../theme/kignit_theme.dart';
import 'grain_overlay.dart';

/// Plays notes and tracks which one is sounding, so strings can move in time.
mixin EarPlayback<T extends StatefulWidget> on State<T>
    implements WidgetsBindingObserver {
  TonePlayer get tonePlayer;
  EarProgressStore get earStore;
  Instrument get instrument;

  int? livePitchClass;
  int pluckCount = 0;
  bool isPlaying = false;
  bool isMuted = false;

  final List<Timer> _timers = [];
  int _playId = 0;

  Future<void> playNotes(List<PluckedNote> written) async {
    final notes = earStore.voiced(written, instrument);
    final id = ++_playId;
    _cancelTimers();
    setState(() {
      isPlaying = true;
      livePitchClass = null;
    });
    var audible = false;
    try {
      audible = await tonePlayer.play(notes, instrument);
    } catch (e) {
      debugPrint('Playback failed: $e');
    }
    if (!mounted || id != _playId) return;
    setState(() => isMuted = !audible);
    for (final n in notes) {
      _after(n.startSeconds, () {
        livePitchClass = n.midi.round() % 12;
        pluckCount++;
      });
    }
    _after(notes.last.startSeconds + 0.9, () {
      livePitchClass = null;
      isPlaying = false;
    });
  }

  void _after(double seconds, VoidCallback change) {
    _timers.add(Timer(
      Duration(milliseconds: (seconds * 1000).round()),
      () {
        if (mounted) setState(change);
      },
    ));
  }

  void _cancelTimers() {
    for (final t in _timers) {
      t.cancel();
    }
    _timers.clear();
  }

  void stopNotes() {
    _playId++;
    _cancelTimers();
    livePitchClass = null;
    isPlaying = false;
    unawaited(tonePlayer.stop().catchError((Object _) {}));
  }

  @override
  void dispose() {
    stopNotes();
    super.dispose();
  }
}

/// Full-screen page with a back button, used by the ear-training screens.
class EarPage extends StatelessWidget {
  const EarPage({
    super.key,
    required this.title,
    required this.backLabel,
    required this.children,
    this.trailing,
    this.footer,
  });

  final String title;
  final String backLabel;
  final List<Widget> children;
  final Widget? trailing;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return Scaffold(
      backgroundColor: c.bg,
      body: Stack(
        children: [
          Positioned.fill(child: GrainOverlay(isDark: c.isDark)),
          SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 20, 6),
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: backLabel,
                        onPressed: () => Navigator.of(context).pop(),
                        icon: Icon(Icons.arrow_back_rounded, color: c.ink),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: KignitTheme.display(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: c.ink,
                          ),
                        ),
                      ),
                      ?trailing,
                    ],
                  ),
                ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    children: children,
                  ),
                ),
                if (footer != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
                    child: footer,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// How high the tones of [instrument] are played.
class TonePitchPicker extends StatelessWidget {
  const TonePitchPicker({
    super.key,
    required this.strings,
    required this.store,
    required this.instrument,
    required this.onChanged,
  });

  final AppStrings strings;
  final EarProgressStore store;
  final Instrument instrument;

  /// Called after a change, to play something at the new pitch.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Row(
        children: [
          Text(
            strings.earPitchLabel,
            style: KignitTheme.mono(fontSize: 12, color: c.mute),
          ),
          const SizedBox(width: 12),
          for (final p in TonePitch.choicesFor(instrument))
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 6),
                child: Semantics(
                  button: true,
                  selected: p == store.pitchOf(instrument),
                  child: Material(
                    color: p == store.pitchOf(instrument) ? c.acc : c.chip,
                    shape: StadiumBorder(
                      side: BorderSide(color: c.chipBorder),
                    ),
                    child: InkWell(
                      customBorder: const StadiumBorder(),
                      onTap: () {
                        store.setPitch(instrument, p);
                        onChanged();
                      },
                      child: Container(
                        height: 44,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            strings.earPitchName(p),
                            style: KignitTheme.display(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: p == store.pitchOf(instrument) ? c.onAcc : c.ink,
                            ),
                          ),
                        ),
                      ),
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

class EarButton extends StatelessWidget {
  const EarButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.primary = true,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;
    final fg = primary ? c.onAcc : c.ink;
    return SizedBox(
      height: 52,
      width: double.infinity,
      child: TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          backgroundColor: primary ? c.acc : Colors.transparent,
          foregroundColor: fg,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(26),
            side: primary
                ? BorderSide.none
                : BorderSide(color: c.acc, width: 1.5),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: fg),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: KignitTheme.display(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// All twelve notes, to choose which one a scale starts on.
class HomeTonePicker extends StatelessWidget {
  const HomeTonePicker({
    super.key,
    required this.strings,
    required this.store,
    required this.onChanged,
  });

  final AppStrings strings;
  final EarProgressStore store;

  /// Called after a change, to play something in the new key.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final c = context.kignit;

    Widget tone(int home) {
      final selected = home == store.home;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: Material(
            color: selected ? c.acc : c.chip,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: c.chipBorder),
            ),
            child: InkWell(
              key: ValueKey('home-tone-$home'),
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                store.setHome(home);
                onChanged();
              },
              child: Container(
                height: 44,
                alignment: Alignment.center,
                child: Text(
                  strings.pitchNames[home],
                  style: KignitTheme.display(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: selected ? c.onAcc : c.ink,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return ListenableBuilder(
      listenable: store,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            strings.earHomeLabel,
            style: KignitTheme.mono(fontSize: 12, color: c.mute),
          ),
          for (final row in const [0, 6]) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                for (var i = row; i < row + 6; i++) ...[
                  if (i > row) const SizedBox(width: 6),
                  tone(i),
                ],
              ],
            ),
          ],
        ],
      ),
    );
  }
}
