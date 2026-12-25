import 'package:musictempo_core/musictempo_core.dart';

/// An imported song and the practice settings remembered for it.
class Track {
  Track({
    required this.id,
    required this.title,
    required this.sampleRate,
    required this.frames,
    this.speed = 1,
    this.semitones = 0,
    this.loops = const [],
    this.ramp,
  });

  factory Track.fromJson(Map<String, Object?> json) {
    final loops = json['loops'];
    final ramp = json['ramp'];
    final sampleRate = json['sampleRate']! as int;
    final frames = json['frames']! as int;
    if (sampleRate <= 0 || frames <= 0) {
      throw const FormatException('invalid track length');
    }
    return Track(
      id: json['id']! as String,
      title: json['title']! as String,
      sampleRate: sampleRate,
      frames: frames,
      speed: (json['speed']! as num).toDouble().clamp(minSpeed, maxSpeed),
      semitones: (json['semitones']! as int).clamp(-12, 12),
      loops: [
        for (final r in LoopSet.fromJson(
          loops! as Map<String, Object?>,
        ).regions)
          if (r.end <= frames) r,
      ],
      ramp: ramp == null
          ? null
          : SpeedRamp.fromJson(ramp as Map<String, Object?>),
    );
  }

  final String id;
  final String title;
  final int sampleRate;
  final int frames;
  final double speed;
  final int semitones;
  final List<LoopRegion> loops;
  final SpeedRamp? ramp;

  Duration get duration => timeOf(frames);

  Duration timeOf(int frame) =>
      Duration(microseconds: frame * 1000000 ~/ sampleRate);

  int frameOf(Duration time) =>
      (time.inMicroseconds * sampleRate ~/ 1000000).clamp(0, frames);

  /// The shortest section that can be looped: half a second.
  int get minLoopFrames => sampleRate ~/ 2;

  Track copyWith({
    String? title,
    double? speed,
    int? semitones,
    List<LoopRegion>? loops,
    SpeedRamp? Function()? ramp,
  }) => Track(
    id: id,
    title: title ?? this.title,
    sampleRate: sampleRate,
    frames: frames,
    speed: speed ?? this.speed,
    semitones: semitones ?? this.semitones,
    loops: loops ?? this.loops,
    ramp: ramp == null ? this.ramp : ramp(),
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'sampleRate': sampleRate,
    'frames': frames,
    'speed': speed,
    'semitones': semitones,
    'loops': LoopSet(sampleRate: sampleRate, regions: loops).toJson(),
    'ramp': ramp?.toJson(),
  };
}
