import 'package:musictempo_core/musictempo_core.dart';
import 'package:test/test.dart';

void main() {
  test('speeds up every two repetitions until the target', () {
    final ramp = SpeedRamp(
      startSpeed: 0.5,
      targetSpeed: 1,
      step: 0.2,
      repetitionsPerStep: 2,
    );
    expect(
      [for (var i = 0; i < 8; i++) ramp.speedAfter(i).toStringAsFixed(2)],
      ['0.50', '0.50', '0.70', '0.70', '0.90', '0.90', '1.00', '1.00'],
    );
    expect(ramp.repetitionsToTarget, 6);
  });

  test('exact division has no extra step', () {
    final ramp = SpeedRamp(startSpeed: 0.5, targetSpeed: 1, step: 0.1);
    expect(ramp.stepCount, 5);
    expect(ramp.speedAfter(5), 1);
  });

  test('can slow down, or stay put', () {
    final down = SpeedRamp(startSpeed: 1, targetSpeed: 0.5, step: 0.25);
    expect(down.speedAfter(1), 0.75);
    expect(down.speedAfter(99), 0.5);
    final flat = SpeedRamp(startSpeed: 1, targetSpeed: 1, step: 0.1);
    expect(flat.speedAfter(0), 1);
    expect(flat.repetitionsToTarget, 0);
  });

  test('JSON round trip and invalid input', () {
    final ramp = SpeedRamp(startSpeed: 0.5, targetSpeed: 1, step: 0.05);
    final json = {...ramp.toJson(), 'unknown': 1};
    expect(SpeedRamp.fromJson(json).toJson(), ramp.toJson());
    expect(
      () => SpeedRamp.fromJson({...json, 'step': 0}),
      throwsFormatException,
    );
    expect(
      () => SpeedRamp.fromJson({...json, 'startSpeed': 'fast'}),
      throwsFormatException,
    );
    expect(() => ramp.speedAfter(-1), throwsArgumentError);
    expect(() => ramp.copyWith(targetSpeed: 3), throwsArgumentError);
  });
}
