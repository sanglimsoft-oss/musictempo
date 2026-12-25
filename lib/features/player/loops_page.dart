import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/strings.dart';
import 'dialogs.dart';
import 'player_controller.dart';

/// The saved sections of the open song.
class LoopsPage extends ConsumerWidget {
  const LoopsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(
      playerProvider.select((s) => (s.track, s.savedIndex)),
    );
    final track = state.$1;
    final player = ref.read(playerProvider.notifier);
    final loops = track?.loops ?? const [];
    return Scaffold(
      appBar: AppBar(title: Text(context.t('Saved sections', '구간 목록'))),
      body: loops.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(SlGap.l),
                child: Text(
                  context.t(
                    'No saved sections. Choose a section in the player and '
                        'save it.',
                    '저장한 구간이 없습니다. 플레이어에서 구간을 고른 뒤 저장하세요.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(SlGap.m),
              itemCount: loops.length,
              separatorBuilder: (_, _) => const SizedBox(height: SlGap.s),
              itemBuilder: (context, i) => Card(
                color: state.$2 == i
                    ? Theme.of(context).colorScheme.primary
                    : null,
                child: ListTile(
                  selected: state.$2 == i,
                  selectedColor: Theme.of(context).colorScheme.onPrimary,
                  title: Text(loops[i].name),
                  subtitle: Text(
                    '${formatTime(track!.timeOf(loops[i].start), precise: true)}'
                    ' – '
                    '${formatTime(track.timeOf(loops[i].end), precise: true)}',
                  ),
                  onTap: () {
                    player.playSaved(i);
                    Navigator.pop(context);
                  },
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: context.t('Rename', '이름 바꾸기'),
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final name = await askName(context, loops[i].name);
                          if (name != null) player.renameLoop(i, name);
                        },
                      ),
                      IconButton(
                        tooltip: context.t('Delete', '삭제'),
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () => player.deleteLoop(i),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
