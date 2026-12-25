// Walks through the main screens with made-up data. To save them for the README:
// SHOTS=1 flutter test test/readme
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musictempo/app.dart';
import 'package:musictempo/audio/engine.dart';
import 'package:musictempo/audio/wav_file.dart';
import 'package:musictempo/audio/worker.dart';
import 'package:musictempo/data/library.dart';

import 'shot.dart';

class _Engine implements AudioEngine {
  double speed = 1;
  bool looping = false;

  @override
  Future<void> load(
    String path, {
    required String id,
    required String title,
    required bool looping,
    required Duration start,
  }) async => this.looping = looping;
  @override
  void play() {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async => this.speed = speed;
  @override
  Stream<Duration> get positions => const Stream.empty();
  @override
  Stream<bool> get playing => const Stream.empty();
  @override
  Stream<void> get interruptions => const Stream.empty();
  @override
  void dispose() {}
}

class _Inline extends Worker {
  const _Inline();

  @override
  Future<T> run<T>(T Function() task) async => task();
}

Map<String, Object?> _entry(String id, String title, double speed) => {
  'id': id,
  'title': title,
  'sampleRate': 44100,
  'frames': 352800,
  'speed': speed,
  'semitones': 0,
  'loops': {
    'version': 1,
    'sampleRate': 44100,
    'regions': [
      {'version': 1, 'start': 44100, 'end': 176400, 'name': 'Opening run'},
      {'version': 1, 'start': 176400, 'end': 308700, 'name': 'Way back down'},
    ],
  },
  'ramp': null,
};

/// Eight seconds of plucked notes, so the waveform rises and falls.
void _writeTune(String path) {
  const rate = 44100;
  final writer = WavWriter(path, sampleRate: rate, channels: 1);
  for (var note = 0; note < 16; note++) {
    final hz = 220 * math.pow(2, [0, 2, 4, 5, 7, 9, 11, 12][note % 8] / 12);
    final loud = [0.9, 0.45, 0.65, 0.35][note % 4];
    writer.add(
      Float32List.fromList([
        for (var i = 0; i < rate ~/ 2; i++)
          loud * math.exp(-i / 6000) * math.sin(2 * math.pi * hz * i / rate),
      ]),
    );
  }
  writer.close();
}

void main() {
  setUpAll(loadShotFonts);

  testWidgets('screenshots', (tester) async {
    usePhone(tester);
    tester.platformDispatcher.localesTestValue = [const Locale('en')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final dir = Directory.systemTemp.createTempSync('tempo_shot');
    addTearDown(() => dir.deleteSync(recursive: true));
    for (final id in ['a', 'b', 'c']) {
      _writeTune('${dir.path}/$id.wav');
    }
    File('${dir.path}/library.json').writeAsStringSync(
      jsonEncode([
        _entry('a', 'Morning scales', 0.65),
        _entry('b', 'Waltz practice', 0.8),
        _entry('c', 'Band rehearsal take 2', 1.0),
      ]),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => dir),
          engineProvider.overrideWithValue(_Engine()),
          workerProvider.overrideWithValue(const _Inline()),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    await saveShot(tester, 'home');

    await tester.tap(find.text('Morning scales'));
    await tester.pumpAndSettle();
    await saveShot(tester, 'player');

    await tester.tap(find.byTooltip('Saved sections'));
    await tester.pumpAndSettle();
    await saveShot(tester, 'sections');
  });
}
