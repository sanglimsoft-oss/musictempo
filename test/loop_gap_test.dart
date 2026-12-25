import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musictempo/app.dart';
import 'package:musictempo/audio/engine.dart';
import 'package:musictempo/audio/worker.dart';
import 'package:musictempo/data/library.dart';

class _Engine implements AudioEngine {
  final position = StreamController<Duration>.broadcast(sync: true);
  int plays = 0;
  int pauses = 0;
  final interrupted = StreamController<void>.broadcast(sync: true);

  @override
  Future<void> load(
    String path, {
    required String id,
    required String title,
    required bool looping,
    required Duration start,
  }) async {}
  @override
  void play() => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Stream<Duration> get positions => position.stream;
  @override
  Stream<bool> get playing => const Stream.empty();
  @override
  Stream<void> get interruptions => interrupted.stream;
  @override
  void dispose() {}
}

class _Inline extends Worker {
  const _Inline();

  @override
  Future<T> run<T>(T Function() task) async => task();
}

void main() {
  testWidgets('rests before a loop starts again', (tester) async {
    final dir = Directory.systemTemp.createTempSync('musictempo');
    addTearDown(() => dir.deleteSync(recursive: true));
    final engine = _Engine();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          storageProvider.overrideWith((ref) async => dir),
          engineProvider.overrideWithValue(engine),
          workerProvider.overrideWithValue(const _Inline()),
        ],
        child: const App(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Try a sample'));
    await tester.pumpAndSettle();

    final list = find.byType(Scrollable).last;
    final setB = find.text('Set B');
    await tester.scrollUntilVisible(setB, 200, scrollable: list);
    // A is the start of the song; move forward so that B is not on top of it.
    engine.position.add(const Duration(seconds: 3));
    await tester.tap(setB);
    await tester.pumpAndSettle();
    final longer = find.byTooltip('Longer pause');
    await tester.scrollUntilVisible(longer, 200, scrollable: list);
    // Each tap needs a frame, or the button still holds the old value.
    await tester.tap(longer);
    await tester.pump();
    await tester.tap(longer);
    await tester.pump();
    expect(find.text('2s'), findsOneWidget);
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    final plays = engine.plays;

    engine.position.add(const Duration(milliseconds: 2900));
    engine.position.add(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text('Starts again in 2'), findsOneWidget);
    expect(engine.plays, plays);
    await tester.pump(const Duration(seconds: 2));
    expect(engine.plays, plays + 1);
    expect(find.text('Pause between repeats'), findsOneWidget);

    // Pausing during a rest cancels it.
    engine.position.add(const Duration(milliseconds: 2900));
    engine.position.add(const Duration(milliseconds: 20));
    await tester.pump();
    await tester.tap(find.byTooltip('Pause'));
    await tester.pump(const Duration(seconds: 3));
    expect(engine.plays, plays + 1);

    // Unplugging headphones during a rest cancels it too.
    await tester.tap(find.byTooltip('Play'));
    await tester.pump();
    engine.position.add(const Duration(milliseconds: 2900));
    engine.position.add(const Duration(milliseconds: 20));
    await tester.pump();
    engine.interrupted.add(null);
    await tester.pump(const Duration(seconds: 3));
    expect(engine.plays, plays + 2);
    expect(find.byTooltip('Play'), findsOneWidget);
  });
}
