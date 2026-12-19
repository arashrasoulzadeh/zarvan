import 'dart:async';

// Keep the legacy SDK import for Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

void main() {
  test('stale loads cannot overwrite the latest monitor run', () {
    final monitor = GameLoadingMonitor();
    final oldRun = monitor.begin();
    final currentRun = monitor.begin();

    monitor.cancel(error: GameLoadingCancelledException(), runId: oldRun);
    monitor.update(
      const GameLoadingStepSnapshot(
        id: 'stale',
        label: 'Stale step',
        state: GameLoadStepState.failed,
      ),
      runId: oldRun,
    );
    monitor.complete(runId: oldRun);

    expect(monitor.state, GameLoadingRunState.running);
    expect(monitor.steps, isEmpty);
    monitor.complete(runId: currentRun);
    expect(monitor.state, GameLoadingRunState.succeeded);
    expect(monitor.error, isNull);
    monitor.dispose();
  });

  test(
    'runs independent steps concurrently and dependencies in order',
    () async {
      final started = <String>[];
      final firstGate = Completer<void>();
      final secondGate = Completer<void>();
      final dependentGate = Completer<void>();
      final loading = LoadingController(enabled: false);
      final monitor = GameLoadingMonitor();
      final pipeline = GameLoadingPipeline(maxParallelSteps: 2);
      final context = _context();
      final reportedProgress = <double>[];

      final future = pipeline.run(
        steps: [
          GameLoadStep(
            id: 'config',
            label: 'Config',
            weight: 2,
            run: (context, progress) async {
              started.add('config');
              progress.report(.5);
              await firstGate.future;
            },
          ),
          GameLoadStep(
            id: 'audio',
            label: 'Audio',
            run: (context, progress) async {
              started.add('audio');
              await secondGate.future;
            },
          ),
          GameLoadStep(
            id: 'profile',
            label: 'Profile',
            dependsOn: const ['config'],
            run: (context, progress) async {
              started.add('profile');
              await dependentGate.future;
            },
          ),
        ],
        context: context,
        loadingController: loading,
        onProgress: (fraction, label) => reportedProgress.add(fraction),
        monitor: monitor,
      );

      await Future<void>.delayed(Duration.zero);
      expect(started, ['config', 'audio']);
      firstGate.complete();
      await Future<void>.delayed(Duration.zero);
      expect(started, ['config', 'audio', 'profile']);
      dependentGate.complete();
      secondGate.complete();
      await future;
      expect(loading.activeCount, 0);
      expect(reportedProgress.last, 1);
      expect(monitor.state, GameLoadingRunState.succeeded);
      expect(monitor.error, isNull);

      context.network.dispose();
      loading.dispose();
      monitor.dispose();
    },
  );

  test(
    'a failed step stops dependent work and reports its stable ID',
    () async {
      final loading = LoadingController(enabled: false);
      final context = _context();
      final monitor = GameLoadingMonitor();
      var dependentStarted = false;

      await expectLater(
        GameLoadingPipeline(maxParallelSteps: 3).run(
          steps: [
            GameLoadStep(
              id: 'download-config',
              label: 'Download config',
              run: (context, progress) async => throw StateError('offline'),
            ),
            GameLoadStep(
              id: 'build-world',
              label: 'Build world',
              dependsOn: const ['download-config'],
              run: (context, progress) async {
                dependentStarted = true;
              },
            ),
          ],
          context: context,
          loadingController: loading,
          monitor: monitor,
        ),
        throwsA(
          isA<GameLoadingStepException>()
              .having((error) => error.stepId, 'stepId', 'download-config')
              .having((error) => error.cause, 'cause', isA<StateError>()),
        ),
      );

      expect(dependentStarted, isFalse);
      expect(loading.activeCount, 0);
      expect(monitor.state, GameLoadingRunState.failed);
      expect(monitor.error, isA<GameLoadingStepException>());
      context.network.dispose();
      loading.dispose();
      monitor.dispose();
    },
  );

  test('retry policy repeats an idempotent step until it succeeds', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    var attempts = 0;
    final snapshots = <GameLoadingStepSnapshot>[];

    await GameLoadingPipeline(maxParallelSteps: 1).run(
      steps: [
        GameLoadStep(
          id: 'fetch-manifest',
          label: 'Fetch manifest',
          retryPolicy: GameLoadRetryPolicy(
            maxAttempts: 3,
            delay: Duration.zero,
          ),
          run: (context, progress) async {
            attempts++;
            await Future<void>.delayed(const Duration(milliseconds: 2));
            if (attempts < 3) throw StateError('temporary failure');
            progress.report(1);
          },
        ),
      ],
      context: context,
      loadingController: loading,
      onStepUpdate: snapshots.add,
    );

    expect(attempts, 3);
    final retry = snapshots.firstWhere(
      (snapshot) => snapshot.state == GameLoadStepState.retrying,
    );
    expect(retry.elapsed, greaterThan(Duration.zero));
    expect(snapshots.last.state, GameLoadStepState.succeeded);
    expect(snapshots.last.elapsed, greaterThanOrEqualTo(retry.elapsed));
    expect(context.stepFailures, isEmpty);
    expect(loading.activeCount, 0);
    context.network.dispose();
    loading.dispose();
  });

  test('cancellation interrupts retry backoff', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    final firstFailure = Completer<void>();
    var attempts = 0;

    final run = GameLoadingPipeline(maxParallelSteps: 1).run(
      steps: [
        GameLoadStep(
          id: 'fetch-manifest',
          label: 'Fetch manifest',
          retryPolicy: GameLoadRetryPolicy(
            maxAttempts: 3,
            delay: const Duration(milliseconds: 100),
          ),
          run: (context, progress) async {
            attempts++;
            firstFailure.complete();
            throw StateError('temporary failure');
          },
        ),
      ],
      context: context,
      loadingController: loading,
    );
    await firstFailure.future;
    context.cancellation.cancel();

    await expectLater(run, throwsA(isA<GameLoadingCancelledException>()));
    expect(attempts, 1);
    expect(loading.activeCount, 0);
    context.network.dispose();
    loading.dispose();
  });

  test('continue policy records failure and runs dependents', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    final monitor = GameLoadingMonitor();
    var dependentObservedFailure = false;

    await GameLoadingPipeline(maxParallelSteps: 2).run(
      steps: [
        GameLoadStep(
          id: 'optional-prefetch',
          label: 'Optional prefetch',
          failurePolicy: GameLoadFailurePolicy.continuePipeline,
          run: (context, progress) async => throw StateError('offline'),
        ),
        GameLoadStep(
          id: 'load-current-level',
          label: 'Current level',
          dependsOn: const ['optional-prefetch'],
          run: (context, progress) async {
            dependentObservedFailure =
                context.failureForStep('optional-prefetch')?.cause
                    is StateError;
            progress.report(1);
          },
        ),
      ],
      context: context,
      loadingController: loading,
      monitor: monitor,
    );

    expect(dependentObservedFailure, isTrue);
    expect(context.stepFailures.keys, ['optional-prefetch']);
    expect(monitor.steps['optional-prefetch']?.state, GameLoadStepState.failed);
    expect(
      monitor.steps['load-current-level']?.state,
      GameLoadStepState.succeeded,
    );
    expect(monitor.state, GameLoadingRunState.succeeded);
    expect(loading.activeCount, 0);
    context.network.dispose();
    loading.dispose();
    monitor.dispose();
  });

  test('dependent steps can read typed values from earlier steps', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    var received = '';

    await GameLoadingPipeline(maxParallelSteps: 2).run(
      steps: [
        GameLoadStep(
          id: 'remote-config',
          label: 'Remote config',
          run: (context, progress) async {
            context.setValue('endpoint', 'https://cdn.example/game');
            progress.report(1);
          },
        ),
        GameLoadStep(
          id: 'download-level',
          label: 'Level',
          dependsOn: const ['remote-config'],
          run: (context, progress) async {
            received = context.requireValue<String>('endpoint');
            progress.report(1);
          },
        ),
      ],
      context: context,
      loadingController: loading,
    );

    expect(received, 'https://cdn.example/game');
    expect(context.hasValue('endpoint'), isTrue);
    expect(() => context.requireValue<int>('endpoint'), throwsStateError);
    expect(() => context.requireValue<String>('missing'), throwsStateError);
    context.network.dispose();
    loading.dispose();
  });

  test('conditions skip steps after their dependencies complete', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    final monitor = GameLoadingMonitor();
    var conditionalRan = false;
    var followingStepRan = false;

    await GameLoadingPipeline(maxParallelSteps: 2).run(
      steps: [
        GameLoadStep(
          id: 'config',
          label: 'Config',
          run: (context, progress) async {
            context.setValue('dlcEnabled', false);
            progress.report(1);
          },
        ),
        GameLoadStep(
          id: 'download-dlc',
          label: 'Optional DLC',
          dependsOn: const ['config'],
          shouldRun: (context) => context.requireValue<bool>('dlcEnabled'),
          run: (context, progress) async {
            conditionalRan = true;
          },
        ),
        GameLoadStep(
          id: 'load-core-level',
          label: 'Core level',
          dependsOn: const ['download-dlc'],
          run: (context, progress) async {
            followingStepRan = true;
            progress.report(1);
          },
        ),
      ],
      context: context,
      loadingController: loading,
      monitor: monitor,
    );

    expect(conditionalRan, isFalse);
    expect(followingStepRan, isTrue);
    expect(context.wasStepSkipped('download-dlc'), isTrue);
    expect(context.skippedSteps, {'download-dlc'});
    expect(monitor.steps['download-dlc']?.state, GameLoadStepState.skipped);
    expect(loading.activeCount, 0);
    context.network.dispose();
    loading.dispose();
    monitor.dispose();
  });

  test('rejects a dependency cycle before running any step', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    var ran = false;

    await expectLater(
      GameLoadingPipeline(maxParallelSteps: 2).run(
        steps: [
          GameLoadStep(
            id: 'a',
            label: 'A',
            dependsOn: const ['b'],
            run: (context, progress) async {
              ran = true;
            },
          ),
          GameLoadStep(
            id: 'b',
            label: 'B',
            dependsOn: const ['a'],
            run: (context, progress) async {
              ran = true;
            },
          ),
        ],
        context: context,
        loadingController: loading,
      ),
      throwsStateError,
    );
    expect(ran, isFalse);

    context.network.dispose();
    loading.dispose();
  });

  test('cancelling a load releases its loading task', () async {
    final loading = LoadingController(enabled: false);
    final context = _context();
    final started = Completer<void>();
    final monitor = GameLoadingMonitor();
    final run = GameLoadingPipeline(maxParallelSteps: 1).run(
      steps: [
        GameLoadStep(
          id: 'remote-data',
          label: 'Remote data',
          run: (context, progress) async {
            started.complete();
            await context.cancellation.whenCancelled;
            context.cancellation.throwIfCancelled();
          },
        ),
      ],
      context: context,
      loadingController: loading,
      monitor: monitor,
    );
    await started.future;
    context.cancellation.cancel();

    await expectLater(run, throwsA(isA<GameLoadingCancelledException>()));
    expect(loading.activeCount, 0);
    expect(monitor.steps['remote-data']?.state, GameLoadStepState.cancelled);
    expect(monitor.state, GameLoadingRunState.cancelled);
    context.network.dispose();
    loading.dispose();
    monitor.dispose();
  });

  testWidgets('GameRunner runs game and scene steps before populate', (
    tester,
  ) async {
    final order = <String>[];
    final scene = _PipelineScene(order);
    final game = _PipelineGame(scene, order);

    await tester.pumpWidget(MaterialApp(home: GameRunner(game: game)));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }

    expect(order, ['game-step', 'scene-step', 'populate']);
    expect(game.loadingMonitor.steps.keys, ['game', 'scene']);
    expect(game.loadingMonitor.state, GameLoadingRunState.succeeded);
    expect(
      game.loadingMonitor.steps.values.map((step) => step.state),
      everyElement(GameLoadStepState.succeeded),
    );
    expect(game.loadingMonitor.steps['scene']?.dependsOn, ['game']);
    expect(game.loadingMonitor.weightedProgress, 1);
    expect(game.loadingMonitor.activeStepCount, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    game.loadingMonitor.dispose();
  });

  testWidgets('monitor stays running through scene population', (tester) async {
    final started = Completer<void>();
    final continuePopulate = Completer<void>();
    final scene = _GatedPipelineScene([], started, continuePopulate);
    final game = _PipelineGame(scene, []);

    await tester.pumpWidget(MaterialApp(home: GameRunner(game: game)));
    await started.future;
    expect(game.loadingMonitor.state, GameLoadingRunState.running);

    continuePopulate.complete();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(game.loadingMonitor.state, GameLoadingRunState.succeeded);

    await tester.pumpWidget(const SizedBox.shrink());
    game.loadingMonitor.dispose();
  });
}

