import 'checks.dart';
import 'json.dart';
import 'time_stretch.dart';

/// A practice plan: the speed changes by [step] every [repetitionsPerStep]
/// repetitions, from [startSpeed] until it reaches [targetSpeed].
class SpeedRamp {
  /// Creates a plan. A target below the start slows down instead.
  SpeedRamp({
    required this.startSpeed,
    required this.targetSpeed,
    required this.step,
    this.repetitionsPerStep = 1,
  }) {
    checkRange(startSpeed, minSpeed, maxSpeed, 'startSpeed');
    checkRange(targetSpeed, minSpeed, maxSpeed, 'targetSpeed');
    checkRange(step, 0.001, maxSpeed - minSpeed, 'step');
    if (repetitionsPerStep < 1) {
      throw ArgumentError.value(repetitionsPerStep, 'repetitionsPerStep');
    }
  }

  /// Reads a plan written by [toJson].
  factory SpeedRamp.fromJson(Map<String, Object?> json) {
    checkVersion(json);
    try {
      return SpeedRamp(
        startSpeed: field<num>(json, 'startSpeed').toDouble(),
        targetSpeed: field<num>(json, 'targetSpeed').toDouble(),
        step: field<num>(json, 'step').toDouble(),
        repetitionsPerStep: field<int>(json, 'repetitionsPerStep'),
      );
    } on ArgumentError catch (e) {
      throw FormatException('invalid speed ramp: ${e.name}');
    }
  }

  /// Speed of the first repetition.
  final double startSpeed;

  /// Speed the plan ends at.
  final double targetSpeed;

  /// Size of one speed change, always positive.
  final double step;

  /// Repetitions played at each speed.
  final int repetitionsPerStep;

  /// Number of speed changes needed to reach the target.
  int get stepCount {
    // The tolerance absorbs binary rounding such as 0.5 / 0.1.
    return ((targetSpeed - startSpeed).abs() / step - 1e-9).ceil();
  }

  /// Repetitions to play before the first one at the target speed.
  int get repetitionsToTarget => stepCount * repetitionsPerStep;

  /// The speed of the next repetition after [completed] have been played.
  double speedAfter(int completed) {
    if (completed < 0) throw ArgumentError.value(completed, 'completed');
    final steps = completed ~/ repetitionsPerStep;
    if (steps >= stepCount) return targetSpeed;
    final direction = targetSpeed >= startSpeed ? 1 : -1;
    return startSpeed + direction * step * steps;
  }

  /// A copy with some fields replaced.
  SpeedRamp copyWith({
    double? startSpeed,
    double? targetSpeed,
    double? step,
    int? repetitionsPerStep,
  }) =>
      SpeedRamp(
        startSpeed: startSpeed ?? this.startSpeed,
        targetSpeed: targetSpeed ?? this.targetSpeed,
        step: step ?? this.step,
        repetitionsPerStep: repetitionsPerStep ?? this.repetitionsPerStep,
      );

  /// JSON form with `version: 1`.
  Map<String, Object?> toJson() => {
        'version': 1,
        'startSpeed': startSpeed,
        'targetSpeed': targetSpeed,
        'step': step,
        'repetitionsPerStep': repetitionsPerStep,
      };
}
