import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musictempo/app.dart';
import 'package:musictempo/audio/engine.dart';
import 'package:musictempo/audio/wav_file.dart';
import 'package:musictempo/audio/worker.dart';
import 'package:musictempo/data/library.dart';
import 'package:musictempo/features/player/player_controller.dart';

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

void main() {
  late Directory dir;
  late _Engine engine;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('musictempo');
    engine = _Engine();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Widget app() => ProviderScope(
    overrides: [
      storageProvider.overrideWith((ref) async => dir),
      engineProvider.overrideWithValue(engine),
      workerProvider.overrideWithValue(const _Inline()),
    ],
    child: const App(),
  );

  for (final locale in ['en', 'ko']) {
    testWidgets('sample song, loop and save on a small screen ($locale)', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.localesTestValue = [Locale(locale)];
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      String t(String en, String ko) => locale == 'ko' ? ko : en;

      await tester.pumpWidget(app());
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('Try a sample', '예시 곡으로 해 보기')));
      await tester.pumpAndSettle();
      expect(find.text(t('Practice scale', '연습용 음계')), findsWidgets);

      final list = find.byType(Scrollable).last;
      await tester.scrollUntilVisible(find.text('50%'), 200, scrollable: list);
      await tester.tap(find.text('50%'));
      await tester.pumpAndSettle();
      expect(engine.speed, 0.5);

      final setB = find.text(t('Set B', 'B 지정'));
      await tester.scrollUntilVisible(setB, 200, scrollable: list);
      await tester.tap(setB);
      await tester.pumpAndSettle();
      expect(engine.looping, isTrue);

      final save = find.text(t('Save section', '구간 저장'));
      await tester.scrollUntilVisible(save, 200, scrollable: list);
      await tester.tap(save);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('Save', '저장')));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text(t('Repetitions per step', '단계당 반복')),
        200,
        scrollable: list,
      );
      await tester.tap(find.byTooltip(t('Saved sections', '구간 목록')));
      await tester.pumpAndSettle();
      expect(find.text(t('Section 1', '구간 1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  Map<String, Object?> entry(String id, String title) => {
    'id': id,
    'title': title,
    'sampleRate': 44100,
    'frames': 352800,
    'speed': 0.65,
    'semitones': 0,
    'loops': {
      'version': 1,
      'sampleRate': 44100,
      'regions': [
        {'version': 1, 'start': 0, 'end': 44100, 'name': 'Bridge ' * 8},
      ],
    },
    'ramp': null,
  };

  testWidgets('a restart restores songs next to a damaged entry', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final title = 'A very long song title ' * 6;
    writeSampleTune('${dir.path}/a.wav');
    File('${dir.path}/library.json').writeAsStringSync(
      jsonEncode([
        entry('a', title),
        {...entry('b', 'Damaged'), 'sampleRate': 0},
      ]),
    );

    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text('Damaged'), findsNothing);
    expect(File('${dir.path}/library.json.broken').existsSync(), isTrue);
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    expect(engine.speed, 0.65);
    await tester.tap(find.byTooltip('Saved sections'));
    await tester.pumpAndSettle();
    expect(find.text('Bridge ' * 8), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('pitch shifted and loop copies keep their length', () {
    final source = '${dir.path}/a.wav';
    writeSampleTune(source);
    final frames = analyzeWav(source).frames;
    renderWav(source, '${dir.path}/b.wav', semitones: 3);
    expect(analyzeWav('${dir.path}/b.wav').frames, frames);
    renderWav(source, '${dir.path}/c.wav', speed: 0.5);
    expect(analyzeWav('${dir.path}/c.wav').frames, frames * 2);
    renderLoopWav(source, '${dir.path}/d.wav', 1000, 45000);
    expect(analyzeWav('${dir.path}/d.wav').frames, 44000);
  });

  test('a loop wrap is a jump back over half the section', () {
    const length = Duration(seconds: 2);
    const late = Duration(milliseconds: 1900);
    expect(loopWrapped(late, const Duration(milliseconds: 50), length), isTrue);
    expect(
      loopWrapped(late, const Duration(milliseconds: 1800), length),
      isFalse,
    );
  });
}
