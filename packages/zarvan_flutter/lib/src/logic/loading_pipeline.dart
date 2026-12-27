import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/services.dart' show AssetBundle;
import 'package:zarvan_core/zarvan_core.dart' show GameState, World;

import 'game_network.dart';
import 'loading_controller.dart';
import 'scene.dart' show Scene;

typedef GameLoadStepAction =
    Future<void> Function(
      GameLoadingContext context,
      GameLoadingStepProgress progress,
    );

/// Behavior when a loading step throws an error.
enum GameLoadFailurePolicy {
  /// Fail the scene load immediately. This is the default.
  abort,

  /// Record the error and allow dependent and independent steps to continue.
  continuePipeline,
}

/// Opt-in retry behavior for idempotent loading work.
class GameLoadRetryPolicy {
  GameLoadRetryPolicy({required this.maxAttempts, this.delay = Duration.zero}) {
    if (maxAttempts < 2) {
      throw ArgumentError.value(
        maxAttempts,
        'maxAttempts',
        'Must be at least 2.',
      );
    }
    if (delay.isNegative) {
      throw ArgumentError.value(delay, 'delay', 'Must not be negative.');
    }
  }

  /// Total attempts, including the initial run.
  final int maxAttempts;

  /// Fixed wait before each retry. Defaults to no wait.
  final Duration delay;
}

/// One game- or scene-owned preparation task.
///
/// Steps with satisfied dependencies run concurrently, up to the runner's
/// configured limit. IDs must be unique across the game's and scene's steps.
class GameLoadStep {
  const GameLoadStep({
    required this.id,
    required this.label,
    required this.run,
    this.dependsOn = const [],
    this.weight = 1,
    this.failurePolicy = GameLoadFailurePolicy.abort,
    this.shouldRun,
    this.retryPolicy,
  });

  final String id;
  final String label;
  final List<String> dependsOn;

  /// Relative contribution to pipeline progress. Must be finite and positive.
  final double weight;

  /// Whether an error aborts the pipeline or is recorded while it continues.
  final GameLoadFailurePolicy failurePolicy;

  /// Optional condition evaluated after [dependsOn] complete.
  /// False marks this step skipped and counts it as completed for scheduling.
  final bool Function(GameLoadingContext context)? shouldRun;

  /// Optional retries for idempotent work. Without a policy the step runs once.
  final GameLoadRetryPolicy? retryPolicy;

  final GameLoadStepAction run;
}

/// Current lifecycle state for a loading step.
enum GameLoadStepState {
  pending,
  running,
  retrying,
  succeeded,
  failed,
  skipped,
  cancelled,
}

/// Lifecycle of the whole loading pipeline run.
enum GameLoadingRunState { idle, running, succeeded, failed, cancelled }

/// Immutable step status published by [GameLoadingPipeline].
class GameLoadingStepSnapshot {
  const GameLoadingStepSnapshot({
    required this.id,
    required this.label,
    required this.state,
    this.dependsOn = const [],
    this.weight = 1,
    this.progress = 0,
    this.attempt = 0,
    this.elapsed = Duration.zero,
    this.error,
  });

  final String id;
  final String label;
  final GameLoadStepState state;
  final List<String> dependsOn;
  final double weight;
  final double progress;
  final int attempt;
  final Duration elapsed;
  final Object? error;
}

/// Observable state for all steps in the most recent scene load.
class GameLoadingMonitor extends ChangeNotifier {
  final Map<String, GameLoadingStepSnapshot> _steps = {};
  GameLoadingRunState _state = GameLoadingRunState.idle;
  Object? _error;

  Map<String, GameLoadingStepSnapshot> get steps => Map.unmodifiable(_steps);
  GameLoadingRunState get state => _state;
  Object? get error => _error;
  int _runId = 0;

  /// Weighted progress across steps in the current scene load, from 0 to 1.
  double get weightedProgress {
    if (_steps.isEmpty) return 0;
    final totalWeight = _steps.values.fold<double>(
      0,
      (sum, step) => sum + step.weight,
    );
    if (totalWeight <= 0) return 0;
    return _steps.values.fold<double>(
          0,
          (sum, step) => sum + step.weight * step.progress,
        ) /
        totalWeight;
  }

