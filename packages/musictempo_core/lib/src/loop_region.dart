import 'json.dart';

/// An A-B section: frames [start] (inclusive) to [end] (exclusive).
class LoopRegion {
  /// Creates a region; needs `0 <= start < end`.
  LoopRegion({required this.start, required this.end, this.name = ''}) {
    if (start < 0 || end <= start) {
      throw ArgumentError('need 0 <= start < end, got $start..$end');
    }
  }

  /// Reads a region written by [toJson].
  factory LoopRegion.fromJson(Map<String, Object?> json) {
    checkVersion(json);
    final start = field<int>(json, 'start');
    final end = field<int>(json, 'end');
    if (start < 0 || end <= start) {
      throw FormatException('invalid region $start..$end');
    }
    final name = json.containsKey('name') ? field<String>(json, 'name') : '';
    return LoopRegion(start: start, end: end, name: name);
  }

  /// The A point, in frames.
  final int start;

  /// The B point, in frames.
  final int end;

  /// A label chosen by the user.
  final String name;

  /// Length in frames.
  int get length => end - start;

  /// A copy with some fields replaced.
  LoopRegion copyWith({int? start, int? end, String? name}) => LoopRegion(
        start: start ?? this.start,
        end: end ?? this.end,
        name: name ?? this.name,
      );

  /// Fine-tunes the end points, keeping them ordered and inside the clip.
  LoopRegion nudge({int startBy = 0, int endBy = 0, required int totalFrames}) {
    if (end > totalFrames) {
      throw ArgumentError.value(
          totalFrames, 'totalFrames', 'region is outside');
    }
    final a = (start + startBy).clamp(0, end - 1);
    final b = (end + endBy).clamp(a + 1, totalFrames);
    return copyWith(start: a, end: b);
  }

  /// JSON form with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'start': start,
        'end': end,
        'name': name,
      };

  @override
  bool operator ==(Object other) =>
      other is LoopRegion &&
      other.start == start &&
      other.end == end &&
      other.name == name;

  @override
  int get hashCode => Object.hash(start, end, name);

  @override
  String toString() => 'LoopRegion($start..$end, "$name")';
}

/// The saved loops of one track.
class LoopSet {
  /// Creates a set; positions are frames at [sampleRate].
  LoopSet({required this.sampleRate, List<LoopRegion> regions = const []})
      : regions = List.unmodifiable(regions) {
    if (sampleRate <= 0) {
      throw ArgumentError.value(sampleRate, 'sampleRate');
    }
  }

  /// Reads a set written by [toJson].
  factory LoopSet.fromJson(Map<String, Object?> json) {
    checkVersion(json);
    final rate = field<int>(json, 'sampleRate');
    if (rate <= 0) throw FormatException('invalid sampleRate $rate');
    return LoopSet(
      sampleRate: rate,
      regions: [
        for (final item in field<List<Object?>>(json, 'regions'))
          if (item is Map<String, Object?>)
            LoopRegion.fromJson(item)
          else
            throw const FormatException('region must be an object'),
      ],
    );
  }

  /// Sample rate the frame positions refer to.
  final int sampleRate;

  /// The regions, in the order the user keeps them.
  final List<LoopRegion> regions;

  /// A copy with some fields replaced.
  LoopSet copyWith({int? sampleRate, List<LoopRegion>? regions}) => LoopSet(
        sampleRate: sampleRate ?? this.sampleRate,
        regions: regions ?? this.regions,
      );

  /// JSON form with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'sampleRate': sampleRate,
        'regions': [for (final r in regions) r.toJson()],
      };
}
