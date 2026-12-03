import 'package:flutter/services.dart';

class AudioPreviewState {
  const AudioPreviewState({
    required this.playing,
    required this.preparing,
    required this.positionMs,
    required this.durationMs,
    this.error,
  });

  final bool playing;
  final bool preparing;
  final int positionMs;
  final int durationMs;
  final String? error;

  factory AudioPreviewState.fromMap(Map<String, dynamic>? map) {
    if (map == null) {
      return const AudioPreviewState(
        playing: false,
        preparing: false,
        positionMs: 0,
        durationMs: 0,
      );
    }
    return AudioPreviewState(
      playing: map['playing'] == true,
      preparing: map['preparing'] == true,
      positionMs: (map['positionMs'] as num?)?.toInt() ?? 0,
      durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
      error: map['error'] as String?,
    );
  }
}

/// Lightweight Android MediaPlayer bridge over the shared audio MethodChannel.
class AudioPreviewService {
  static const MethodChannel _channel = MethodChannel(
    'com.kignit.app/audio_decoder',
  );

  Future<AudioPreviewState> start(String urlOrPath, {int positionMs = 0}) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'startAudioPreview',
      {
        'url': urlOrPath,
        'positionMs': positionMs,
      },
    );
    return AudioPreviewState.fromMap(map);
  }

  Future<AudioPreviewState> pause() async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'pauseAudioPreview',
    );
    return AudioPreviewState.fromMap(map);
  }

  Future<AudioPreviewState> seek(int positionMs) async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'seekAudioPreview',
      {'positionMs': positionMs},
    );
    return AudioPreviewState.fromMap(map);
  }

  Future<AudioPreviewState> state() async {
    final map = await _channel.invokeMapMethod<String, dynamic>(
      'getAudioPreviewState',
    );
    return AudioPreviewState.fromMap(map);
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<dynamic>('stopAudioPreview');
    } catch (_) {}
  }
}
