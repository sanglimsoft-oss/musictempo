import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sanglimsoft_design/sanglimsoft_design.dart';

import '../../core/app_info.dart';
import '../../core/strings.dart';
import '../../data/library.dart';
import '../../data/track.dart';
import '../player/player_controller.dart';
import '../player/player_page.dart';
import '../settings/settings_page.dart';

const _audioTypes = XTypeGroup(
  label: 'audio',
  extensions: ['mp3', 'm4a', 'wav', 'flac'],
  mimeTypes: ['audio/*'],
  uniformTypeIdentifiers: ['public.audio'],
);

/// A chosen file and the name it had.
typedef PickedSong = ({String path, String name});

final songPickerProvider = Provider<Future<PickedSong?> Function()>(
  (ref) => () async {
    final file = await openFile(acceptedTypeGroups: const [_audioTypes]);
    return file == null ? null : (path: file.path, name: file.name);
  },
);

/// My songs.
class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  bool _importing = false;

  Future<void> _add(Future<Track?> Function() make) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = context.t(
      'Could not open this file. DRM-protected and damaged files are not '
          'supported.',
      '이 파일을 열 수 없습니다. DRM 이 걸렸거나 손상된 파일은 지원하지 않습니다.',
    );
    setState(() => _importing = true);
    try {
      final track = await make();
      if (track != null && mounted) _open(track);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(failed)));
    }
    if (mounted) setState(() => _importing = false);
  }

  Future<Track?> _import() async {
    final song = await ref.read(songPickerProvider)();
    if (song == null) return null;
    final dot = song.name.lastIndexOf('.');
    return ref
        .read(libraryProvider.notifier)
        .import(song.path, dot > 0 ? song.name.substring(0, dot) : song.name);
  }

  void _open(Track track) {
    ref.read(playerProvider.notifier).open(track);
    _showPlayer();
  }

  void _showPlayer() => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => const PlayerPage()),
  );

  Future<void> _delete(Track track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.t('Delete this song?', '이 곡을 삭제할까요?')),
        content: Text(
          context.t(
            '"${track.title}" and its saved sections are removed from the app. '
                'Your original file stays.',
            '"${track.title}" 곡과 저장한 구간이 앱에서 지워집니다. 원본 파일은 남습니다.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.t('Cancel', '취소')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Delete', '삭제')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (ref.read(playerProvider).track?.id == track.id) {
      await ref.read(playerProvider.notifier).close();
      if (!mounted) return;
    }
    ref.read(libraryProvider.notifier).remove(track.id);
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(libraryProvider);
    final (current, playing) = ref.watch(
      playerProvider.select((s) => (s.track, s.playing)),
    );
    final sampleName = context.t('Practice scale', '연습용 음계');
    void addSample() =>
        _add(() => ref.read(libraryProvider.notifier).addSample(sampleName));
    final tracks = library.value;
    final add = _importing ? null : () => _add(_import);
    final addLabel = context.t('Add song', '곡 추가');

    return Scaffold(
      appBar: AppBar(
        title: Text(context.t(AppInfo.nameEn, AppInfo.nameKo)),
        actions: [
          IconButton(
            tooltip: context.t('Settings', '설정'),
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsPage()),
            ),
          ),
        ],
        bottom: _importing
            ? const PreferredSize(
                preferredSize: Size.fromHeight(SlGap.xs),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      bottomNavigationBar: tracks == null
          ? null
          : current == null
          ? ActionDock(
              action: ActionDot(
                icon: Icons.add,
                tooltip: addLabel,
                onPressed: add,
              ),
              title: addLabel,
              caption: 'mp3 · m4a · wav · flac',
              onTap: add,
            )
          : ActionDock(
              action: ActionDot(
                icon: playing ? Icons.pause : Icons.play_arrow,
                tooltip: playing
                    ? context.t('Pause', '일시정지')
                    : context.t('Play', '재생'),
                onPressed: ref.read(playerProvider.notifier).togglePlay,
              ),
              title: current.title,
              caption: formatTime(current.duration),
              onTap: _showPlayer,
              trailing: IconButton(
                tooltip: addLabel,
                icon: const Icon(Icons.add),
                onPressed: add,
              ),
            ),
      body: tracks == null
          ? Center(
              child: library.hasError
                  ? Text(context.t('Could not load', '불러오지 못했습니다'))
                  : const CircularProgressIndicator(),
            )
          : tracks.isEmpty
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(SlGap.l),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      context.t(
                        'Slow down your music and repeat the hard parts.',
                        '음악을 느리게 틀고 어려운 구간을 반복하세요.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: SlGap.m),
                    TextButton(
                      onPressed: _importing ? null : addSample,
                      child: Text(context.t('Try a sample', '예시 곡으로 해 보기')),
                    ),
                  ],
                ),
              ),
            )
          : GridView.builder(
              padding: const EdgeInsets.all(SlGap.m),
              gridDelegate: tileGrid(context, captions: true),
              itemCount: tracks.length,
              itemBuilder: (context, i) {
                final track = tracks[i];
                final selected = current?.id == track.id;
                final colors = Theme.of(context).colorScheme;
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    SlTile(
                      label: track.title,
                      icon: Icons.music_note,
                      caption:
                          '${formatTime(track.duration)} · '
                          '${(track.speed * 100).round()}%',
                      selected: selected,
                      onTap: () => _open(track),
                    ),
                    Positioned(
                      top: 0,
                      right: 0,
                      child: IconButton(
                        tooltip: context.t('Delete', '삭제'),
                        icon: const Icon(Icons.delete_outline),
                        color: selected
                            ? colors.onPrimary
                            : colors.onSurfaceVariant,
                        onPressed: () => _delete(track),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
