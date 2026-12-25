import 'dart:typed_data';

import 'package:musictempo_core/musictempo_core.dart';
import 'package:test/test.dart';

void main() {
  final x = Float32List.fromList([0, 0.5, -0.5, 0.25, -1, 1, 0.125]);

  test('minimum and maximum per bucket', () {
    final level = summarizeWaveform(x, framesPerBucket: 3);
    expect(level.min, [-0.5, -1, 0.125]);
    expect(level.max, [0.5, 1, 0.125]);
    expect(summarizeWaveform(Float32List(0), framesPerBucket: 3).length, 0);
    expect(() => summarizeWaveform(x, framesPerBucket: 0), throwsArgumentError);
  });

  test('pyramid levels and level choice', () {
    final pyramid = WaveformPyramid.build(x, framesPerBucket: 1, factor: 2);
    expect([for (final l in pyramid.levels) l.length], [7, 4, 2]);
    expect(pyramid.levels.last.min, [-0.5, -1]);
    expect(pyramid.levels.last.max, [0.5, 1]);
    expect(pyramid.levelFor(3).framesPerBucket, 2);
    expect(pyramid.levelFor(100).framesPerBucket, 4);
    expect(pyramid.levelFor(0.5).framesPerBucket, 1);
  });

  test('WAV round trips', () {
    final audio = WavAudio(
      sampleRate: 22050,
      channels: 2,
      samples: Float32List.fromList([0, 0.5, -1, 0.25]),
    );
    for (final encoding in WavEncoding.values) {
      final back = decodeWav(encodeWav(audio, encoding: encoding));
      expect(back.sampleRate, 22050);
      expect(back.channels, 2);
      expect(back.frames, 2);
      expect(back.samples, audio.samples);
    }
    expect(encodeWav(audio), hasLength(44 + 8));
  });

  test('16-bit output clips', () {
    final loud = WavAudio(
      sampleRate: 8000,
      channels: 1,
      samples: Float32List.fromList([2, -2]),
    );
    expect(decodeWav(encodeWav(loud)).samples, [32767 / 32768, -1]);
  });

  test('broken files throw FormatException', () {
    final good = encodeWav(WavAudio(sampleRate: 8000, channels: 1, samples: x));
    expect(() => decodeWav(Uint8List(3)), throwsFormatException);
    expect(
      () => decodeWav(Uint8List.sublistView(good, 0, good.length - 1)),
      throwsFormatException,
    );
    expect(
      () => decodeWav(Uint8List.sublistView(good, 0, 36)),
      throwsFormatException,
    );
    final eightBit = Uint8List.fromList(good)..[34] = 8;
    expect(() => decodeWav(eightBit), throwsFormatException);
  });
}
