import 'dart:math' as math;
import 'dart:typed_data';

/// A sine of [frequency] Hz.
Float32List sine(
  double frequency, {
  int rate = 8000,
  int frames = 8000,
  double amplitude = 0.5,
}) =>
    Float32List.fromList([
      for (var i = 0; i < frames; i++)
        amplitude * math.sin(2 * math.pi * frequency * i / rate),
    ]);

/// Frequency estimated from the spacing of rising zero crossings, skipping
/// [skip] frames at both ends.
double frequencyOf(Float32List x, {int rate = 8000, int skip = 400}) {
  double? first;
  var last = 0.0;
  var count = 0;
  for (var i = skip + 1; i < x.length - skip; i++) {
    if (x[i - 1] < 0 && x[i] >= 0) {
      final at = i - x[i] / (x[i] - x[i - 1]);
      if (first == null) {
        first = at;
      } else {
        count++;
      }
      last = at;
    }
  }
  return count * rate / (last - first!);
}

/// Root mean square level.
double rms(Float32List x) {
  var sum = 0.0;
  for (final v in x) {
    sum += v * v;
  }
  return math.sqrt(sum / x.length);
}