  int get activeStepCount => _steps.values
      .where(
        (step) =>
            step.state == GameLoadStepState.running ||
            step.state == GameLoadStepState.retrying,
      )
      .length;

  void reset() {
    if (_steps.isEmpty &&
        _state == GameLoadingRunState.idle &&
        _error == null) {
      return;
    }
    _steps.clear();
    _runId++;
    _state = GameLoadingRunState.idle;
    _error = null;
    notifyListeners();
  }

  int begin() {
    final runId = ++_runId;
    _steps.clear();
    _state = GameLoadingRunState.running;
    _error = null;
    notifyListeners();
    return runId;
  }

  void complete({int? runId}) =>
      _setRunState(GameLoadingRunState.succeeded, runId: runId);

  void fail(Object error, {int? runId}) {
    if (!_isCurrentRun(runId)) return;
    _error = error;
    _setRunState(GameLoadingRunState.failed, runId: runId);
  }

  void cancel({Object? error, int? runId}) {
    if (!_isCurrentRun(runId)) return;
    _error = error;
    _setRunState(GameLoadingRunState.cancelled, runId: runId);
  }

  bool _isCurrentRun(int? runId) => runId == null || runId == _runId;

  void _setRunState(GameLoadingRunState value, {int? runId}) {
    if (!_isCurrentRun(runId)) return;
    _state = value;
    notifyListeners();
  }

  void update(GameLoadingStepSnapshot snapshot, {int? runId}) {
    if (!_isCurrentRun(runId)) return;
    _steps[snapshot.id] = snapshot;
    notifyListeners();
  }
}

/// Shared data available to preparation steps before `Scene.populate`.
class GameLoadingContext {
  GameLoadingContext({
    required this.scene,
    required this.world,
    required this.gameState,
    required this.assetBundle,
    required this.network,
    required this.cancellation,
  });

  final Scene scene;
  final World world;
  final GameState gameState;
  final AssetBundle assetBundle;
  final GameNetwork network;
  final GameLoadingCancellation cancellation;
  final Map<String, Object?> _values = {};
  final Map<String, GameLoadingStepException> _stepFailures = {};
  final Set<String> _skippedSteps = {};
  bool _restoredFromSave = false;

  /// Failed steps configured with [GameLoadFailurePolicy.continuePipeline].
  Map<String, GameLoadingStepException> get stepFailures =>
      Map.unmodifiable(_stepFailures);

  GameLoadingStepException? failureForStep(String id) => _stepFailures[id];

  /// IDs of steps skipped because their [GameLoadStep.shouldRun] was false.
  Set<String> get skippedSteps => Set.unmodifiable(_skippedSteps);

  bool wasStepSkipped(String id) => _skippedSteps.contains(id);

  /// Stores temporary output for another dependent step in this scene load.
  /// Values live only as long as this context and are not saved with the game.
  void setValue(String key, Object? value) {
    if (key.trim().isEmpty) {
      throw ArgumentError.value(key, 'key', 'Must not be empty.');
    }
    _values[key] = value;
  }

  /// Reads a value written by an earlier dependency, checking its type.
  /// Throws [StateError] when [key] is missing or contains a different type.
  T requireValue<T>(String key) {
    if (!_values.containsKey(key)) {
      throw StateError('Game loading context has no value "$key".');
    }
    final value = _values[key];
    if (value is! T) {
      throw StateError(
        'Game loading context value "$key" is ${value.runtimeType}, '
        'not $T.',
      );
    }
    return value;
  }

  bool hasValue(String key) => _values.containsKey(key);

  /// Whether a loading step restored a saved world into [world].
  bool get restoredFromSave => _restoredFromSave;

  /// Marks [world] as restored so the runner can expose this during
  /// `Scene.populate`, where game-specific systems should be installed without
  /// spawning duplicate saved entities.
  void markRestoredFromSave() => _restoredFromSave = true;
}

