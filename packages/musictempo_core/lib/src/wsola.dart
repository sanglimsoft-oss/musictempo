import 'dart:math' as math;
import 'dart:typed_data';

import 'frame_buffer.dart';

/// The overlap-add engine behind the public stretcher and pitch processor.
///
/// Output is built in hops of half a window. Each window is taken near its
/// nominal input position, shifted to where it best continues the previous one.
class Wsola {
  Wsola({required int sampleRate, required this.channels})
      : hop = (sampleRate * 0.02).round(),
        search = (sampleRate * 0.01).round(),
        _input = FrameBuffer(channels) {
    if (sampleRate < 4000) {
      throw ArgumentError.value(sampleRate, 'sampleRate', 'must be >= 4000');
    }
    if (channels < 1) throw ArgumentError.value(channels, 'channels');
    // A periodic Hann window: two halves offset by one hop sum to exactly 1.
    _window = Float64List.fromList([
      for (var i = 0; i < hop * 2; i++) 0.5 - 0.5 * math.cos(math.pi * i / hop),
    ]);
    _tail = Float64List(hop * channels);
  }

  final int channels;
  final int hop;
  final int search;
  final FrameBuffer _input;
  late final Float64List _window;
  late final Float64List _tail;
  double _nominal = 0;
  int? _previous;

  Float32List add(Float32List samples, double speed) {
    _input.add(samples);
    final out = <double>[];
    while (_nominal.round() + search + hop * 2 <= _input.end) {
      _step(speed, hop, out);
    }
    return Float32List.fromList(out);
  }

  Float32List flush(double speed) {
    final out = <double>[];
    while (_nominal < _input.end) {
      final left = ((_input.end - _nominal) / speed).round();
      if (left <= 0) break;
      _step(speed, math.min(hop, left), out);
    }
    reset();
    return Float32List.fromList(out);
  }

  void reset() {
    _input.clear();
    _tail.fillRange(0, _tail.length, 0);
    _nominal = 0;
    _previous = null;
  }

  void _step(double speed, int emit, List<double> out) {
    final previous = _previous;
    final at = previous == null ? 0 : _bestOffset(previous + hop);
    for (var i = 0; i < hop; i++) {
      // The first window has nothing to overlap with, so it is not faded in.
      final gain = previous == null ? 1.0 : _window[i];
      for (var c = 0; c < channels; c++) {
        final k = i * channels + c;
        if (i < emit) out.add(_tail[k] + gain * _input.at(at + i, c));
        _tail[k] = _window[hop + i] * _input.at(at + hop + i, c);
      }
    }
    _previous = at;
    _nominal += hop * speed;
    // Keep an extra window: the search moves back near the end of a stream.
    _input.discardBefore(
      math.min(_nominal.floor() - search - hop * 2, at + hop),
    );
  }

  /// The start near the nominal position that looks most like [target].
  int _bestOffset(int target) {
    // The natural continuation cannot be beaten when it is also on time.
    if (target == _nominal.round()) return target;
    // Do not pick windows that run past the audio received so far.
    final last = math.max(0, _input.end - hop * 2);
    final centre = math.min(_nominal.round(), last);
    final first = math.max(0, centre - search);
    final end = math.min(centre + search, last);

    // All channels are compared, so that opposite phases do not cancel out.
    final wanted = _read(target, hop);
    final span = _read(first, end - first + hop);

    // Running sum of squares, so each candidate's energy is one subtraction.
    final squares = Float64List(span.length + 1);
    for (var i = 0; i < span.length; i++) {
      squares[i + 1] = squares[i] + span[i] * span[i];
    }

    final length = wanted.length;
    var best = centre;
    var bestScore = double.negativeInfinity;
    // Nearest candidates first, so that ties keep the nominal position.
    for (var distance = 0; distance <= search; distance++) {
      for (var side = 0; side < 2; side++) {
        final candidate = side == 0 ? centre - distance : centre + distance;
        if (candidate < first || candidate > end) continue;
        final offset = (candidate - first) * channels;
        // Four independent sums let the processor overlap the additions.
        var d0 = 0.0, d1 = 0.0, d2 = 0.0, d3 = 0.0;
        var i = 0;
        for (; i + 3 < length; i += 4) {
          d0 += span[offset + i] * wanted[i];
          d1 += span[offset + i + 1] * wanted[i + 1];
          d2 += span[offset + i + 2] * wanted[i + 2];
          d3 += span[offset + i + 3] * wanted[i + 3];
        }
        for (; i < length; i++) {
          d0 += span[offset + i] * wanted[i];
        }
        final dot = d0 + d1 + d2 + d3;
        final energy = squares[offset + length] - squares[offset];
        final score = energy > 1e-12 ? dot / math.sqrt(energy) : 0.0;
        if (score > bestScore + 1e-9) {
          bestScore = score;
          best = candidate;
        }
      }
    }
    return best;
  }

  Float64List _read(int from, int frames) {
    final out = Float64List(frames * channels);
    for (var i = 0; i < frames; i++) {
      for (var c = 0; c < channels; c++) {
        out[i * channels + c] = _input.at(from + i, c);
      }
    }
    return out;
  }
}
