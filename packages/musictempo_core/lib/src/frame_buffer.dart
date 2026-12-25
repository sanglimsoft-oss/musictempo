import 'dart:typed_data';

/// A growable queue of interleaved frames addressed by absolute frame index.
class FrameBuffer {
  FrameBuffer(this.channels);

  final int channels;
  Float32List _data = Float32List(0);
  int _head = 0;
  int _length = 0;

  /// Absolute index of the oldest frame still held.
  int start = 0;

  /// Absolute index one past the newest frame.
  int get end => start + _length ~/ channels;

  void add(Float32List samples) {
    final needed = _length + samples.length;
    if (_head + needed > _data.length) {
      // Compact in place when there is room to spare, otherwise grow.
      final target =
          needed * 2 > _data.length ? Float32List(needed * 2) : _data;
      target.setRange(0, _length, _data, _head);
      _data = target;
      _head = 0;
    }
    _data.setRange(_head + _length, _head + needed, samples);
    _length = needed;
  }

  /// Drops all frames before the absolute index [frame].
  void discardBefore(int frame) {
    var drop = (frame - start) * channels;
    if (drop <= 0) return;
    if (drop > _length) drop = _length;
    _head += drop;
    _length -= drop;
    start += drop ~/ channels;
  }

  /// The sample at absolute [frame]; zero outside the held range.
  double at(int frame, int channel) {
    final i = (frame - start) * channels + channel;
    return i < 0 || i >= _length ? 0 : _data[_head + i];
  }

  void clear() {
    _head = 0;
    _length = 0;
    start = 0;
  }
}