/// Cooperative cancellation signal for work belonging to one scene load.
///
/// The runner cancels a pending scene load when it is replaced or popped.
/// Custom steps should check [isCancelled] between chunks of work, or await
/// their own cancellable APIs, to stop promptly.
class GameLoadingCancellation {
  final Completer<void> _cancelled = Completer<void>();
  final Set<void Function()> _listeners = {};

  bool get isCancelled => _cancelled.isCompleted;
  Future<void> get whenCancelled => _cancelled.future;

  void cancel() {
    if (isCancelled) return;
    _cancelled.complete();
    for (final listener in List<void Function()>.of(_listeners)) {
      listener();
    }
    _listeners.clear();
  }

  void throwIfCancelled() {
    if (isCancelled) throw const GameLoadingCancelledException();
  }

  void Function() addCancelListener(void Function() listener) {
    if (isCancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }
}

/// Thrown when an in-progress game loading pipeline run is cancelled.
class GameLoadingCancelledException implements Exception {
  const GameLoadingCancelledException();

  @override
  String toString() => 'Game loading was cancelled.';
}

/// Progress reporter for a single step. Values are clamped to the `0, 1`
/// range; steps without incremental work can leave progress unreported.
class GameLoadingStepProgress {
  GameLoadingStepProgress(this._report);

  final void Function(double fraction) _report;

  void report(double fraction) => _report(fraction.clamp(0, 1).toDouble());
}

/// Executes a dependency graph of game preparation work.
class GameLoadingPipeline {
  const GameLoadingPipeline({required this.maxParallelSteps});

  final int maxParallelSteps;

  Future<void> run({
    required List<GameLoadStep> steps,
    required GameLoadingContext context,
    required LoadingController loadingController,
    void Function(double fraction, String label)? onProgress,
    void Function(GameLoadingStepSnapshot snapshot)? onStepUpdate,
    GameLoadingMonitor? monitor,
  }) async {
    final runId = monitor?.begin();
    try {
      await _run(
        steps: steps,
        context: context,
        loadingController: loadingController,
        onProgress: onProgress,
        onStepUpdate: (snapshot) {
          monitor?.update(snapshot, runId: runId);
          onStepUpdate?.call(snapshot);
        },
      );
      monitor?.complete(runId: runId);
    } on GameLoadingCancelledException catch (error) {
      monitor?.cancel(error: error, runId: runId);
      rethrow;
    } catch (error) {
      monitor?.fail(error, runId: runId);
      rethrow;
    }
  }

