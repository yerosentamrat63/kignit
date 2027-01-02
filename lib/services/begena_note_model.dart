import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../core/begena_note_decoder.dart';
import '../core/begena_string_extractor.dart';

/// Fine-tuned Basic Pitch (Spotify, Apache-2.0); trained in `ml/begena`.
const String kBegenaModelAsset = 'assets/models/begena_nmp.tflite';

/// Loads the note model, or returns null so callers use the signal-processing
/// extractor instead.
Future<BegenaNoteFinder?> loadBegenaNoteFinder({AssetBundle? bundle}) async {
  try {
    final data = await (bundle ?? rootBundle).load(kBegenaModelAsset);
    return begenaNoteFinder(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } catch (e) {
    debugPrint('Begena note model not available: $e');
    return null;
  }
}

/// A note finder that can be sent to an isolate: it captures only the bytes.
BegenaNoteFinder begenaNoteFinder(Uint8List modelBytes) =>
    (samples, onProgress) =>
        runBegenaNoteModel(modelBytes, samples, onProgress: onProgress);

/// Finds the notes in mono [samples] at [kModelSampleRate]. Blocks, so call it
/// from a background isolate.
List<BegenaNote> runBegenaNoteModel(
  Uint8List modelBytes,
  Float32List samples, {
  void Function(int pct)? onProgress,
}) {
  final options = InterpreterOptions()
    ..threads = math.min(4, math.max(1, Platform.numberOfProcessors ~/ 2));
  final interpreter = Interpreter.fromBuffer(modelBytes, options: options);
  try {
    interpreter.allocateTensors();
    final input = interpreter.getInputTensors().single;
    // The export names its outputs "...:0" contour, "...:1" note, "...:2" onset;
    // note and onset have the same shape, so only the names tell them apart.
    final outputs = interpreter.getOutputTensors();
    Tensor output(String suffix) {
      final t = outputs.singleWhere((t) => t.name.endsWith(suffix));
      if (t.numElements() != kModelWindowFrames * kModelPitches) {
        throw StateError('Unexpected begena model output ${t.name} ${t.shape}');
      }
      return t;
    }

    final note = output(':1');
    final onset = output(':2');
    final window = Float32List(kModelWindowSamples);
    final result = ModelOutputBuffer(samples.length);
    final count = modelWindowCount(samples.length);
    for (var i = 0; i < count; i++) {
      fillModelWindow(samples, i, window);
      input.asFloat32View().setAll(0, window);
      interpreter.invoke();
      result.addWindow(i, onset.asFloat32View(), note.asFloat32View());
      onProgress?.call(((i + 1) * 100) ~/ count);
    }
    return result.decode();
  } finally {
    interpreter.close();
    options.delete();
  }
}
