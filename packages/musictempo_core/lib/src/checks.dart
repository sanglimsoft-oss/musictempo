import 'dart:typed_data';

/// Throws unless [samples] holds whole frames of [channels] channels.
int frameCount(Float32List samples, int channels) {
  if (channels < 1) throw ArgumentError.value(channels, 'channels');
  if (samples.length % channels != 0) {
    throw ArgumentError('samples must hold whole frames');
  }
  return samples.length ~/ channels;
}

/// Throws unless [value] lies in [min]..[max]. NaN is rejected too.
double checkRange(double value, double min, double max, String name) {
  if (!(value >= min && value <= max)) {
    throw ArgumentError.value(value, name, 'must be in $min..$max');
  }
  return value;
}

/// Returns [head] followed by [tail].
Float32List joined(Float32List head, Float32List tail) =>
    Float32List(head.length + tail.length)
      ..setAll(0, head)
      ..setAll(head.length, tail);
