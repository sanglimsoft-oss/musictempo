import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:musictempo_core/musictempo_core.dart';

import '../../audio/engine.dart';
import '../../audio/worker.dart';
import '../../data/library.dart';
import '../../data/track.dart';

/// Whether looped playback jumped back to the start between two positions.
bool loopWrapped(Duration last, Duration now, Duration length) =>
    last - now > length * 0.5;

class PlayerState {
  const PlayerState({
    this.track,
    this.peaks,
    this.position = Duration.zero,
    this.playing = false,
    this.busy = false,
    this.failed = false,
    this.loop,
    this.savedIndex,
    this.pointA,
    this.repetitions = 0,
    this.rampOn = false,
    this.gapLeft = 0,
  });

  final Track? track;
  final Peaks? peaks;

  /// Position in the original song.
  final Duration position;
  final bool playing;

  /// True while audio is being prepared.
  final bool busy;
  final bool failed;

  /// The section being repeated.
  final LoopRegion? loop;

  /// Index of [loop] in the saved list, if it came from there.
  final int? savedIndex;

  /// The A point while B is not set yet.
  final int? pointA;
  final int repetitions;
  final bool rampOn;

  /// Seconds until the loop starts again; 0 when not resting.
  final int gapLeft;

  /// The speed in effect now.
  double get speed {
    final ramp = track?.ramp;
    if (rampOn && ramp != null && loop != null) {
      return ramp.speedAfter(repetitions);
    }
    return track?.speed ?? 1;
  }

  PlayerState copyWith({
    Track? track,
    Peaks? peaks,
    Duration? position,
    bool? playing,
    bool? busy,
    bool? failed,
    LoopRegion? Function()? loop,
    int? Function()? savedIndex,
    int? Function()? pointA,
    int? repetitions,
    bool? rampOn,
    int? gapLeft,
  }) => PlayerState(
    track: track ?? this.track,
    peaks: peaks ?? this.peaks,
    position: position ?? this.position,
    playing: playing ?? this.playing,
    busy: busy ?? this.busy,
    failed: failed ?? this.failed,
    loop: loop == null ? this.loop : loop(),
    savedIndex: savedIndex == null ? this.savedIndex : savedIndex(),
    pointA: pointA == null ? this.pointA : pointA(),
    repetitions: repetitions ?? this.repetitions,
    rampOn: rampOn ?? this.rampOn,
    gapLeft: gapLeft ?? this.gapLeft,
  );
}

final playerProvider = NotifierProvider<PlayerController, PlayerState>(
  PlayerController.new,
);

class PlayerController extends Notifier<PlayerState> {
  AudioEngine get _engine => ref.read(engineProvider);
  Library get _library => ref.read(libraryProvider.notifier);

  Future<void> _queue = Future.value();
  int _request = 0;
  int _serial = 0;
  bool _resume = false;

  /// Runs while resting between two repetitions.
  Timer? _gap;

  /// Last position reported inside the loaded clip.
  Duration _last = Duration.zero;

  @override
  PlayerState build() {
    final engine = ref.watch(engineProvider);
    final subscriptions = [
      engine.positions.listen(_onPosition),
      engine.playing.listen((playing) {
        if (state.busy) return;
        if (_gap != null) {
          // Our own pause; playing again means someone else resumed.
          if (!playing) return;
          _cancelGap();
        }
        state = state.copyWith(playing: playing);
      }),
      // The player is already paused during a rest, so end the rest here.
      engine.interruptions.listen((_) {
        if (_cancelGap()) state = state.copyWith(playing: false);
      }),
    ];
    ref.onDispose(() {
      _gap?.cancel();
      for (final s in subscriptions) {
        unawaited(s.cancel());
      }
    });
    return const PlayerState();
  }

  Future<void> open(Track track) async {
    if (state.track?.id == track.id && !state.failed) return;
    _cancelGap();
    await _engine.pause();
    _resume = false;
    state = PlayerState(track: track, busy: true);
    try {
      final audio = await analyzeInWorker(
        ref.read(workerProvider),
        _library.audioPath(track.id),
      );
      if (state.track?.id != track.id) return;
      state = state.copyWith(peaks: (min: audio.min, max: audio.max));
    } catch (_) {
      if (state.track?.id == track.id) {
        state = state.copyWith(busy: false, failed: true);
      }
      return;
    }
    await _reload(Duration.zero);
  }

  /// Stops and forgets the track, for example before deleting it.
  Future<void> close() async {
    _request++;
    _resume = false;
    _cancelGap();
    // A render still running would write files for a song being deleted.
    await _queue;
    await _engine.pause();
    state = const PlayerState();
  }

