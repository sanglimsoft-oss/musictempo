import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/strings.dart';
import 'dialogs.dart';
import 'export.dart';
import 'loops_page.dart';
import 'player_controller.dart';
import 'practice_card.dart';
import 'waveform_view.dart';

class PlayerPage extends ConsumerStatefulWidget {
  const PlayerPage({super.key});

  @override
  ConsumerState<PlayerPage> createState() => _PlayerPageState();
}

class _PlayerPageState extends ConsumerState<PlayerPage> {
  bool _exporting = false;

  Future<void> _export() async {
    final box = context.findRenderObject()! as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.t('Export failed', '내보내지 못했습니다');
    setState(() => _exporting = true);
    try {
      await ref.read(exporterProvider)(ref.read(playerProvider), origin);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (mounted) setState(() => _exporting = false);
  }

  /// Jumps from where the song is now, which this page does not watch.
  void _skip(Duration by) {
    final player = ref.read(playerProvider.notifier);
    player.seek(ref.read(playerProvider).position + by);
  }

  @override
  Widget build(BuildContext context) {
    // Everything but the position: playback must not rebuild the whole page.
    ref.watch(
      playerProvider.select(
        (s) => (
          s.track,
          s.playing,
          s.busy,
          s.failed,
          s.loop,
          s.savedIndex,
          s.speed,
        ),
      ),
    );
    final state = ref.read(playerProvider);
    final player = ref.read(playerProvider.notifier);
    final track = state.track;
    if (track == null) return const Scaffold();
    final loop = state.loop;
    final speed = state.speed;
    final theme = Theme.of(context);
    final pitch =
        '${track.semitones > 0 ? '+' : ''}${track.semitones} '
        '${context.t('semitones', '반음')}';

    return Scaffold(
      appBar: AppBar(
        title: Text(track.title),
        actions: [
          IconButton(
            tooltip: context.t('Saved sections', '구간 목록'),
            icon: const Icon(Icons.list),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(builder: (_) => const LoopsPage()),
            ),
          ),
          IconButton(
            tooltip: context.t('Export as WAV', 'WAV 로 내보내기'),
            icon: const Icon(Icons.ios_share),
            onPressed: _exporting || state.busy ? null : _export,
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(SlGap.s),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: context.t('Back 3 seconds', '3초 뒤로'),
              icon: const Icon(Icons.fast_rewind),
              onPressed: () => _skip(const Duration(seconds: -3)),
            ),
            const SizedBox(width: SlGap.l),
            ActionDot(
              size: 64,
              icon: state.playing ? Icons.pause : Icons.play_arrow,
              tooltip: state.playing
                  ? context.t('Pause', '일시정지')
                  : context.t('Play', '재생'),
              onPressed: player.togglePlay,
            ),
            const SizedBox(width: SlGap.l),
            IconButton(
              tooltip: context.t('Forward 3 seconds', '3초 앞으로'),
              icon: const Icon(Icons.fast_forward),
              onPressed: () => _skip(const Duration(seconds: 3)),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(SlGap.m),
          children: [
            SizedBox(
              height: SlGap.xs,
              child: state.busy || _exporting
                  ? const LinearProgressIndicator()
                  : null,
            ),
            if (state.failed)
              Text(
                context.t(
                  'This song could not be prepared. Free up some space and '
                      'try again.',
                  '곡을 준비하지 못했습니다. 저장 공간을 확보한 뒤 다시 시도하세요.',
                ),
                style: TextStyle(color: theme.colorScheme.error),
              ),
            HeroNumber(
              speed.toStringAsFixed(2),
              unit: '×',
              caption: track.semitones == 0
                  ? context.t('Original pitch', '원래 음정')
                  : pitch,
            ),
            const SizedBox(height: SlGap.m),
            const _Timeline(),
            const SizedBox(height: SlGap.m),
            Text(
              '${context.t('Speed', '속도')} ${(speed * 100).round()}%',
              style: theme.textTheme.titleMedium,
            ),
            Row(
              children: [
                IconButton(
                  tooltip: context.t('Slower', '느리게'),
                  icon: const Icon(Icons.remove),
                  onPressed: () => player.setSpeed(speed - 0.01),
                ),
                Expanded(
                  child: Slider(
                    min: 25,
                    max: 200,
                    divisions: 175,
                    label: '${(speed * 100).round()}%',
                    value: speed * 100,
                    onChanged: (v) => player.setSpeed(v / 100),
                  ),
                ),
                IconButton(
                  tooltip: context.t('Faster', '빠르게'),
                  icon: const Icon(Icons.add),
                  onPressed: () => player.setSpeed(speed + 0.01),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: SlGap.s,
              children: [
                for (final p in const [50, 75, 90, 100])
                  ChoiceChip(
                    label: Text('$p%'),
                    selected: (speed * 100).round() == p,
                    onSelected: (_) => player.setSpeed(p / 100),
                  ),
              ],
            ),
            const SizedBox(height: SlGap.m),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${context.t('Pitch', '음정')} $pitch',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: context.t('Pitch down', '음정 내리기'),
                  icon: const Icon(Icons.remove),
                  onPressed: track.semitones > -12
                      ? () => player.setSemitones(track.semitones - 1)
                      : null,
                ),
                IconButton(
                  tooltip: context.t('Original pitch', '원래 음정'),
                  icon: const Icon(Icons.restart_alt),
                  onPressed: track.semitones != 0
                      ? () => player.setSemitones(0)
                      : null,
                ),
                IconButton(
                  tooltip: context.t('Pitch up', '음정 올리기'),
                  icon: const Icon(Icons.add),
                  onPressed: track.semitones < 12
                      ? () => player.setSemitones(track.semitones + 1)
                      : null,
                ),
              ],
            ),
            const Divider(height: SlGap.xl),
            Text(
              context.t('A–B loop', 'A–B 구간 반복'),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              context.t(
                'Drag on the waveform, or set A and B while listening.',
                '파형을 끌어서 고르거나, 들으면서 A 와 B 를 누르세요.',
              ),
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: SlGap.s),
            Wrap(
              spacing: SlGap.s,
              runSpacing: SlGap.s,
              children: [
                OutlinedButton(
                  onPressed: player.markA,
                  child: Text(context.t('Set A', 'A 지정')),
                ),
                OutlinedButton(
                  onPressed: player.markB,
                  child: Text(context.t('Set B', 'B 지정')),
                ),
                if (loop != null) ...[
                  OutlinedButton(
                    onPressed: player.clearLoop,
                    child: Text(context.t('Clear', '해제')),
                  ),
                  if (state.savedIndex == null)
                    FilledButton.tonal(
                      onPressed: () async {
                        final name = await askName(
                          context,
                          context.t(
                            'Section ${track.loops.length + 1}',
                            '구간 ${track.loops.length + 1}',
                          ),
                        );
                        if (name != null) player.saveLoop(name);
                      },
                      child: Text(context.t('Save section', '구간 저장')),
                    ),
                ],
              ],
            ),
            if (loop != null)
              for (final end in const [false, true])
                Padding(
                  padding: const EdgeInsets.only(top: SlGap.s),
                  child: Wrap(
                    spacing: SlGap.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(minWidth: 90),
                        child: Text(
                          '${end ? 'B' : 'A'} '
                          '${formatTime(track.timeOf(end ? loop.end : loop.start), precise: true)}',
                        ),
                      ),
                      for (final ms in const [-100, -10, 10, 100])
                        TextButton(
                          onPressed: () => end
                              ? player.nudge(endMs: ms)
                              : player.nudge(startMs: ms),
                          child: Text('${ms > 0 ? '+' : ''}${ms / 1000}s'),
                        ),
                    ],
                  ),
                ),
            const Divider(height: SlGap.xl),
            PracticeCard(key: ValueKey(track.id)),
          ],
        ),
      ),
    );
  }
}

/// The waveform and the clock, the only parts that follow the position.
class _Timeline extends ConsumerWidget {
  const _Timeline();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (track, peaks, position, loop, pointA) = ref.watch(
      playerProvider.select(
        (s) => (s.track, s.peaks, s.position, s.loop, s.pointA),
      ),
    );
    if (track == null) return const SizedBox();
    final player = ref.read(playerProvider.notifier);
    double fraction(int frame) => frame / track.frames;
    return Column(
      children: [
        if (peaks != null)
          WaveformView(
            peaks: peaks,
            progress: fraction(track.frameOf(position)),
            selection: loop == null
                ? null
                : (fraction(loop.start), fraction(loop.end)),
            marker: pointA == null ? null : fraction(pointA),
            onSeek: (f) => player.seek(track.duration * f),
            onSelect: (a, b) => player.selectRegion(
              (a * track.frames).round(),
              (b * track.frames).round(),
            ),
          )
        else
          const SizedBox(height: 120),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: SlGap.xs),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(formatTime(position, precise: true)),
              Text(formatTime(track.duration)),
            ],
          ),
        ),
      ],
    );
  }
}
