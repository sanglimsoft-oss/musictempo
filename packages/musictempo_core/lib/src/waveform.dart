import 'dart:math' as math;
import 'dart:typed_data';

import 'checks.dart';

/// Minimum and maximum of consecutive buckets of audio, for drawing.
class WaveformLevel {
  WaveformLevel._(this.framesPerBucket, this.min, this.max);

  /// Frames covered by one bucket; the last one may cover fewer.
  final int framesPerBucket;

  /// Lowest sample of each bucket, over all channels.
  final Float32List min;

  /// Highest sample of each bucket, over all channels.
  final Float32List max;

  /// Number of buckets.
  int get length => min.length;
}

/// Summarizes [samples] into buckets of [framesPerBucket] frames.
WaveformLevel summarizeWaveform(
  Float32List samples, {
  required int framesPerBucket,
  int channels = 1,
}) {
  final frames = frameCount(samples, channels);
  if (framesPerBucket < 1) {
    throw ArgumentError.value(framesPerBucket, 'framesPerBucket');
  }
  final count = (frames + framesPerBucket - 1) ~/ framesPerBucket;
  final lows = Float32List(count);
  final highs = Float32List(count);
  for (var b = 0; b < count; b++) {
    final from = b * framesPerBucket * channels;
    final to = math.min(samples.length, from + framesPerBucket * channels);
    var low = samples[from];
    var high = low;
    for (var i = from + 1; i < to; i++) {
      low = math.min(low, samples[i]);
      high = math.max(high, samples[i]);
    }
    lows[b] = low;
    highs[b] = high;
  }
  return WaveformLevel._(framesPerBucket, lows, highs);
}

/// Waveform summaries at successively coarser zoom levels.
class WaveformPyramid {
  WaveformPyramid._(this.levels);

  /// Builds levels until one has at most [factor] buckets.
  factory WaveformPyramid.build(
    Float32List samples, {
    int channels = 1,
    int framesPerBucket = 256,
    int factor = 4,
  }) {
    if (factor < 2) throw ArgumentError.value(factor, 'factor');
    final levels = [
      summarizeWaveform(
        samples,
        framesPerBucket: framesPerBucket,
        channels: channels,
      ),
    ];
    while (levels.last.length > factor) {
      levels.add(_merge(levels.last, factor));
    }
    return WaveformPyramid._(List.unmodifiable(levels));
  }

  /// Levels from finest to coarsest.
  final List<WaveformLevel> levels;

  /// The coarsest level still at least as fine as [framesPerPixel].
  WaveformLevel levelFor(double framesPerPixel) => levels.lastWhere(
        (l) => l.framesPerBucket <= framesPerPixel,
        orElse: () => levels.first,
      );

  static WaveformLevel _merge(WaveformLevel fine, int factor) {
    final count = (fine.length + factor - 1) ~/ factor;
    final lows = Float32List(count);
    final highs = Float32List(count);
    for (var b = 0; b < count; b++) {
      var low = fine.min[b * factor];
      var high = fine.max[b * factor];
      final to = math.min(fine.length, (b + 1) * factor);
      for (var i = b * factor + 1; i < to; i++) {
        low = math.min(low, fine.min[i]);
        high = math.max(high, fine.max[i]);
      }
      lows[b] = low;
      highs[b] = high;
    }
    return WaveformLevel._(fine.framesPerBucket * factor, lows, highs);
  }
}