  /// Prepares the clip for the current pitch and loop, then loads it.
  Future<void> _reload(Duration position) {
    final request = ++_request;
    if (!state.busy) _resume = state.playing;
    _cancelGap();
    state = state.copyWith(busy: true, failed: false, position: position);
    return _queue = _queue.then((_) => _load(request, position));
  }

  Future<void> _load(int request, Duration position) async {
    final track = state.track;
    if (request != _request || track == null) return;
    final loop = state.loop;
    final worker = ref.read(workerProvider);
    try {
      var source = _library.audioPath(track.id);
      if (track.semitones != 0) {
        final pitched = _library.pitchedPath(track.id, track.semitones);
        if (!File(pitched).existsSync()) {
          await renderInWorker(
            worker,
            source,
            '$pitched.part',
            semitones: track.semitones.toDouble(),
          );
          File('$pitched.part').renameSync(pitched);
        }
        source = pitched;
      }
      var start = position;
      final keep = {source};
      if (loop != null) {
        final clip = _library.loopPath(track.id, ++_serial);
        await loopInWorker(worker, source, clip, loop.start, loop.end);
        keep.add(clip);
        source = clip;
        final offset = position - track.timeOf(loop.start);
        start = offset.isNegative || offset >= track.timeOf(loop.length)
            ? Duration.zero
            : offset;
      }
      if (request != _request) return;
      _last = start;
      await _engine.load(
        source,
        id: track.id,
        title: track.title,
        looping: loop != null,
        start: start,
      );
      await _engine.setSpeed(state.speed);
      if (request != _request) return;
      _library.deleteRendered(track.id, keep: keep);
      state = state.copyWith(
        busy: false,
        playing: _resume,
        position: loop == null ? start : track.timeOf(loop.start) + start,
      );
      if (_resume) {
        _engine.play();
      } else {
        await _engine.pause();
      }
    } catch (_) {
      if (request != _request) return;
      state = state.copyWith(busy: false, failed: true, playing: false);
      // The previous clip must not keep playing behind the error.
      await _engine.pause();
    }
  }

  void _onPosition(Duration position) {
    final track = state.track;
    if (track == null || state.busy || _gap != null) return;
    final loop = state.loop;
    if (loop == null) {
      state = state.copyWith(position: position);
      return;
    }
    final wrapped = loopWrapped(_last, position, track.timeOf(loop.length));
    _last = position;
    final before = state.speed;
    state = state.copyWith(
      position: track.timeOf(loop.start) + position,
      repetitions: wrapped ? state.repetitions + 1 : null,
    );
    if (state.speed != before) unawaited(_engine.setSpeed(state.speed));
    if (wrapped && state.playing && track.gapSeconds > 0) {
      _rest(track.gapSeconds);
    }
  }

  /// Holds at the start of the loop for [seconds], counting down.
  void _rest(int seconds) {
    final track = state.track!;
    _last = Duration.zero;
    unawaited(_engine.pause());
    unawaited(_engine.seek(Duration.zero));
    state = state.copyWith(
      position: track.timeOf(state.loop!.start),
      gapLeft: seconds,
    );
    _gap = Timer.periodic(const Duration(seconds: 1), (_) {
      if (state.gapLeft > 1) {
        state = state.copyWith(gapLeft: state.gapLeft - 1);
      } else {
        _cancelGap();
        _engine.play();
      }
    });
  }

  /// Ends a rest without playing; returns whether there was one.
  bool _cancelGap() {
    final gap = _gap;
    if (gap == null) return false;
    gap.cancel();
    _gap = null;
    state = state.copyWith(gapLeft: 0);
    return true;
  }

  /// Remembers the rest between repetitions of this song.
  void setGap(int seconds) {
    final track = state.track;
    if (track == null) return;
    _save(track.copyWith(gapSeconds: seconds.clamp(0, Track.maxGapSeconds)));
  }

  void togglePlay() {
    if (state.track == null) return;
    if (state.busy) {
      _resume = !_resume;
      state = state.copyWith(playing: _resume);
    } else if (state.playing) {
      _cancelGap();
      state = state.copyWith(playing: false);
      unawaited(_engine.pause());
    } else {
      state = state.copyWith(playing: true);
      _engine.play();
    }
  }

  /// Moves to [position]; outside the loop this goes to its start.
  void seek(Duration position) {
    final track = state.track;
    if (track == null || state.busy) return;
    final rested = _cancelGap();
    var target = position < Duration.zero ? Duration.zero : position;
    if (target > track.duration) target = track.duration;
    final loop = state.loop;
    if (loop != null) {
      var offset = target - track.timeOf(loop.start);
      if (offset.isNegative || offset >= track.timeOf(loop.length)) {
        offset = Duration.zero;
      }
      _last = offset;
      target = track.timeOf(loop.start) + offset;
      unawaited(_engine.seek(offset));
    } else {
      unawaited(_engine.seek(target));
    }
    state = state.copyWith(position: target);
    if (rested) _engine.play();
  }