  Future<void> _run({
    required List<GameLoadStep> steps,
    required GameLoadingContext context,
    required LoadingController loadingController,
    void Function(double fraction, String label)? onProgress,
    void Function(GameLoadingStepSnapshot snapshot)? onStepUpdate,
  }) async {
    if (steps.isEmpty) return;
    if (maxParallelSteps < 1) {
      throw ArgumentError.value(
        maxParallelSteps,
        'maxParallelSteps',
        'Must be at least 1.',
      );
    }

    final pending = <String, GameLoadStep>{};
    for (final step in steps) {
      if (step.id.trim().isEmpty) {
        throw ArgumentError('Game loading step IDs cannot be empty.');
      }
      if (!step.weight.isFinite || step.weight <= 0) {
        throw ArgumentError.value(step.weight, 'weight', 'Must be positive.');
      }
      if (pending.containsKey(step.id)) {
        throw ArgumentError('Duplicate game loading step ID "${step.id}".');
      }
      pending[step.id] = step;
    }
    for (final step in steps) {
      for (final dependency in step.dependsOn) {
        if (!pending.containsKey(dependency)) {
          throw ArgumentError(
            'Step "${step.id}" depends on unknown step "$dependency".',
          );
        }
        if (dependency == step.id) {
          throw ArgumentError('Step "${step.id}" cannot depend on itself.');
        }
      }
    }

    final topological = <String>{};
    while (topological.length < pending.length) {
      final newlyReady = pending.values
          .where(
            (step) =>
                !topological.contains(step.id) &&
                step.dependsOn.every(topological.contains),
          )
          .map((step) => step.id)
          .toList(growable: false);
      if (newlyReady.isEmpty) {
        final cyclic = pending.keys
            .where((id) => !topological.contains(id))
            .join(', ');
        throw StateError(
          'Game loading steps contain a dependency cycle: $cyclic.',
        );
      }
      topological.addAll(newlyReady);
    }

    final totalWeight = steps.fold<double>(0, (sum, step) => sum + step.weight);
    final completed = <String>{};
    final progressById = <String, double>{};
    final running = <String, Future<_StepResult>>{};
    final snapshots = <String, GameLoadingStepSnapshot>{};
    final watches = <String, Stopwatch>{};

    void updateStep(
      GameLoadStep step,
      GameLoadStepState state, {
      double progress = 0,
      int attempt = 0,
      Object? error,
    }) {
      final snapshot = GameLoadingStepSnapshot(
        id: step.id,
        label: step.label,
        state: state,
        dependsOn: List.unmodifiable(step.dependsOn),
        weight: step.weight,
        progress: progress,
        attempt: attempt,
        elapsed: watches[step.id]?.elapsed ?? Duration.zero,
        error: error,
      );
      snapshots[step.id] = snapshot;
      onStepUpdate?.call(snapshot);
    }

    for (final step in steps) {
      updateStep(step, GameLoadStepState.pending);
    }

    void cancelRemainingSteps({String? exceptId}) {
      for (final step in steps) {
        if (step.id == exceptId) continue;
        final current = snapshots[step.id]!;
        if (current.state == GameLoadStepState.pending ||
            current.state == GameLoadStepState.running ||
            current.state == GameLoadStepState.retrying) {
          watches[step.id]?.stop();
          updateStep(
            step,
            GameLoadStepState.cancelled,
            progress: current.progress,
            attempt: current.attempt,
          );
        }
      }
    }

    double aggregateProgress() =>
        steps.fold<double>(
          0,
          (sum, step) => sum + step.weight * (progressById[step.id] ?? 0),
        ) /
        totalWeight;

    Future<_StepResult> start(GameLoadStep step) async {
      context.cancellation.throwIfCancelled();
      try {
        if (step.shouldRun != null && !step.shouldRun!(context)) {
          return _StepResult(step.id, skipped: true);
        }
      } catch (error, stackTrace) {
        return _StepResult(step.id, error: error, stackTrace: stackTrace);
      }
      watches[step.id] = Stopwatch()..start();
      final task = loadingController.begin(step.label);
      final removeCancellationListener = context.cancellation.addCancelListener(
        task.finish,
      );
      var active = true;
      final reporter = GameLoadingStepProgress((fraction) {
        if (!active || context.cancellation.isCancelled) return;
        progressById[step.id] = fraction;
        updateStep(
          step,
          GameLoadStepState.running,
          progress: fraction,
          attempt: snapshots[step.id]?.attempt ?? 1,
        );
        final aggregate = aggregateProgress();
        onProgress?.call(aggregate, step.label);
        task.report(label: step.label, progress: fraction);
      });
      try {
        var attempt = 0;
        while (true) {
          try {
            context.cancellation.throwIfCancelled();
            attempt++;
            updateStep(step, GameLoadStepState.running, attempt: attempt);
            await step.run(context, reporter);
            context.cancellation.throwIfCancelled();
            progressById[step.id] = 1;
            watches[step.id]?.stop();
            updateStep(
              step,
              GameLoadStepState.succeeded,
              progress: 1,
              attempt: attempt,
            );
            final aggregate = aggregateProgress();
            onProgress?.call(aggregate, step.label);
            task.report(label: step.label, progress: 1);
            return _StepResult(step.id);
          } catch (error, stackTrace) {
            final retryPolicy = step.retryPolicy;
            if (retryPolicy == null ||
                attempt >= retryPolicy.maxAttempts ||
                error is GameLoadingCancelledException) {
              watches[step.id]?.stop();
              return _StepResult(
                step.id,
                error: error,
                stackTrace: stackTrace,
                attempt: attempt,
              );
            }

            progressById[step.id] = 0;
            updateStep(
              step,
              GameLoadStepState.retrying,
              attempt: attempt,
              error: error,
            );
            final retryLabel =
                'Retrying ${step.label} ($attempt/${retryPolicy.maxAttempts - 1})';
            final aggregate = aggregateProgress();
            onProgress?.call(aggregate, retryLabel);
            task.report(label: retryLabel, progress: 0);
            if (retryPolicy.delay > Duration.zero) {
              await Future.any<void>([
                Future<void>.delayed(retryPolicy.delay),
                context.cancellation.whenCancelled,
              ]);
            }
          }
        }
      } finally {
        active = false;
        removeCancellationListener();
        task.finish();
      }
    }

    // Seed progress at zero so splash screens can show the active step before
    // it reports a more specific fraction.
    onProgress?.call(0, steps.first.label);
    while (pending.isNotEmpty || running.isNotEmpty) {
      final ready = pending.values
          .where((step) => step.dependsOn.every(completed.contains))
          .toList(growable: false);
      for (final step in ready) {
        if (running.length >= maxParallelSteps) break;
        pending.remove(step.id);
        progressById.putIfAbsent(step.id, () => 0);
        running[step.id] = start(step);
      }

      if (running.isEmpty) {
        throw StateError(
          'Game loading steps contain a dependency cycle: '
          '${pending.keys.join(', ')}.',
        );
      }

      final resultOrCancellation = await Future.any<Object>([
        ...running.values,
        context.cancellation.whenCancelled.then((_) => const _Cancelled()),
      ]);
      if (resultOrCancellation is _Cancelled) {
        cancelRemainingSteps();
        throw const GameLoadingCancelledException();
      }
      final result = resultOrCancellation as _StepResult;
      running.remove(result.id);
      final completedStep = steps.firstWhere((step) => step.id == result.id);
      if (result.skipped) {
        context._skippedSteps.add(result.id);
        updateStep(completedStep, GameLoadStepState.skipped, progress: 1);
      }
      if (result.error != null) {
        if (result.error is GameLoadingCancelledException) {
          updateStep(
            completedStep,
            GameLoadStepState.cancelled,
            attempt: result.attempt,
            error: result.error,
          );
          cancelRemainingSteps(exceptId: result.id);
          throw const GameLoadingCancelledException();
        }
        final failedStep = completedStep;
        final failure = GameLoadingStepException(
          stepId: result.id,
          label: failedStep.label,
          cause: result.error!,
        );
        if (failedStep.failurePolicy == GameLoadFailurePolicy.abort) {
          // Don't start downstream work after fatal failure. Signal running
          // siblings so cooperative steps can stop too.
          context.cancellation.cancel();
          updateStep(
            failedStep,
            GameLoadStepState.failed,
            attempt: result.attempt,
            error: result.error,
          );
          cancelRemainingSteps(exceptId: result.id);
          Error.throwWithStackTrace(
            failure,
            result.stackTrace ?? StackTrace.current,
          );
        }
        context._stepFailures[result.id] = failure;
        progressById[result.id] = 1;
        updateStep(
          failedStep,
          GameLoadStepState.failed,
          progress: 1,
          attempt: result.attempt,
          error: result.error,
        );
      }
      completed.add(result.id);
      progressById[result.id] = 1;
      final activeId = running.isEmpty ? null : running.keys.first;
      final label = activeId == null
          ? steps.firstWhere((step) => step.id == result.id).label
          : steps.firstWhere((step) => step.id == activeId).label;
      onProgress?.call(aggregateProgress(), label);
    }
    onProgress?.call(1, steps.last.label);
  }
}

/// A step failure keeps its stable ID and label for logs and diagnostics.
class GameLoadingStepException implements Exception {
  const GameLoadingStepException({
    required this.stepId,
    required this.label,
    required this.cause,
  });

  final String stepId;
  final String label;
  final Object cause;

  @override
  String toString() => 'Game loading step "$stepId" ($label) failed: $cause';
}

class _StepResult {
  const _StepResult(
    this.id, {
    this.error,
    this.stackTrace,
    this.skipped = false,
    this.attempt = 0,
  });

  final String id;
  final Object? error;
  final StackTrace? stackTrace;
  final bool skipped;
  final int attempt;
}

class _Cancelled {
  const _Cancelled();
}
