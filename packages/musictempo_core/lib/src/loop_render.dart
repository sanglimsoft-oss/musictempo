import 'dart:math' as math;
import 'dart:typed_data';

import 'checks.dart';
import 'loop_region.dart';

/// The zero crossing nearest to [frame], at most [maxDistance] frames away.
///
/// Channels are summed. Returns [frame] unchanged if there is none in range.
int snapToZeroCrossing(
  Float32List samples,
  int frame, {
  required int maxDistance,
  int channels = 1,
}) {
  final frames = frameCount(samples, channels);
  if (frame < 0 || frame > frames) {
    throw RangeError.range(frame, 0, frames, 'frame');
  }
  if (maxDistance < 0) {
    throw ArgumentError.value(maxDistance, 'maxDistance');
  }
  double mono(int f) {
    var sum = 0.0;
    for (var c = 0; c < channels; c++) {
      sum += samples[f * channels + c];
    }
    return sum;
  }

  // A cut before frame f is a crossing if the sign changes across it.
  bool crosses(int f) {
    if (f < 0 || f >= frames) return false;
    final now = mono(f);
    if (now == 0) return true;
    return f > 0 && mono(f - 1) * now < 0;
  }

  for (var d = 0; d <= maxDistance; d++) {
    if (crosses(frame - d)) return frame - d;
    if (crosses(frame + d)) return frame + d;
  }
  return frame;
}

/// Extracts [region] so that it repeats without a click.
///
/// The length is unchanged. The audio around the seam is crossfaded over up to
/// [crossfadeFrames], using what precedes A, or else what follows B.
Float32List renderLoop(
  Float32List samples,
  LoopRegion region, {
  int crossfadeFrames = 0,
  int channels = 1,
}) {
  final frames = frameCount(samples, channels);
  if (region.end > frames) {
    throw RangeError.range(region.end, 0, frames, 'region.end');
  }
  if (crossfadeFrames < 0) {
    throw ArgumentError.value(crossfadeFrames, 'crossfadeFrames');
  }
  final out = Float32List.fromList(
    Float32List.sublistView(
      samples,
      region.start * channels,
      region.end * channels,
    ),
  );
  final wanted = math.min(crossfadeFrames, region.length);
  final before = math.min(wanted, region.start);
  final after = math.min(wanted, frames - region.end);
  final usePre = before >= after;
  final n = usePre ? before : after;
  for (var i = 0; i < n; i++) {
    final a = (i + 1) / (n + 1);
    for (var c = 0; c < channels; c++) {
      if (usePre) {
        // Fade the end of the loop into the audio that leads up to A.
        final k = (region.length - n + i) * channels + c;
        final lead = samples[(region.start - n + i) * channels + c];
        out[k] = out[k] * (1 - a) + lead * a;
      } else {
        // Fade from the audio that follows B into the start of the loop.
        final k = i * channels + c;
        final follow = samples[(region.end + i) * channels + c];
        out[k] = follow * (1 - a) + out[k] * a;
      }
    }
  }
  return out;
}

/// Where looped playback stands.
typedef LoopPosition = ({int repetition, int frame});

/// The source frame reached after [playedFrames] source frames of looping
/// that started at A, and how many repetitions are complete.
LoopPosition loopPosition(LoopRegion region, int playedFrames) {
  if (playedFrames < 0) {
    throw ArgumentError.value(playedFrames, 'playedFrames');
  }
  return (
    repetition: playedFrames ~/ region.length,
    frame: region.start + playedFrames % region.length,
  );
}

/// How long one repetition of [region] lasts when played at [speed].
Duration repetitionDuration(
  LoopRegion region, {
  required int sampleRate,
  double speed = 1,
}) {
  if (sampleRate <= 0) throw ArgumentError.value(sampleRate, 'sampleRate');
  if (!(speed > 0)) throw ArgumentError.value(speed, 'speed');
  return Duration(
    microseconds: (region.length * 1e6 / (sampleRate * speed)).round(),
  );
}
