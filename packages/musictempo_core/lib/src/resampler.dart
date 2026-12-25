import 'dart:math' as math;
import 'dart:typed_data';

import 'checks.dart';
import 'frame_buffer.dart';

const int _zeroCrossings = 16;
const double _minRatio = 0.125;
const double _maxRatio = 8;

/// Streaming windowed-sinc resampler.
///
/// [ratio] is the number of input frames consumed per output frame: 2 gives
/// half as many frames (an octave up when played at the same sample rate).
class Resampler {
  /// Creates a resampler for [channels]-channel audio.
  Resampler({required double ratio, this.channels = 1})
      : _ratio = checkRange(ratio, _minRatio, _maxRatio, 'ratio'),
        _input = FrameBuffer(channels) {
    if (channels < 1) throw ArgumentError.value(channels, 'channels');
  }

  /// Number of interleaved channels.
  final int channels;
  final FrameBuffer _input;
  double _ratio;
  double _position = 0;

  /// Input frames per output frame. May be changed between calls.
  double get ratio => _ratio;
  set ratio(double value) =>
      _ratio = checkRange(value, _minRatio, _maxRatio, 'ratio');

  // Below the output Nyquist when downsampling, to avoid aliasing.
  double get _cutoff => math.min(1, 1 / _ratio);

  /// Adds input and returns the output that is ready, possibly empty.
  Float32List add(Float32List samples) {
    frameCount(samples, channels);
    _input.add(samples);
    final reach = (_zeroCrossings / _cutoff).ceil();
    final out = <double>[];
    while (_position.floor() + reach < _input.end) {
      _emit(out);
    }
    return Float32List.fromList(out);
  }

  /// Returns the remaining output and resets for a new stream.
  Float32List flush() {
    final out = <double>[];
    while (_position + _ratio / 2 <= _input.end) {
      _emit(out);
    }
    reset();
    return Float32List.fromList(out);
  }

  /// Discards buffered audio.
  void reset() {
    _input.clear();
    _position = 0;
  }

  void _emit(List<double> out) {
    final cutoff = _cutoff;
    final halfWidth = _zeroCrossings / cutoff;
    final first = math.max(0, (_position - halfWidth).ceil());
    final last = math.min(_input.end - 1, (_position + halfWidth).floor());
    final sums = Float64List(channels);
    var total = 0.0;
    for (var n = first; n <= last; n++) {
      final x = n - _position;
      final t = math.pi * cutoff * x;
      final sinc = t == 0 ? 1.0 : math.sin(t) / t;
      final w = sinc * (0.5 + 0.5 * math.cos(math.pi * x / halfWidth));
      total += w;
      for (var c = 0; c < channels; c++) {
        sums[c] += w * _input.at(n, c);
      }
    }
    // Normalizing keeps unity gain, also next to the edges of the clip.
    for (var c = 0; c < channels; c++) {
      out.add(total.abs() < 1e-9 ? 0 : sums[c] / total);
    }
    _position += _ratio;
    // Enough history for the widest filter, in case the ratio grows.
    _input.discardBefore(
      _position.floor() - (_zeroCrossings * _maxRatio).ceil() - 1,
    );
  }
}

/// Resamples a whole clip to about `frames / ratio` frames.
Float32List resample(
  Float32List samples, {
  required double ratio,
  int channels = 1,
}) {
  final resampler = Resampler(ratio: ratio, channels: channels);
  return joined(resampler.add(samples), resampler.flush());
}
