import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'wav_file.dart';

/// Runs heavy audio work off the UI thread. Tests override it.
class Worker {
  const Worker();

  Future<T> run<T>(T Function() task) => Isolate.run(task);
}

final workerProvider = Provider<Worker>((ref) => const Worker());

// Top level, so that the closures sent to an isolate capture only arguments.
Future<TrackAudio> analyzeInWorker(Worker worker, String path) =>
    worker.run(() => analyzeWav(path));

Future<void> renderInWorker(
  Worker worker,
  String input,
  String output, {
  double speed = 1,
  double semitones = 0,
}) => worker.run(
  () => renderWav(input, output, speed: speed, semitones: semitones),
);

Future<void> loopInWorker(
  Worker worker,
  String input,
  String output,
  int start,
  int end,
) => worker.run(() => renderLoopWav(input, output, start, end));

/// Turns an mp3, m4a, wav or flac file into a 16-bit WAV file.
typedef Decoder = Future<void> Function(String source, String target);

const _channel = MethodChannel('app.musictempo/decoder');

final decoderProvider = Provider<Decoder>(
  (ref) =>
      (source, target) => _channel.invokeMethod<void>('decode', {
        'source': source,
        'target': target,
      }),
);

/// Waveform buckets, lowest and highest.
typedef Peaks = ({Float32List min, Float32List max});
