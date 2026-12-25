import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// The one audio player of the app. Tests replace it with a fake.
abstract class AudioEngine {
  Future<void> load(
    String path, {
    required String id,
    required String title,
    required bool looping,
    required Duration start,
  });
  void play();
  Future<void> pause();
  Future<void> seek(Duration position);

  /// Changes the tempo and keeps the pitch.
  Future<void> setSpeed(double speed);
  Stream<Duration> get positions;
  Stream<bool> get playing;
  void dispose();
}

class JustAudioEngine implements AudioEngine {
  JustAudioEngine() {
    _player.processingStateStream.listen((state) async {
      if (state != ProcessingState.completed) return;
      await _player.pause();
      await _player.seek(Duration.zero);
    });
  }

  final _player = AudioPlayer();

  @override
  Future<void> load(
    String path, {
    required String id,
    required String title,
    required bool looping,
    required Duration start,
  }) async {
    await _player.setLoopMode(looping ? LoopMode.one : LoopMode.off);
    await _player.setAudioSource(
      AudioSource.file(
        path,
        tag: MediaItem(id: id, title: title),
      ),
      initialPosition: start,
    );
  }

  @override
  void play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> setSpeed(double speed) => _player.setSpeed(speed);

  @override
  Stream<Duration> get positions => _player.createPositionStream(
    minPeriod: const Duration(milliseconds: 30),
    maxPeriod: const Duration(milliseconds: 100),
  );

  @override
  Stream<bool> get playing => _player.playingStream;

  @override
  void dispose() => _player.dispose();
}

final engineProvider = Provider<AudioEngine>((ref) {
  final engine = JustAudioEngine();
  ref.onDispose(engine.dispose);
  return engine;
});
