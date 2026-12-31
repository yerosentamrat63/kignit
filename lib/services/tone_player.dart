import 'package:flutter/services.dart';

import '../core/kirar_sampler.dart';
import '../core/pluck_synth.dart';

abstract class TonePlayer {
  /// Starts playback, replacing anything already playing.
  /// Returns false when the phone's media volume is off.
  Future<bool> play(List<PluckedNote> notes);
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

  List<KirarSample>? _samples;

  @override
  Future<bool> play(List<PluckedNote> notes) async {
    final pcm = renderKirar(notes, _samples ??= await loadKirarSamples());
    final audible = await _channel.invokeMethod<bool>('play', {
      'pcm': pcm.buffer.asUint8List(),
      'sampleRate': kSynthSampleRate,
    });
    return audible ?? true;
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
