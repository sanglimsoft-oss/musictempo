import 'dart:io';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../audio/worker.dart';
import '../../data/library.dart';
import 'player_controller.dart';

/// Renders the song, or the looped section, at the current speed and pitch and
/// hands the WAV file to the system share sheet.
typedef Exporter = Future<void> Function(PlayerState state, Rect origin);

final exporterProvider = Provider<Exporter>(
  (ref) => (state, origin) async {
    final track = state.track!;
    final worker = ref.read(workerProvider);
    final temp = await getTemporaryDirectory();
    final folder = Directory('${temp.path}/export');
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    folder.createSync(recursive: true);
    var source = ref.read(libraryProvider.notifier).audioPath(track.id);
    final loop = state.loop;
    if (loop != null) {
      final clip = '${folder.path}/section.tmp';
      await loopInWorker(worker, source, clip, loop.start, loop.end);
      source = clip;
    }
    final target = '${folder.path}/${exportName(state)}';
    await renderInWorker(
      worker,
      source,
      target,
      speed: state.speed,
      semitones: track.semitones.toDouble(),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(target, mimeType: 'audio/wav')],
        sharePositionOrigin: origin,
      ),
    );
  },
);

String exportName(PlayerState state) {
  final track = state.track!;
  var title = track.title.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  // Cut by code point so that an emoji is never split in half.
  title = String.fromCharCodes(title.runes.take(40));
  final pitch = track.semitones > 0 ? '+${track.semitones}' : track.semitones;
  return '${title}_${(state.speed * 100).round()}pct_$pitch.wav';
}
