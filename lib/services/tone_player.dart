import 'package:flutter/services.dart';

import '../core/begena_sampler.dart';
import '../core/ear_training.dart';
import '../core/pluck_synth.dart';

abstract class TonePlayer {
  /// Starts playback, replacing anything already playing.
  /// Returns false when the phone's media volume is off.
  Future<bool> play(List<PluckedNote> notes, Instrument instrument);
  Future<void> stop();
}

class PlatformTonePlayer implements TonePlayer {
  static const _channel = MethodChannel('com.kignit.app/tone_player');

  Future<List<StringSample>>? _begena;

  Future<List<StringSample>> _loadBegena() => Future.wait([
        for (final file in begenaSampleFiles.entries)
          rootBundle
              .load(file.key)
              .then((wav) => StringSample.fromWav(file.value, wav)),
      ]);

  @override
  Future<bool> play(List<PluckedNote> notes, Instrument instrument) async {
    final pcm = switch (instrument) {
      Instrument.kirar => renderPlucks(notes),
      Instrument.begena =>
        renderSamples(notes, await (_begena ??= _loadBegena())),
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
