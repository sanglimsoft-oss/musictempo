import 'dart:math' as math;
import 'dart:typed_data';

import 'package:musictempo_core/musictempo_core.dart';
import 'package:test/test.dart';

import 'signal.dart';

void main() {
  final tone = sine(200);

  for (final speed in [0.25, 0.5, 0.8, 1.5, 2.0]) {
    test('speed $speed changes length and keeps frequency', () {
      final out = timeStretch(tone, sampleRate: 8000, speed: speed);
      expect(out.length, closeTo(8000 / speed, 2));
      expect(frequencyOf(out), closeTo(200, 2));
      expect(rms(out), closeTo(0.5 / math.sqrt2, 0.03));
    });
  }

  test('speed 1 reproduces the input', () {
    final out = timeStretch(tone, sampleRate: 8000, speed: 1);
    expect(out.length, tone.length);
    for (var i = 0; i < out.length; i++) {
      expect(out[i], closeTo(tone[i], 1e-6));
    }
  });

  test('chunked input gives the same output as one call', () {
    final whole = timeStretch(tone, sampleRate: 8000, speed: 0.7);
    final stretcher = TimeStretcher(sampleRate: 8000, speed: 0.7);
    final pieces = <double>[];
    for (var i = 0; i < tone.length; i += 333) {
      final end = math.min(i + 333, tone.length);
      pieces.addAll(stretcher.add(Float32List.sublistView(tone, i, end)));
    }
    pieces.addAll(stretcher.flush());
    expect(pieces, whole);
  });

  test('stereo channels stay locked together', () {
    final stereo = Float32List(16000);
    for (var i = 0; i < 8000; i++) {
      stereo[i * 2] = tone[i];
      stereo[i * 2 + 1] = -tone[i];
    }
    final out = timeStretch(stereo, sampleRate: 8000, speed: 0.6, channels: 2);
    for (var i = 0; i < out.length; i += 2) {
      expect(out[i + 1], closeTo(-out[i], 1e-6));
    }
  });

  test('empty and very short input', () {
    expect(timeStretch(Float32List(0), sampleRate: 8000, speed: 0.5), isEmpty);
    final short = sine(200, frames: 10);
    expect(timeStretch(short, sampleRate: 8000, speed: 0.5), hasLength(20));
  });

  test('rejects bad arguments', () {
    for (final speed in [0.2, 2.1, double.nan]) {
      expect(
        () => TimeStretcher(sampleRate: 8000, speed: speed),
        throwsArgumentError,
      );
    }
    expect(() => TimeStretcher(sampleRate: 100), throwsArgumentError);
    expect(
      () => TimeStretcher(sampleRate: 8000, channels: 2).add(Float32List(3)),
      throwsArgumentError,
    );
  });
}