  void _save(Track track) {
    state = state.copyWith(track: track);
    _library.save(track);
  }

  /// Sets a fixed speed, which also ends speed practice.
  void setSpeed(double speed) {
    final track = state.track;
    if (track == null) return;
    final rounded = (speed.clamp(minSpeed, maxSpeed) * 100).round() / 100;
    // A dragged slider repeats values; do not rewrite the library for them.
    if (rounded == track.speed && !state.rampOn) return;
    state = state.copyWith(rampOn: false);
    _save(track.copyWith(speed: rounded));
    unawaited(_engine.setSpeed(rounded));
  }

  Future<void> setSemitones(int value) async {
    final track = state.track;
    final semitones = value.clamp(-12, 12);
    if (track == null || semitones == track.semitones) return;
    _save(track.copyWith(semitones: semitones));
    await _reload(state.position);
  }

  /// Remembers the practice settings of this song without starting them.
  void saveRamp(SpeedRamp ramp) {
    final track = state.track;
    if (track != null) _save(track.copyWith(ramp: () => ramp));
  }

  void startRamp(SpeedRamp ramp) {
    final track = state.track;
    if (track == null) return;
    _save(track.copyWith(ramp: () => ramp));
    state = state.copyWith(rampOn: true, repetitions: 0);
    unawaited(_engine.setSpeed(state.speed));
  }

  void stopRamp() {
    state = state.copyWith(rampOn: false);
    unawaited(_engine.setSpeed(state.speed));
  }

  Future<void> _setLoop(LoopRegion? loop, {int? savedIndex}) async {
    final track = state.track!;
    final position = state.position;
    state = state.copyWith(
      loop: () => loop,
      savedIndex: () => savedIndex,
      pointA: () => null,
      repetitions: 0,
      rampOn: loop == null ? false : null,
    );
    await _reload(loop == null ? position : track.timeOf(loop.start));
  }

  Future<void> clearLoop() async {
    if (state.track != null) await _setLoop(null);
  }

  void markA() {
    final track = state.track;
    if (track == null) return;
    state = state.copyWith(pointA: () => track.frameOf(state.position));
  }

  Future<void> markB() async {
    final track = state.track;
    if (track == null) return;
    final a = state.pointA ?? state.loop?.start ?? 0;
    await selectRegion(a, track.frameOf(state.position));
  }

  /// Loops between two frames given in either order.
  Future<void> selectRegion(int first, int second) async {
    final track = state.track;
    if (track == null || track.frames < track.minLoopFrames) return;
    final end = math
        .max(first, second)
        .clamp(track.minLoopFrames, track.frames);
    final start = math.min(first, second).clamp(0, end - track.minLoopFrames);
    await _setLoop(LoopRegion(start: start, end: end));
  }

  Future<void> nudge({int startMs = 0, int endMs = 0}) async {
    final track = state.track;
    final loop = state.loop;
    if (track == null || loop == null) return;
    final next = loop.nudge(
      startBy: startMs * track.sampleRate ~/ 1000,
      endBy: endMs * track.sampleRate ~/ 1000,
      totalFrames: track.frames,
    );
    if (next.length < track.minLoopFrames || next == loop) return;
    final index = state.savedIndex;
    if (index != null) {
      _save(track.copyWith(loops: [...track.loops]..[index] = next));
    }
    await _setLoop(next, savedIndex: index);
  }

  void saveLoop(String name) {
    final track = state.track;
    final loop = state.loop;
    if (track == null || loop == null) return;
    final saved = loop.copyWith(name: name);
    state = state.copyWith(
      loop: () => saved,
      savedIndex: () => track.loops.length,
    );
    _save(track.copyWith(loops: [...track.loops, saved]));
  }

  Future<void> playSaved(int index) async {
    final track = state.track;
    if (track == null) return;
    _resume = true;
    state = state.copyWith(playing: true);
    await _setLoop(track.loops[index], savedIndex: index);
  }

  void renameLoop(int index, String name) {
    final track = state.track;
    if (track == null) return;
    final loops = [...track.loops];
    loops[index] = loops[index].copyWith(name: name);
    if (state.savedIndex == index) {
      state = state.copyWith(loop: () => loops[index]);
    }
    _save(track.copyWith(loops: loops));
  }

  void deleteLoop(int index) {
    final track = state.track;
    if (track == null) return;
    final current = state.savedIndex;
    if (current != null && current >= index) {
      state = state.copyWith(
        savedIndex: () => current == index ? null : current - 1,
      );
    }
    _save(track.copyWith(loops: [...track.loops]..removeAt(index)));
  }
}
