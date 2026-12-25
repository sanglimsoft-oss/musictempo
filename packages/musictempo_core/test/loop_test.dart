import 'dart:convert';
import 'dart:typed_data';

import 'package:musictempo_core/musictempo_core.dart';
import 'package:test/test.dart';

void main() {
  final ramp = Float32List.fromList([for (var i = 0; i < 10; i++) i / 10]);

  test('nudge stays ordered and inside the clip', () {
    final region = LoopRegion(start: 10, end: 20);
    expect(
      region.nudge(startBy: -3, endBy: 5, totalFrames: 100),
      LoopRegion(start: 7, end: 25),
    );
    expect(
      region.nudge(startBy: 50, endBy: -50, totalFrames: 100),
      LoopRegion(start: 19, end: 20),
    );
    expect(
      region.nudge(startBy: -50, endBy: 500, totalFrames: 100),
      LoopRegion(start: 0, end: 100),
    );
    expect(() => region.nudge(totalFrames: 15), throwsArgumentError);
  });

  test('snaps to the nearest sign change', () {
    final x = Float32List.fromList([1, 1, 1, -1, -1, -1, 0, 1]);
    expect(snapToZeroCrossing(x, 4, maxDistance: 3), 3);
    expect(snapToZeroCrossing(x, 5, maxDistance: 3), 6);
    expect(snapToZeroCrossing(x, 1, maxDistance: 1), 1);
    expect(() => snapToZeroCrossing(x, 9, maxDistance: 1), throwsRangeError);
  });

  test('crossfades the end into the lead-in', () {
    final out = renderLoop(
      ramp,
      LoopRegion(start: 4, end: 8),
      crossfadeFrames: 1,
    );
    // Last frame: 0.7 and the frame before A, 0.3, mixed half and half.
    expect(out, hasLength(4));
    expect(out[0], closeTo(0.4, 1e-6));
    expect(out[3], closeTo(0.5, 1e-6));
  });

  test('uses what follows B when nothing precedes A', () {
    final out = renderLoop(
      ramp,
      LoopRegion(start: 0, end: 4),
      crossfadeFrames: 1,
    );
    // First frame: 0.4 (after B) and 0.0 mixed half and half.
    expect(out[0], closeTo(0.2, 1e-6));
    expect(out[3], closeTo(0.3, 1e-6));
  });

  test('rejects a region past the clip', () {
    expect(
      () => renderLoop(ramp, LoopRegion(start: 0, end: 11)),
      throwsRangeError,
    );
    expect(() => LoopRegion(start: 3, end: 3), throwsArgumentError);
  });

  test('position and duration', () {
    final region = LoopRegion(start: 100, end: 400);
    expect(loopPosition(region, 0), (repetition: 0, frame: 100));
    expect(loopPosition(region, 750), (repetition: 2, frame: 250));
    // 300 frames at 1000 Hz and half speed last 0.6 s.
    expect(
      repetitionDuration(region, sampleRate: 1000, speed: 0.5),
      const Duration(milliseconds: 600),
    );
  });

  test('JSON round trip ignores unknown fields', () {
    final set = LoopSet(
      sampleRate: 44100,
      regions: [LoopRegion(start: 1, end: 2, name: 'solo')],
    );
    final json = jsonDecode(jsonEncode(set.toJson())) as Map<String, Object?>;
    json['extra'] = true;
    final back = LoopSet.fromJson(json);
    expect(back.sampleRate, 44100);
    expect(back.regions, set.regions);
  });

  test('broken JSON throws FormatException', () {
    for (final json in <Map<String, Object?>>[
      {},
      {'version': 2, 'sampleRate': 1, 'regions': <Object?>[]},
      {'version': 1, 'sampleRate': 0, 'regions': <Object?>[]},
      {
        'version': 1,
        'sampleRate': 1,
        'regions': <Object?>[1],
      },
    ]) {
      expect(() => LoopSet.fromJson(json), throwsFormatException);
    }
    expect(
      () => LoopRegion.fromJson({'version': 1, 'start': 5, 'end': 1}),
      throwsFormatException,
    );
  });
}
