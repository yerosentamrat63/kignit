import 'package:flutter/services.dart';

import '../core/begena_plucks.dart';
import '../core/instrument.dart';
import '../core/pluck_synth.dart';

abstract class TonePlayer {
  /// Plays [notes] with the sound of [instrument], replacing anything already
  /// playing.
  /// Returns false when the phone's media volume is off.
  Future<bool> play(List<PluckedNote> notes, Instrument instrument);
  Future<void> stop();
}

class PlatformTonePlayer implements TonePlayer {
  static const _channel = MethodChannel('com.kignit.app/tone_player');

  BegenaPlucks? _begena;

  @override
  Future<bool> play(List<PluckedNote> notes, Instrument instrument) async {
    final pcm = renderPlucks(
      notes,
      begena: switch (instrument) {
        Instrument.kirar => null,
        Instrument.begena => _begena ??=
            BegenaPlucks.fromWav(await rootBundle.load(kBegenaPlucksAsset)),
      },
    );
    final audible = await _channel.invokeMethod<bool>('play', {
      'pcm': pcm.buffer.asUint8List(),
      'sampleRate': kSynthSampleRate,
    });
    return audible ?? true;
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
