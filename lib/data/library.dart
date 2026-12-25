import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../audio/wav_file.dart';
import '../audio/worker.dart';
import 'track.dart';

/// The app's private folder. Tests override it.
final storageProvider = FutureProvider<Directory>(
  (ref) => getApplicationSupportDirectory(),
);

final libraryProvider = AsyncNotifierProvider<Library, List<Track>>(
  Library.new,
);

/// The imported songs, kept as a JSON index next to their WAV copies.
class Library extends AsyncNotifier<List<Track>> {
  late Directory _dir;

  File get _index => File('${_dir.path}/library.json');

  String audioPath(String id) => '${_dir.path}/$id.wav';

  String pitchedPath(String id, int semitones) =>
      '${_dir.path}/${id}_pitch$semitones.wav';

  String loopPath(String id, int serial) =>
      '${_dir.path}/${id}_loop$serial.wav';

  @override
  Future<List<Track>> build() async {
    _dir = await ref.watch(storageProvider.future);
    if (!_index.existsSync()) return const [];
    final List<Object?> items;
    try {
      items = jsonDecode(_index.readAsStringSync()) as List<Object?>;
    } catch (_) {
      // Keep the unreadable file for recovery instead of overwriting it.
      _index.renameSync('${_index.path}.broken');
      return const [];
    }
    final tracks = <Track>[];
    for (final item in items) {
      try {
        tracks.add(Track.fromJson(item! as Map<String, Object?>));
      } catch (_) {
        // One damaged entry must not hide the other songs.
        _index.copySync('${_index.path}.broken');
      }
    }
    return tracks;
  }

  void _write(List<Track> tracks) {
    final temp = File('${_index.path}.tmp')
      ..writeAsStringSync(jsonEncode([for (final t in tracks) t.toJson()]));
    temp.renameSync(_index.path);
    state = AsyncData(tracks);
  }

  String _newId() => 't${DateTime.now().microsecondsSinceEpoch}';

  /// Copies [source] into the app folder as WAV and lists it.
  Future<Track> import(String source, String title) async {
    await future;
    final id = _newId();
    try {
      await ref.read(decoderProvider)(source, audioPath(id));
      return await _add(id, title);
    } catch (_) {
      _delete(File(audioPath(id)));
      rethrow;
    }
  }

  /// Adds the tune the app synthesizes itself.
  Future<Track> addSample(String title) async {
    await future;
    final id = _newId();
    writeSampleTune(audioPath(id));
    return _add(id, title);
  }

  Future<Track> _add(String id, String title) async {
    final audio = await analyzeInWorker(
      ref.read(workerProvider),
      audioPath(id),
    );
    if (audio.frames < audio.sampleRate) {
      throw const FormatException('shorter than one second');
    }
    final track = Track(
      id: id,
      title: title,
      sampleRate: audio.sampleRate,
      frames: audio.frames,
    );
    _write([track, ...state.requireValue]);
    return track;
  }

  /// Saves changed settings; a track deleted meanwhile stays deleted.
  void save(Track track) => _write([
    for (final t in state.requireValue) t.id == track.id ? track : t,
  ]);

  void remove(String id) {
    _write([
      for (final t in state.requireValue)
        if (t.id != id) t,
    ]);
    deleteRendered(id);
    _delete(File(audioPath(id)));
  }

  /// Deletes pitched and looped copies, except the ones in [keep].
  void deleteRendered(String id, {Set<String> keep = const {}}) {
    for (final file in _dir.listSync().whereType<File>()) {
      final name = file.uri.pathSegments.last;
      if (name.startsWith('${id}_') && !keep.contains(file.path)) {
        _delete(file);
      }
    }
  }

  void _delete(File file) {
    if (file.existsSync()) file.deleteSync();
  }
}
