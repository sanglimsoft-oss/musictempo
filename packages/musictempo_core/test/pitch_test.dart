import 'dart:math' as math;

import 'package:musictempo_core/musictempo_core.dart';
import 'package:test/test.dart';

import 'signal.dart';

void main() {
  final tone = sine(200);

  test('pitch ratio of an octave and a semitone', () {
    expect(pitchRatio(12), closeTo(2, 1e-12));
    expect(pitchRatio(-12), closeTo(0.5, 1e-12));
    expect(pitchRatio(1), closeTo(1.059463, 1e-6));
  });

  test('resampling by 2 halves the length and doubles the frequency', () {
    final out = resample(tone, ratio: 2);
    expect(out, hasLength(4000));
    expect(frequencyOf(out), closeTo(400, 2));
  });

  test('resampling removes what would alias', () {
    final high = sine(3000);
    expect(rms(resample(high, ratio: 2)), lessThan(0.02));
  });

  // 200 Hz * 2^(n/12): +12 -> 400, +7 -> 299.66, -12 -> 100.
  for (final (semitones, hz) in [
    (12.0, 400.0),
    (7.0, 299.66),
    (-12.0, 100.0)
  ]) {
    test('$semitones semitones keeps the duration', () {
      final out = changeSpeedAndPitch(
        tone,
        sampleRate: 8000,
        semitones: semitones,
      );
      expect(out.length, closeTo(8000, 2));
      expect(frequencyOf(out), closeTo(hz, hz * 0.015));
      expect(rms(out), closeTo(0.5 / math.sqrt2, 0.04));
    });
  }

  test('speed and pitch are independent', () {
    final out = changeSpeedAndPitch(
      tone,
      sampleRate: 8000,
      speed: 0.5,
      semitones: 12,
    );
    expect(out.length, closeTo(16000, 3));
    expect(frequencyOf(out), closeTo(400, 6));
  });

  test('settings can change mid-stream', () {
    final processor = TempoPitchProcessor(sampleRate: 8000);
    final first = processor.add(tone);
    processor
      ..speed = 2
      ..semitones = 12;
    final second = [...processor.add(tone), ...processor.flush()];
    expect(first.length, greaterThan(7000));
    expect(second.length, inInclusiveRange(3500, 5000));
  });

  test('rejects out of range values', () {
    expect(
      () => TempoPitchProcessor(sampleRate: 8000, semitones: 13),
      throwsArgumentError,
    );
    expect(
      () => TempoPitchProcessor(sampleRate: 8000).speed = 3,
      throwsArgumentError,
    );
    expect(() => Resampler(ratio: 0), throwsArgumentError);
  });
}
