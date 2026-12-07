import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:record/record.dart';

import '../core/audio_analyzer.dart';

class AudioFrame {
  const AudioFrame({
    required this.samples,
    required this.sampleRate,
    required this.rmsLevel,
  });

  final Float64List samples;
  final int sampleRate;
  final double rmsLevel;
}

class DecodedAudioFile {
  const DecodedAudioFile({
    required this.fileName,
    required this.samples,
    required this.sampleRate,
    required this.durationSeconds,
    this.sourcePath,
  });

  final String fileName;
  final Float32List samples;
  final int sampleRate;
  final double durationSeconds;
  final String? sourcePath;
}

abstract class AudioInputService {
  Future<void> startMicStream(void Function(AudioFrame frame) onFrame);
  Future<void> stopMicStream();
  Future<DecodedAudioFile?> pickAndDecodeAudioFile();
  Future<DecodedAudioFile> decodeAudioFile(
    String path, {
    String? displayName,
    int? startMs,
    int? endMs,
  });
  void dispose();
}

class PlatformAudioInputService implements AudioInputService {
  static const MethodChannel _decoderChannel = MethodChannel(
    'com.kignit.app/audio_decoder',
  );

  static const int _sampleRate = 44100;
  static const int _windowSamples = 2048;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _streamSub;

  @override
  Future<void> startMicStream(void Function(AudioFrame frame) onFrame) async {
    await stopMicStream();

    final recorder = AudioRecorder();
    _recorder = recorder;

    final hasPerm = await recorder.hasPermission();
    if (!hasPerm) {
      await recorder.dispose();
      _recorder = null;
      throw Exception('Microphone permission denied');
    }

    final stream = await recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: _sampleRate,
        numChannels: 1,
        echoCancel: false,
        noiseSuppress: false,
        autoGain: false,
        // Never request audio focus or pause on focus loss so background
        // mezmur playback (YouTube Music, Samsung Music, etc.) keeps playing
        // uninterrupted while Kignit listens via the microphone.
        audioInterruption: AudioInterruptionMode.none,
        audioRouteChange: AudioRouteChangeMode.follow,
        androidConfig: AndroidRecordConfig(
          audioSource: AndroidAudioSource.mic,
          manageBluetooth: false,
        ),
      ),
    );

    final ring = Float64List(_windowSamples);
    var writeIdx = 0;
    var filled = 0;
    var samplesSinceEmit = 0;
    const emitStride = 1024;
    var leftoverByte = -1;

    void push(double sample) {
      ring[writeIdx] = sample;
      writeIdx = (writeIdx + 1) % _windowSamples;
      if (filled < _windowSamples) filled++;
      samplesSinceEmit++;
    }

    void maybeEmit() {
      if (filled < _windowSamples || samplesSinceEmit < emitStride) return;
      samplesSinceEmit = 0;
      final ordered = Float64List(_windowSamples);
      final tailLen = _windowSamples - writeIdx;
      ordered.setRange(0, tailLen, ring, writeIdx);
      if (writeIdx > 0) {
        ordered.setRange(tailLen, _windowSamples, ring, 0);
      }
      var sumSq = 0.0;
      for (var i = 0; i < ordered.length; i++) {
        sumSq += ordered[i] * ordered[i];
      }
      onFrame(
        AudioFrame(
          samples: ordered,
          sampleRate: _sampleRate,
          rmsLevel: math.sqrt(sumSq / ordered.length),
        ),
      );
    }

    _streamSub = stream.listen(
      (Uint8List chunk) {
        if (chunk.isEmpty) return;

        var offset = 0;
        if (leftoverByte != -1) {
          final lo = leftoverByte;
          final hi = chunk[0];
          leftoverByte = -1;
          offset = 1;
          push(_pcm16ToFloat(lo, hi));
          maybeEmit();
        }

        while (offset + 1 < chunk.length) {
          push(_pcm16ToFloat(chunk[offset], chunk[offset + 1]));
          offset += 2;
          maybeEmit();
        }

        if (offset < chunk.length) {
          leftoverByte = chunk[offset];
        }
      },
    );
  }

  static double _pcm16ToFloat(int lo, int hi) {
    var val = (hi << 8) | (lo & 0xFF);
    if (val >= 0x8000) val -= 0x10000;
    return val / 32768.0;
  }

  @override
  Future<void> stopMicStream() async {
    await _streamSub?.cancel();
    _streamSub = null;
    if (_recorder != null) {
      try {
        await _recorder!.stop();
      } catch (_) {}
      try {
        await _recorder!.dispose();
      } catch (_) {}
      _recorder = null;
    }
  }

  @override
  Future<DecodedAudioFile?> pickAndDecodeAudioFile() async {
    final files = await FilePicker.pickFiles(type: FileType.audio);
    if (files.isEmpty) return null;
    final picked = files.first;
    final path = picked.path;
    if (path == null || path.isEmpty) {
      throw Exception('Could not access selected audio file');
    }
    return decodeAudioFile(path, displayName: picked.name);
  }

  @override
  Future<DecodedAudioFile> decodeAudioFile(
    String path, {
    String? displayName,
    int? startMs,
    int? endMs,
  }) async {
    final args = <String, dynamic>{
      'path': path,
      'targetSampleRate': analysisSampleRate,
      'startMs': ?startMs,
      'endMs': ?endMs,
    };
    final result = await _decoderChannel.invokeMapMethod<String, dynamic>(
      'decodeAudioFile',
      args,
    );
    if (result == null) {
      throw Exception('Audio decoding returned no data');
    }

    final pcmBytes = result['pcm16'] as Uint8List;
    final sampleRate = (result['sampleRate'] as num).toInt();
    final duration = (result['duration'] as num).toDouble();

    final sampleCount = pcmBytes.length ~/ 2;
    final byteData = ByteData.sublistView(pcmBytes);
    final samples = Float32List(sampleCount);
    for (var i = 0; i < sampleCount; i++) {
      samples[i] = byteData.getInt16(i * 2, Endian.little) / 32768.0;
    }

    final fallbackName = path.split(RegExp(r'[/\\]')).last;
    return DecodedAudioFile(
      fileName: displayName ?? fallbackName,
      samples: samples,
      sampleRate: sampleRate,
      durationSeconds: duration,
      sourcePath: path,
    );
  }

  @override
  void dispose() {
    unawaited(stopMicStream());
  }
}
