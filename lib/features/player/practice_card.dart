import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:musictempo_core/musictempo_core.dart';

import '../../core/strings.dart';
import '../../data/track.dart';
import 'player_controller.dart';

/// Speeds the looped section up a little every few repetitions.
class PracticeCard extends ConsumerStatefulWidget {
  const PracticeCard({super.key});

  @override
  ConsumerState<PracticeCard> createState() => _PracticeCardState();
}

class _PracticeCardState extends ConsumerState<PracticeCard> {
  late int _from, _to, _step, _times;

  @override
  void initState() {
    super.initState();
    final ramp = ref.read(playerProvider).track?.ramp;
    _from = ((ramp?.startSpeed ?? 0.6) * 100).round();
    _to = ((ramp?.targetSpeed ?? 1) * 100).round();
    _step = ((ramp?.step ?? 0.05) * 100).round();
    _times = ramp?.repetitionsPerStep ?? 2;
  }

  SpeedRamp get _ramp => SpeedRamp(
    startSpeed: _from / 100,
    targetSpeed: _to / 100,
    step: _step / 100,
    repetitionsPerStep: _times,
  );

  Widget _row(
    String label,
    String value,
    int current,
    int min,
    int max,
    int by,
    ValueChanged<int> set,
  ) {
    void change(int next) {
      setState(() => set(next.clamp(min, max)));
      final player = ref.read(playerProvider.notifier);
      if (ref.read(playerProvider).rampOn) {
        player.startRamp(_ramp);
      } else {
        player.saveRamp(_ramp);
      }
    }

    return Row(
      children: [
        Expanded(child: Text(label)),
        IconButton(
          tooltip: '$label −',
          icon: const Icon(Icons.remove),
          onPressed: current > min ? () => change(current - by) : null,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 52),
          child: Text(value, textAlign: TextAlign.center),
        ),
        IconButton(
          tooltip: '$label +',
          icon: const Icon(Icons.add),
          onPressed: current < max ? () => change(current + by) : null,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      playerProvider.select(
        (s) => (s.rampOn, s.loop != null, s.repetitions, s.speed),
      ),
    );
    final (on, looping, repetitions, speed) = state;
    final (gap, left) = ref.watch(
      playerProvider.select((s) => (s.track?.gapSeconds ?? 0, s.gapLeft)),
    );
    final player = ref.read(playerProvider.notifier);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                left > 0
                    ? context.t('Starts again in $left', '$left초 뒤 다시 시작')
                    : context.t('Pause between repeats', '반복 사이 쉼'),
              ),
            ),
            IconButton(
              tooltip: context.t('Shorter pause', '쉼 줄이기'),
              icon: const Icon(Icons.remove),
              onPressed: gap > 0 ? () => player.setGap(gap - 1) : null,
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 52),
              child: Text(
                context.t('${gap}s', '$gap초'),
                textAlign: TextAlign.center,
              ),
            ),
            IconButton(
              tooltip: context.t('Longer pause', '쉼 늘리기'),
              icon: const Icon(Icons.add),
              onPressed: gap < Track.maxGapSeconds
                  ? () => player.setGap(gap + 1)
                  : null,
            ),
          ],
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(context.t('Speed practice', '점점 빠르게 연습')),
          subtitle: Text(
            !looping
                ? context.t('Choose a section first', '먼저 구간을 고르세요')
                : on
                ? context.t(
                    'Repetition ${repetitions + 1} at ${(speed * 100).round()}%',
                    '${repetitions + 1}번째 반복 · ${(speed * 100).round()}%',
                  )
                : context.t(
                    'Change the speed as the section repeats',
                    '구간을 반복할 때마다 속도를 바꿉니다',
                  ),
          ),
          value: on,
          onChanged: looping
              ? (value) => value ? player.startRamp(_ramp) : player.stopRamp()
              : null,
        ),
        _row(
          context.t('Start', '시작 속도'),
          '$_from%',
          _from,
          25,
          200,
          5,
          (v) => _from = v,
        ),
        _row(
          context.t('Target', '목표 속도'),
          '$_to%',
          _to,
          25,
          200,
          5,
          (v) => _to = v,
        ),
        _row(
          context.t('Step', '한 번에'),
          '$_step%',
          _step,
          1,
          25,
          1,
          (v) => _step = v,
        ),
        _row(
          context.t('Repetitions per step', '단계당 반복'),
          '$_times',
          _times,
          1,
          20,
          1,
          (v) => _times = v,
        ),
      ],
    );
  }
}
