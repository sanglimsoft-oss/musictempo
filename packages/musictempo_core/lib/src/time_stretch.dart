import 'dart:typed_data';

import 'checks.dart';
import 'wsola.dart';

/// Slowest supported playback speed (25 %).
const double minSpeed = 0.25;

/// Fastest supported playback speed (200 %).
const double maxSpeed = 2;

/// Streaming WSOLA time stretcher: changes speed while keeping pitch.
///
/// Feed interleaved PCM to [add] and collect what it returns; call [flush]
/// once at the end of the stream. All channels share one splice position, so
/// the phase relation between stereo channels is preserved.
class TimeStretcher {
  /// Creates a stretcher for [channels]-channel audio at [sampleRate].
  TimeStretcher({required int sampleRate, this.channels = 1, double speed = 1})
      : _speed = checkRange(speed, minSpeed, maxSpeed, 'speed'),
        _core = Wsola(sampleRate: sampleRate, channels: channels);

  /// Number of interleaved channels.
  final int channels;
  final Wsola _core;
  double _speed;

  /// Playback speed, 1 being the original. May be changed between calls.
  double get speed => _speed;
  set speed(double value) =>
      _speed = checkRange(value, minSpeed, maxSpeed, 'speed');

  /// Adds input and returns the output that is ready, possibly empty.
  Float32List add(Float32List samples) {
    frameCount(samples, channels);
    return _core.add(samples, _speed);
  }

  /// Returns the remaining output and resets for a new stream.
  Float32List flush() => _core.flush(_speed);

  /// Discards buffered audio, for example after seeking.
  void reset() => _core.reset();
}

/// Stretches a whole clip: the result has about `frames / speed` frames.
Float32List timeStretch(
  Float32List samples, {
  required int sampleRate,
  required double speed,
  int channels = 1,
}) {
  final stretcher = TimeStretcher(
    sampleRate: sampleRate,
    channels: channels,
    speed: speed,
  );
  return joined(stretcher.add(samples), stretcher.flush());
}
