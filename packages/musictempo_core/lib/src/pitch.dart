import 'dart:math' as math;
import 'dart:typed_data';

import 'checks.dart';
import 'resampler.dart';
import 'time_stretch.dart';
import 'wsola.dart';

/// Largest pitch change in either direction, in semitones.
const double maxSemitones = 12;

/// The frequency ratio of a pitch change of [semitones].
double pitchRatio(double semitones) => math.pow(2, semitones / 12).toDouble();

double _checkSemitones(double value) =>
    checkRange(value, -maxSemitones, maxSemitones, 'semitones');

/// Streaming processor with independent speed and pitch.
///
/// Audio is time stretched by `speed / pitchRatio` and then resampled by the
/// pitch ratio, which leaves the duration at `frames / speed`.
class TempoPitchProcessor {
  /// Creates a processor for [channels]-channel audio at [sampleRate].
  TempoPitchProcessor({
    required int sampleRate,
    this.channels = 1,
    double speed = 1,
    double semitones = 0,
  })  : _speed = checkRange(speed, minSpeed, maxSpeed, 'speed'),
        _semitones = _checkSemitones(semitones),
        _stretch = Wsola(sampleRate: sampleRate, channels: channels),
        _resample = Resampler(ratio: pitchRatio(semitones), channels: channels);

  /// Number of interleaved channels.
  final int channels;
  final Wsola _stretch;
  final Resampler _resample;
  double _speed;
  double _semitones;

  /// Playback speed, 1 being the original. May be changed between calls.
  double get speed => _speed;
  set speed(double value) =>
      _speed = checkRange(value, minSpeed, maxSpeed, 'speed');

  /// Pitch change in semitones. May be changed between calls.
  double get semitones => _semitones;
  set semitones(double value) {
    _semitones = _checkSemitones(value);
    _resample.ratio = pitchRatio(value);
  }

  double get _stretchSpeed => _speed / _resample.ratio;

  /// Adds input and returns the output that is ready, possibly empty.
  Float32List add(Float32List samples) {
    frameCount(samples, channels);
    return _resample.add(_stretch.add(samples, _stretchSpeed));
  }

  /// Returns the remaining output and resets for a new stream.
  Float32List flush() {
    final head = _resample.add(_stretch.flush(_stretchSpeed));
    return joined(head, _resample.flush());
  }

  /// Discards buffered audio, for example after seeking.
  void reset() {
    _stretch.reset();
    _resample.reset();
  }
}

/// Applies speed and pitch to a whole clip.
Float32List changeSpeedAndPitch(
  Float32List samples, {
  required int sampleRate,
  int channels = 1,
  double speed = 1,
  double semitones = 0,
}) {
  final processor = TempoPitchProcessor(
    sampleRate: sampleRate,
    channels: channels,
    speed: speed,
    semitones: semitones,
  );
  return joined(processor.add(samples), processor.flush());
}
