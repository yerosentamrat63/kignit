import 'package:flutter/services.dart';

import '../core/begena_plucks.dart';
import '../core/instrument.dart';
import '../core/kirar_sampler.dart';
import '../core/pluck_synth.dart';

abstract class TonePlayer {
  /// Plays [notes] with the sound of [instrument], replacing anything already
  /// playing.
  /// Returns false when the phone's media volume is off.
  Future<bool> play(List<PluckedNote> notes, Instrument instrument);
  Future<void> stop();
}

Future<List<KirarSample>> loadKirarSamples() async => [
      for (final e in kirarSampleFiles.entries)
        KirarSample(
          e.key,
          e.value,
          wavSamples(await rootBundle.load('assets/audio/kirar/${e.key}.wav')),
        ),
    ];

class PlatformTonePlayer implements TonePlayer {
  static const _channel = MethodChannel('com.kignit.app/tone_player');

  List<KirarSample>? _kirar;
  BegenaPlucks? _begena;

  /// Kirar plays the recorded kirar strings, Begena the recorded begena plucks.
  @override
  Future<bool> play(List<PluckedNote> notes, Instrument instrument) async {
    final pcm = switch (instrument) {
      Instrument.kirar =>
        renderKirar(notes, _kirar ??= await loadKirarSamples()),
      Instrument.begena => renderPlucks(
          notes,
          begena: _begena ??=
              BegenaPlucks.fromWav(await rootBundle.load(kBegenaPlucksAsset)),
        ),
    };
    final audible = await _channel.invokeMethod<bool>('play', {
      'pcm': pcm.buffer.asUint8List(),
      'sampleRate': kSynthSampleRate,
    });
    return audible ?? true;
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