GameLoadingContext _context() {
  final scene = _PipelineScene([]);
  final game = _PipelineGame(scene, []);
  return GameLoadingContext(
    scene: scene,
    world: World(width: 20, height: 20),
    gameState: GameState(),
    assetBundle: rootBundle,
    network: game.network,
    cancellation: GameLoadingCancellation(),
  );
}

class _PipelineGame extends Game {
  _PipelineGame(this.scene, this.order);

  final _PipelineScene scene;
  final List<String> order;

  @override
  GameConfig get config => const GameConfig(
    worldWidth: 100,
    worldHeight: 100,
    onScreenControls: OnScreenControlsMode.off,
  );

  @override
  Scene createInitialScene() => scene;

  @override
  List<GameLoadStep> loadingSteps(Scene scene) => [
    GameLoadStep(
      id: 'game',
      label: 'Game data',
      run: (context, progress) async => order.add('game-step'),
    ),
  ];
}

class _PipelineScene extends Scene {
  _PipelineScene(this.order);

  final List<String> order;

  @override
  List<GameLoadStep> get loadingSteps => [
    GameLoadStep(
      id: 'scene',
      label: 'Scene data',
      dependsOn: const ['game'],
      run: (context, progress) async => order.add('scene-step'),
    ),
  ];

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    order.add('populate');
  }
}

class _GatedPipelineScene extends _PipelineScene {
  _GatedPipelineScene(List<String> order, this.started, this.continuePopulate)
    : super(order);

  final Completer<void> started;
  final Completer<void> continuePopulate;

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    started.complete();
    await continuePopulate.future;
  }
}
