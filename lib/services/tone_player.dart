import 'package:flutter/services.dart';

import '../core/pluck_synth.dart';

abstract class TonePlayer {
  /// Starts playback, replacing anything already playing.
  /// Returns false when the phone's media volume is off.
  Future<bool> play(List<PluckedNote> notes);
  Future<void> stop();
}

class PlatformTonePlayer implements TonePlayer {
  static const _channel = MethodChannel('com.kignit.app/tone_player');

  @override
  Future<bool> play(List<PluckedNote> notes) async {
    final pcm = renderPlucks(notes);
    final audible = await _channel.invokeMethod<bool>('play', {
      'pcm': pcm.buffer.asUint8List(),
      'sampleRate': kSynthSampleRate,
    });
    return audible ?? true;
  }

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');
}
