import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      floatingActionButton: tracks == null || tracks.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: _importing ? null : () => _add(_import),
              icon: const Icon(Icons.add),
              label: Text(context.t('Add song', '곡 추가')),
            ),
      bottomNavigationBar: current == null
          ? null
          : SafeArea(
              child: ListTile(
                tileColor: Theme.of(context).colorScheme.surfaceContainerHigh,
                title: Text(
                  current.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: playing
                      ? context.t('Pause', '일시정지')
                      : context.t('Play', '재생'),
                  icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                  onPressed: ref.read(playerProvider.notifier).togglePlay,
                ),
                onTap: _showPlayer,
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
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.library_music_outlined, size: 48),
                    const SizedBox(height: 16),
                    Text(
                      context.t(
                        'Open a music file from your device (mp3, m4a, wav, '
                            'flac). Slow it down, change the key and repeat '
                            'the hard parts.',
                        '기기에 있는 음악 파일(mp3, m4a, wav, flac)을 열어 '
                            '느리게 틀고, 음정을 바꾸고, 어려운 구간을 반복하세요.',
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 24),
                    FilledButton.icon(
                      onPressed: _importing ? null : () => _add(_import),
                      icon: const Icon(Icons.add),
                      label: Text(context.t('Add song', '곡 추가')),
                    ),
                    TextButton(
                      onPressed: _importing ? null : addSample,
                      child: Text(context.t('Try a sample', '예시 곡으로 해 보기')),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.only(bottom: 88),
              children: [
                for (final track in tracks)
                  ListTile(
                    selected: current?.id == track.id,
                    title: Text(
                      track.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${formatTime(track.duration)} · '
                      '${(track.speed * 100).round()}%',
                    ),
                    onTap: () => _open(track),
                    trailing: IconButton(
                      tooltip: context.t('Delete', '삭제'),
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => _delete(track),
                    ),
                  ),
              ],
            ),
    );
  }
}
