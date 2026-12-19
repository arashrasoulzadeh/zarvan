import 'dart:async';
import 'package:zarvan_core/zarvan_core.dart';
// Keep the legacy SDK import for Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('fast work completes without showing the delayed overlay', () async {
    final loading = LoadingController();

    await loading.track('Quick asset', () async {});
    await Future<void>.delayed(const Duration(milliseconds: 120));

    expect(loading.isVisible, isFalse);
    expect(loading.activeCount, 0);
    loading.dispose();
  });

  test(
    'slow concurrent tasks keep one overlay until all work completes',
    () async {
      final loading = LoadingController();
      final firstWork = Completer<void>();
      final first = loading.track('Downloading', () => firstWork.future);
      await Future<void>.delayed(const Duration(milliseconds: 120));

      expect(loading.isVisible, isTrue);
      expect(loading.label, 'Downloading');

      final secondTask = loading.begin('Preparing scene');
      firstWork.complete();
      await first;
      expect(loading.isVisible, isTrue);
      expect(loading.activeCount, 1);
      expect(loading.label, 'Preparing scene');

      secondTask.report(label: 'Decoding assets', progress: 0.75);
      expect(loading.label, 'Decoding assets');
      expect(loading.progress, 0.75);
      secondTask.finish();

      expect(loading.isVisible, isFalse);
      expect(loading.activeCount, 0);
      loading.dispose();
    },
  );

  test('publishes immutable snapshots for all active tasks', () {
    final loading = LoadingController();
    final download = loading.begin('Download assets');
    final decode = loading.begin('Decode atlas');
    decode.report(progress: 0.4);
    final decodeId = loading.tasks.last.id;

    expect(loading.tasks.map((task) => (task.label, task.progress)), [
      ('Download assets', null),
      ('Decode atlas', 0.4),
    ]);
    expect(() => loading.tasks.clear(), throwsUnsupportedError);

    download.finish();
    expect(loading.tasks, hasLength(1));
    expect(loading.tasks.single.id, decodeId);
    decode.finish();
    expect(loading.tasks, isEmpty);
    loading.dispose();
  });

  test('failed work releases its loading task', () async {
    final loading = LoadingController();

    await expectLater(
      loading.track<void>('Failing task', () async => throw StateError('bad')),
      throwsStateError,
    );

    expect(loading.activeCount, 0);
    expect(loading.isVisible, isFalse);
    loading.dispose();
  });

  testWidgets('overlay shows a centered loading label over the scene', (
    tester,
  ) async {
    final loading = LoadingController();
    final task = loading.begin('Loading scene');
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LoadingOverlay(controller: loading)),
      ),
    );

    expect(find.text('Loading scene'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    task.finish();
    loading.dispose();
  });

  testWidgets('overlay shows progress for concurrent tasks', (tester) async {
    final loading = LoadingController();
    final download = loading.begin('Downloading map');
    download.report(progress: 0.25);
    final decode = loading.begin('Preparing sprites');
    decode.report(progress: 0.8);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: LoadingOverlay(controller: loading)),
      ),
    );

    expect(find.text('Loading 2 tasks'), findsOneWidget);
    expect(find.text('Downloading map'), findsOneWidget);
    expect(find.text('Preparing sprites'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNWidgets(2));
    expect(find.byType(CircularProgressIndicator), findsNothing);

    download.finish();
    decode.finish();
    await tester.pumpWidget(const SizedBox.shrink());
    loading.dispose();
  });

  test('platform worker runs an asset operation', () async {
    final worker = createPlatformZarvanAssetWorker();
    expect(await worker.run(21, _double), 42);
  });

  testWidgets('scene switch shows loading after 100ms over the old scene', (
    tester,
  ) async {
    final gate = Completer<void>();
    final first = _LoadingScene();
    final second = _LoadingScene(gate: gate);
    final game = _LoadingGame(first);
    await tester.pumpWidget(MaterialApp(home: GameRunner(game: game)));
    await _settleGame(tester);
    expect(game.loadingController, isNotNull);
    expect(game.loadingController, same(game.network.loadingController));

    first.scenes.loadScene(second);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 99));
    expect(find.byType(LoadingOverlay), findsNothing);
    expect(find.byType(EngineView), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 2));
    expect(find.byType(LoadingOverlay), findsOneWidget);
    expect(find.text('Loading scene'), findsOneWidget);
    expect(find.byType(EngineView), findsOneWidget);

    gate.complete();
    await _settleGame(tester);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byType(LoadingOverlay), findsNothing);
    expect(first.exited, isTrue);
  });
}

int _double(int value) => value * 2;

Future<void> _settleGame(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

class _LoadingGame extends Game {
  _LoadingGame(this.scene);
  final Scene scene;

  @override
  GameConfig get config => const GameConfig(
    worldWidth: 200,
    worldHeight: 120,
    onScreenControls: OnScreenControlsMode.off,
  );

  @override
  Scene createInitialScene() => scene;
}

class _LoadingScene extends Scene {
  _LoadingScene({this.gate});
  final Completer<void>? gate;
  late SceneController scenes;
  bool exited = false;

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    this.scenes = scenes;
    final waitFor = gate;
    if (waitFor != null) await waitFor.future;
  }

  @override
  void onExit(World world) => exited = true;
}
