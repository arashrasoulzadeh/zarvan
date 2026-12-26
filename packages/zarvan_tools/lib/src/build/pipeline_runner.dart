import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pipeline_config.dart';
import 'pipeline_artifact_store.dart';
import 'pipeline_cache.dart';
import 'pipeline_event.dart';
import 'pipeline_diagnostic.dart';

typedef PipelineEventSink = void Function(PipelineEvent event);

/// Executes one registered kind of pipeline step.
abstract interface class PipelineStepHandler {
  /// Configuration name used by a step's `uses` field.
  String get type;

  /// Runs `context.step` and returns outputs for downstream steps.
  Future<StepResult> run(PipelineStepContext context);
}

/// A one-shot cancellation request shared by a pipeline and its handlers.
/// Cancellation is cooperative: the runner waits for active handlers to stop
/// before returning or releasing their resources.
class PipelineCancellation {
  final _cancelled = Completer<void>();
  final _listeners = <void Function()>{};

  /// Whether cancellation has been requested.
  bool get isCancelled => _cancelled.isCompleted;

  /// Completes when cancellation is requested.
  Future<void> get whenCancelled => _cancelled.future;

  /// Requests cancellation. Repeated requests are harmless.
  void cancel() {
    if (isCancelled) return;
    _cancelled.complete();
    for (final listener in _listeners.toList()) {
      listener();
    }
    _listeners.clear();
  }

  void Function() _listen(void Function() listener) {
    if (isCancelled) {
      listener();
      return () {};
    }
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// Stops cooperative work at a safe checkpoint.
  void throwIfCancelled() {
    if (isCancelled) throw const PipelineCancelledException();
  }
}

/// Indicates that a step stopped in response to a cancellation request.
class PipelineCancelledException implements Exception {
  const PipelineCancelledException();

  @override
  String toString() => 'Pipeline cancelled.';
}

/// Runtime context and event emitter passed to a step handler.
class PipelineStepContext {
  /// Creates a context for one step execution.
  PipelineStepContext({
    required this.projectDirectory,
    required this.step,
    required this.dependencyOutputs,
    required this.emit,
    PipelineCancellation? cancellation,
    this.attempt = 1,
    this.secrets = const {},
  }) : cancellation = cancellation ?? PipelineCancellation();

  /// Root directory of the game project.
  final String projectDirectory;

  /// Configured step and its handler options.
  final PipelineStepConfig step;

  /// Outputs from the step's direct dependencies.
  final Map<String, Map<String, Object?>> dependencyOutputs;

  /// Event sink for progress, logs, and future artifact notifications.
  final PipelineEventSink emit;

  /// Cancellation request for this handler, including its optional deadline.
  final PipelineCancellation cancellation;

  /// One-based handler attempt number, for idempotent retry-aware handlers.
  final int attempt;

  /// Values explicitly resolved from the host environment for trusted handlers.
  final Map<String, String> secrets;

  /// Returns a declared secret or fails without exposing its value.
  String secret(String alias) =>
      secrets[alias] ??
      (throw FormatException('Secret "$alias" is unavailable.'));

  /// Emits one plain log line for the current step.
  void log(String message) => emit(
    PipelineEvent(
      kind: PipelineEventKind.stepLog,
      stepId: step.id,
      timestamp: DateTime.now().toUtc(),
      message: message,
    ),
  );

  /// Emits progress for the current step; [fraction] must be from zero to one.
  void reportProgress(double fraction, [String? message]) {
    if (fraction < 0 || fraction > 1) {
      throw RangeError.range(fraction, 0, 1, 'fraction');
    }
    emit(
      PipelineEvent(
        kind: PipelineEventKind.stepProgress,
        stepId: step.id,
        timestamp: DateTime.now().toUtc(),
        progress: fraction,
        message: message,
      ),
    );
  }
}

/// A read-only description of the local pipeline executor and its configuration.
/// Handler registration does not imply that external executables are installed
/// or that a custom handler responds promptly to cancellation.
class PipelineExecutorCapabilities {
  PipelineExecutorCapabilities._({
    required Iterable<String> stepTypes,
    required this.cacheEnabled,
    required this.eventPersistenceEnabled,
    required this.artifactRetentionEnabled,
  }) : stepTypes = List.unmodifiable(stepTypes.toList()..sort());

  /// Stable, sorted identifiers accepted by this runner.
  final List<String> stepTypes;

  /// Whether this runner has an optional step cache configured.
  final bool cacheEnabled;

  /// Whether this runner has a JSONL event log configured.
  final bool eventPersistenceEnabled;

  /// Whether this runner retains copies of published artifacts.
  final bool artifactRetentionEnabled;

  /// Whether [type] is registered on this executor.
  bool supportsStepType(String type) => stepTypes.contains(type);

  /// Versioned machine-readable capability report. Scheduler features do not
  /// guarantee successful execution or availability of external dependencies.
  Map<String, Object?> toJson() => {
    'version': 1,
    'executor': 'local',
    'platform': Platform.operatingSystem,
    'pipelineConfigVersions': [1],
    'stepTypes': stepTypes,
    'features': {
      'boundedParallelism': true,
      'inspection': true,
      'targetedRuns': true,
      'cacheControls': true,
      'failurePolicies': true,
      'cancellation': 'cooperative',
      'timeouts': 'cooperative-per-attempt',
      'retries': true,
      'resourceLocks': 'run',
      'resourceLimits': 'run',
      'historicalEta': true,
      'structuredDiagnostics': true,
      'verifiedResume': true,
      'structuredEvents': true,
      'lifecycleHooks': true,
      'structuredConditions': true,
      'buildProfiles': true,
      'stepMatrices': true,
      'declarativePlugins': true,
      'environmentSecrets': 'declared-aliases',
      'artifactMetadata': true,
      'artifactRetentionEnabled': artifactRetentionEnabled,
      'cacheEnabled': cacheEnabled,
      'eventPersistenceEnabled': eventPersistenceEnabled,
    },
  };
}

/// A validated, read-only view of the configured dependency graph.
/// Batches illustrate possible parallel work assuming all steps succeed
/// and complete together; they are not a prediction of runtime scheduling.
class PipelineInspection {
  PipelineInspection._(this.config, Iterable<List<String>> batches)
    : batches = List.unmodifiable(
        batches.map((batch) => List<String>.unmodifiable(batch)),
      );

  /// Original validated pipeline configuration.
  final PipelineConfig config;

  /// Conservative parallel batches respecting dependencies, resource
  /// conflicts, configuration order and maximum concurrency.
  final List<List<String>> batches;

  /// A machine-readable graph with resolved failure policies.
  /// Handler options are deliberately omitted because they may contain secrets.
  Map<String, Object?> toJson() => {
    'version': 1,
    'pipelineConfigVersion': config.version,
    'maxParallel': config.maxParallel,
    'resourceLimits': config.resourceLimits,
    'steps': [
      for (final step in config.steps)
        {
          'id': step.id,
          'uses': step.uses,
          'needs': step.needs,
          'resources': step.resources,
          'resourceCosts': step.resourceCosts,
          'inputs': step.inputs,
          'outputs': step.outputs,
          'onFailure':
              (step.onFailure ?? config.onFailure) == FailurePolicy.stop
              ? 'stop'
              : 'continue',
          if (step.timeout != null)
            'timeoutMilliseconds': step.timeout!.inMilliseconds,
          'maxAttempts': step.maxAttempts,
          'retryDelayMilliseconds': step.retryDelay.inMilliseconds,
        },
    ],
    'batches': batches,
  };

  /// Renders the validated dependency graph as a Mermaid flowchart.
  String toMermaid() {
    final buffer = StringBuffer('flowchart TD\n');
    for (var i = 0; i < batches.length; i++) {
      buffer.writeln('  subgraph batch_${i + 1}["Batch ${i + 1}"]');
      for (final id in batches[i]) {
        final safe = _mermaidId(id);
        final step = config.steps.firstWhere((s) => s.id == id);
        final res = step.resources.isEmpty
            ? ''
            : ' [${step.resources.join(', ')}]';
        buffer.writeln('    $safe["$id (${step.uses})$res"]');
      }
      buffer.writeln('  end');
    }
    for (final step in config.steps) {
      for (final dep in step.needs) {
        buffer.writeln('  ${_mermaidId(dep)} --> ${_mermaidId(step.id)}');
      }
    }
    return buffer.toString();
  }

  /// Renders the validated dependency graph in Graphviz DOT format.
  String toDot() {
    final buffer = StringBuffer('digraph zarvan_build {\n  rankdir=LR;\n');
    for (final step in config.steps) {
      final label = step.resources.isEmpty
          ? '${step.id}\\n(${step.uses})'
          : '${step.id}\\n(${step.uses})\\n[${step.resources.join(', ')}]';
      buffer.writeln(
        '  "${_escapeDot(step.id)}" [label="${_escapeDot(label)}"];',
      );
    }
    for (final step in config.steps) {
      for (final dep in step.needs) {
        buffer.writeln('  "${_escapeDot(dep)}" -> "${_escapeDot(step.id)}";');
      }
    }
    buffer.writeln('}');
    return buffer.toString();
  }

  String _mermaidId(String id) =>
      's_${id.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_')}';

  String _escapeDot(String value) =>
      value.replaceAll('\\', '\\\\').replaceAll('"', '\\"');
}

/// Validates and executes a pipeline with bounded parallelism.
class PipelineRunner {
  /// Creates a runner with the handlers available to this execution host.
  PipelineRunner({
    required Iterable<PipelineStepHandler> handlers,
    this.projectDirectory = '.',
    this.cache,
    this.eventLogFile,
    this.artifactStore,
  }) : _handlers = {for (final handler in handlers) handler.type: handler} {
    if (_handlers.length != handlers.length) {
      throw ArgumentError('Pipeline step handler types must be unique.');
    }
  }

  /// Project root passed to step handlers.
  final String projectDirectory;

  /// Optional cache for steps with declared inputs and outputs.
  final PipelineCache? cache;

  /// Optional JSONL file to which every event is appended.
  final String? eventLogFile;

  /// Optional store for retained copies of declared outputs.
  final FilePipelineArtifactStore? artifactStore;

  final Map<String, PipelineStepHandler> _handlers;

  /// Describes this executor without inspecting a project or running a step.
  PipelineExecutorCapabilities get capabilities =>
      PipelineExecutorCapabilities._(
        stepTypes: _handlers.keys,
        cacheEnabled: cache != null,
        eventPersistenceEnabled: eventLogFile != null,
        artifactRetentionEnabled: artifactStore != null,
      );

  /// Validates [config] and constructs a possible parallel execution plan.
  /// Does not execute handlers, access the cache, emit run events or write files.
  PipelineInspection inspect(
    PipelineConfig config, {
    Set<String> targets = const {},
  }) {
    final prepared = _prepareHooks(config, targets);
    config = _select(prepared.$1, prepared.$2);
    final steps = _validate(config);
    final completed = <String>{};
    final batches = <List<String>>[];
    while (completed.length < steps.length) {
      final resources = <String>{};
      final costs = <String, int>{};
      final batch = <String>[];
      for (final step in steps.values) {
        if (batch.length >= config.maxParallel) break;
        if (completed.contains(step.id) ||
            !step.needs.every(completed.contains) ||
            step.resources.any(resources.contains) ||
            !_fitsResources(step, costs, config.resourceLimits)) {
          continue;
        }
        resources.addAll(step.resources);
        _changeResources(step, costs, 1);
        batch.add(step.id);
      }
      if (batch.isEmpty) {
        throw StateError('Pipeline inspection stalled after graph validation.');
      }
      batches.add(batch);
      completed.addAll(batch);
    }
    return PipelineInspection._(config, batches);
  }

  (PipelineConfig, Set<String>) _prepareHooks(
    PipelineConfig config,
    Set<String> targets,
  ) {
    if (config.hooks.isEmpty || targets.isEmpty)
      return (config.expandHooks(), targets);
    // Validate the complete graph first, then retain hooks around the selected
    // regular steps without pulling unrelated branches into the run.
    _validate(config.expandHooks());
    final hooks = config.hooks.values.expand((ids) => ids).toSet();
    final steps = {for (final step in config.steps) step.id: step};
    final selected = <String>{};
    void include(String id) {
      final step = steps[id];
      if (step == null || hooks.contains(id))
        throw FormatException('Unknown regular target "$id".');
      if (!selected.add(id)) return;
      for (final dependency in step.needs) {
        include(dependency);
      }
    }

    for (final id in targets) {
      include(id);
    }
    return (
      config
          .withSteps(
            config.steps
                .where((s) => selected.contains(s.id) || hooks.contains(s.id))
                .toList(),
          )
          .expandHooks(),
      const {},
    );
  }

  PipelineConfig _select(PipelineConfig config, Set<String> targets) {
    final steps = _validate(config);
    if (targets.isEmpty) return config;
    final selected = <String>{};
    void include(String id) {
      final step = steps[id];
      if (step == null) throw FormatException('Unknown target "$id".');
      if (!selected.add(id)) return;
      for (final dependency in step.needs) {
        include(dependency);
      }
    }

    for (final id in targets) {
      include(id);
    }
    return config.withSteps(
      config.steps.where((step) => selected.contains(step.id)).toList(),
    );
  }

  (PipelineConfig, LinkedHashMap<String, PipelineStepConfig>)
  _selectAndValidate(PipelineConfig config, Set<String> targets) {
    final allSteps = _validate(config);
    if (targets.isEmpty) return (config, allSteps);
    final selected = <String>{};
    void include(String id) {
      final step = allSteps[id];
      if (step == null) throw FormatException('Unknown target "$id".');
      if (!selected.add(id)) return;
      for (final dependency in step.needs) {
        include(dependency);
      }
    }

    for (final id in targets) {
      include(id);
    }
    final filteredSteps = LinkedHashMap<String, PipelineStepConfig>.fromEntries(
      allSteps.entries.where((entry) => selected.contains(entry.key)),
    );
    return (config.withSteps(filteredSteps.values.toList()), filteredSteps);
  }

  /// Runs [config], forwarding structured events to [onEvent].
  /// Nonempty [targets] restrict execution to those steps and prerequisites.
  /// [useCache] false disables both cache reads and writes for this run.
  /// [rerunSteps] bypasses cache reads for named steps and their selected
  /// downstream dependents, while allowing successful results to be stored.
  /// [stepDurationHints] optionally supplies historical durations (in ms) so
  /// ready steps are scheduled longest-critical-path first.
  /// A cancellation request blocks pending steps and waits for active work
  /// to settle. Custom handlers must cooperate to stop promptly.
  /// [requireCacheForSteps] prevents previously completed work from executing
  /// again when a verified cache entry is unavailable.
  Future<PipelineResult> run(
    PipelineConfig config, {
    String? runId,
    PipelineEventSink? onEvent,
    PipelineCancellation? cancellation,
    Set<String> targets = const {},
    Set<String> rerunSteps = const {},
    Set<String> requireCacheForSteps = const {},
    bool useCache = true,
    Map<String, int> stepDurationHints = const {},
  }) async {
    final prepared = _prepareHooks(config, targets);
    config = prepared.$1;
    targets = prepared.$2;
    if (cache is FilePipelineCache) {
      (cache as FilePipelineCache).resetMemoizedState();
    }
    final selected = _selectAndValidate(config, targets);
    config = selected.$1;
    final steps = selected.$2;
    for (final id in requireCacheForSteps) {
      if (!steps.containsKey(id))
        throw FormatException('Unknown required cache step "$id".');
    }
    final token = cancellation ?? PipelineCancellation();
    final secrets = <String, String>{
      for (final entry in config.secrets.entries)
        if (Platform.environment[entry.value]?.isNotEmpty ?? false)
          entry.key: Platform.environment[entry.value]!,
    };
    String redact(String value) {
      final values = secrets.values.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final secret in values) {
        value = value.replaceAll(secret, '[REDACTED]');
      }
      return value;
    }

    final actualRunId =
        runId ?? 'local-${DateTime.now().toUtc().microsecondsSinceEpoch}';
    final runStopwatch = Stopwatch()..start();
    final criticalPath = stepDurationHints.isEmpty
        ? null
        : _criticalPathCosts(steps, stepDurationHints);
    final forced = <String>{...rerunSteps};
    for (final id in forced) {
      if (!steps.containsKey(id)) {
        throw FormatException('Unknown or unselected rerun step "$id".');
      }
    }
    // A rerun may change files without changing named dependency outputs.
    // Force transitive dependents to avoid restoring an old downstream result.
    var changed = true;
    while (changed) {
      changed = false;
      for (final step in steps.values) {
        if (step.needs.any(forced.contains) && forced.add(step.id)) {
          changed = true;
        }
      }
    }
    final states = <String, PipelineStepState>{
      for (final id in steps.keys) id: PipelineStepState.pending,
    };
    final outputs = <String, Map<String, Object?>>{};
    final errors = <String, Object>{};
    final stepProgress = <String, double>{};
    IOSink? persistedEvents;
    if (eventLogFile != null) {
      final file = File(
        p.isAbsolute(eventLogFile!)
            ? eventLogFile!
            : p.join(p.absolute(projectDirectory), eventLogFile!),
      );
      file.parent.createSync(recursive: true);
      persistedEvents = file.openWrite(mode: FileMode.append);
    }
    var stopScheduling = false;
    var eventSequence = 0;
    final running = <String, Future<void>>{};
    final heldResources = <String>{};
    final usedCapacity = <String, int>{};
    final startedMs = <String, int>{};
    int? remainingEstimate;

    int? estimateRemaining() {
      if (stepDurationHints.isEmpty && steps.isNotEmpty) return null;
      final remaining = <String, int>{};
      var total = 0;
      for (final id in steps.keys) {
        final state = states[id];
        if (state != PipelineStepState.pending &&
            state != PipelineStepState.running) {
          remaining[id] = 0;
          continue;
        }
        final hint = stepDurationHints[id];
        if (hint == null || hint < 0) return null;
        final elapsed = state == PipelineStepState.running
            ? runStopwatch.elapsedMilliseconds - (startedMs[id] ?? 0)
            : 0;
        final progress = stepProgress[id];
        final left = progress != null
            ? (hint * (1 - progress)).round()
            : math.max(0, hint - elapsed);
        remaining[id] = left;
        total += left;
      }
      final memo = <String, int>{};
      int path(String id) => memo.putIfAbsent(id, () {
        final own = remaining[id] ?? 0;
        if (own == 0) return 0;
        return own +
            steps[id]!.needs.fold<int>(0, (v, dep) => math.max(v, path(dep)));
      });
      final longest = steps.keys.fold<int>(0, (v, id) => math.max(v, path(id)));
      return math.max(longest, (total / config.maxParallel).ceil());
    }

    void emit(PipelineEvent event) {
      if (secrets.isNotEmpty) {
        final d = event.diagnostic;
        event = event.sanitized(
          event.message == null ? null : redact(event.message!),
          d == null
              ? null
              : PipelineDiagnostic(
                  code: d.code,
                  message: redact(d.message),
                  retryable: d.retryable,
                  path: d.path == null ? null : redact(d.path!),
                  suggestedActions: d.suggestedActions.map(redact).toList(),
                ),
        );
      }
      if (event.stepId != null &&
          event.kind == PipelineEventKind.stepProgress &&
          event.progress != null) {
        stepProgress[event.stepId!] = event.progress!;
      } else if (event.stepId != null &&
          event.kind == PipelineEventKind.stepCacheHit) {
        stepProgress[event.stepId!] = 1;
      }
      final completedWeight = steps.keys.fold<double>(0, (sum, id) {
        final state = states[id];
        if (state == PipelineStepState.succeeded ||
            state == PipelineStepState.failed ||
            state == PipelineStepState.blocked) {
          return sum + 1;
        }
        if (state == PipelineStepState.running) {
          return sum + (stepProgress[id] ?? 0);
        }
        return sum;
      });
      final overallProgress = steps.isEmpty
          ? 1.0
          : completedWeight / steps.length;
      if (event.kind != PipelineEventKind.stepLog) {
        remainingEstimate = estimateRemaining();
      }
      final correlated = event
          .withRunId(actualRunId)
          .withSequence(++eventSequence)
          .withOverallProgress(
            event.kind == PipelineEventKind.pipelineSucceeded
                ? 1
                : overallProgress,
            estimatedRemainingMs: remainingEstimate,
          );
      persistedEvents?.writeln(jsonEncode(correlated.toJson()));
      onEvent?.call(correlated);
    }

    emit(
      PipelineEvent(
        kind: PipelineEventKind.pipelineStarted,
        timestamp: DateTime.now().toUtc(),
      ),
    );

    void block(String id, [String? reason]) {
      if (states[id] != PipelineStepState.pending) return;
      states[id] = PipelineStepState.blocked;
      emit(
        PipelineEvent(
          kind: PipelineEventKind.stepBlocked,
          stepId: id,
          timestamp: DateTime.now().toUtc(),
          message: reason,
        ),
      );
    }

    while (states.values.any((state) => state == PipelineStepState.pending) ||
        running.isNotEmpty) {
      var advanced = false;
      if (token.isCancelled) {
        stopScheduling = true;
      }
      for (final step in steps.values) {
        if (states[step.id] != PipelineStepState.pending) continue;
        if (step.runOn != PipelineRunOn.success) continue;
        if (token.isCancelled || stopScheduling) {
          block(
            step.id,
            token.isCancelled
                ? 'Pipeline cancelled.'
                : 'Pipeline stopped after a step failure.',
          );
          advanced = true;
          continue;
        }
        final dependencyStates = step.needs.map((id) => states[id]!);
        if (dependencyStates.any(
          (state) =>
              state == PipelineStepState.failed ||
              state == PipelineStepState.blocked,
        )) {
          block(step.id, 'A dependency failed or was blocked.');
          advanced = true;
        }
      }

      {
        final orderedSteps = criticalPath == null
            ? steps.values
            : (steps.values.toList()..sort(
                (a, b) => (criticalPath[b.id] ?? 0).compareTo(
                  criticalPath[a.id] ?? 0,
                ),
              ));
        for (final step in orderedSteps) {
          if (running.length >= config.maxParallel) break;
          if (states[step.id] != PipelineStepState.pending) continue;
          if (step.runOn == PipelineRunOn.success &&
              (stopScheduling || token.isCancelled))
            continue;
          final settled = step.needs.every(
            (id) =>
                states[id] != PipelineStepState.pending &&
                states[id] != PipelineStepState.running,
          );
          if (step.runOn == PipelineRunOn.success
              ? !step.needs.every(
                  (id) => states[id] == PipelineStepState.succeeded,
                )
              : !settled)
            continue;
          final skip =
              (step.runOn == PipelineRunOn.failure &&
                  !step.needs.any(
                    (id) => states[id] == PipelineStepState.failed,
                  )) ||
              !_conditionMatches(step.when, config, outputs);
          if (skip) {
            states[step.id] = PipelineStepState.succeeded;
            outputs[step.id] = const {'skipped': true};
            emit(
              PipelineEvent(
                kind: PipelineEventKind.stepSucceeded,
                stepId: step.id,
                timestamp: DateTime.now().toUtc(),
                message: 'Skipped by condition.',
              ),
            );
            advanced = true;
            continue;
          }
          if (step.resources.any(heldResources.contains)) continue;
          if (!_fitsResources(step, usedCapacity, config.resourceLimits))
            continue;
          heldResources.addAll(step.resources);
          _changeResources(step, usedCapacity, 1);
          startedMs[step.id] = runStopwatch.elapsedMilliseconds;
          states[step.id] = PipelineStepState.running;
          emit(
            PipelineEvent(
              kind: PipelineEventKind.stepStarted,
              stepId: step.id,
              timestamp: DateTime.now().toUtc(),
            ),
          );
          final future = _runStep(
            config,
            step,
            outputs,
            states,
            errors,
            emit,
            useCache &&
                    config.secrets.isEmpty &&
                    step.runOn == PipelineRunOn.success &&
                    !step.uses.contains('@') &&
                    !const {
                      'zarvan.notify',
                      'zarvan.deploy.http',
                      'zarvan.deploy.command',
                      'zarvan.sign',
                      'zarvan.device-test',
                      'zarvan.worker',
                      'zarvan.release.promote',
                      'zarvan.release.rollback',
                    }.contains(step.uses)
                ? cache
                : null,
            forced.contains(step.id),
            requireCacheForSteps.contains(step.id),
            projectDirectory,
            actualRunId,
            step.runOn != PipelineRunOn.success
                ? PipelineCancellation()
                : token,
            secrets,
            () => stopScheduling = true,
          );
          running[step.id] = future;
          future.whenComplete(() {
            heldResources.removeAll(step.resources);
            _changeResources(step, usedCapacity, -1);
            running.remove(step.id);
          });
          advanced = true;
        }
      }

      if (running.isNotEmpty) {
        await Future.any<void>([
          ...running.values,
          if (!token.isCancelled) token.whenCancelled,
        ]);
      } else if (!advanced &&
          states.values.any((state) => state == PipelineStepState.pending)) {
        throw StateError('Pipeline scheduler stalled after graph validation.');
      }
    }

    final result = PipelineResult(
      runId: actualRunId,
      cancelled: token.isCancelled,
      steps: {
        for (final entry in states.entries)
          entry.key: PipelineStepResult(
            stepId: entry.key,
            state: entry.value,
            outputs: outputs[entry.key] ?? const {},
            error: errors[entry.key],
            exitCode: errors[entry.key] is ProcessException
                ? (errors[entry.key]! as ProcessException).errorCode
                : null,
          ),
      },
    );
    runStopwatch.stop();
    emit(
      PipelineEvent(
        kind: result.succeeded
            ? PipelineEventKind.pipelineSucceeded
            : PipelineEventKind.pipelineFailed,
        timestamp: DateTime.now().toUtc(),
        durationMs: runStopwatch.elapsedMilliseconds,
      ),
    );
    await persistedEvents?.flush();
    await persistedEvents?.close();
    return result;
  }

  Future<void> _runStep(
    PipelineConfig config,
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> outputs,
    Map<String, PipelineStepState> states,
    Map<String, Object> errors,
    PipelineEventSink emit,
    PipelineCache? cache,
    bool forceExecution,
    bool requireCache,
    String projectDirectory,
    String runId,
    PipelineCancellation cancellation,
    Map<String, String> secrets,
    void Function() stop,
  ) async {
    final stepStopwatch = Stopwatch()..start();
    final logTail = <String>[];
    void stepEmit(PipelineEvent event) {
      if (event.kind == PipelineEventKind.stepLog && event.message != null) {
        logTail.add(event.message!);
        if (logTail.length > 10) logTail.removeAt(0);
      }
      emit(event);
    }

    try {
      cancellation.throwIfCancelled();
      final dependencyOutputs = {
        for (final id in step.needs) id: outputs[id] ?? const {},
      };
      final context = PipelineStepContext(
        projectDirectory: projectDirectory,
        step: step,
        dependencyOutputs: dependencyOutputs,
        emit: stepEmit,
        cancellation: cancellation,
        secrets: secrets,
      );
      String? cacheKey;
      CachedStepResult? cached;
      PipelineCacheStatus cacheStatus = cache == null
          ? PipelineCacheStatus.disabled
          : PipelineCacheStatus.uncached;
      String? cacheReason = cache == null ? 'cache-disabled' : null;
      if (cache != null) {
        try {
          cacheKey = await cache.keyFor(step, dependencyOutputs);
          cancellation.throwIfCancelled();
          if (forceExecution) {
            cacheStatus = PipelineCacheStatus.bypass;
            cacheReason = 'rerun-requested';
            context.log(
              'Cache bypassed: requested rerun or downstream dependency.',
            );
          } else if (cacheKey != null) {
            cached = await cache.restore(step, cacheKey);
            if (cached == null) {
              cacheStatus = PipelineCacheStatus.miss;
              cacheReason = 'no-valid-entry';
              context.log('Cache miss: no valid entry for $cacheKey.');
            } else {
              cacheStatus = PipelineCacheStatus.hit;
              cacheReason = 'hit';
            }
          } else if (step.inputs.isNotEmpty && step.outputs.isNotEmpty) {
            cacheStatus = PipelineCacheStatus.uncached;
            cacheReason = 'input-unavailable';
            context.log(
              'Cache unavailable: declared inputs could not be keyed.',
            );
          } else {
            cacheStatus = PipelineCacheStatus.uncached;
            cacheReason = 'no-inputs-or-outputs';
          }
        } on PipelineCancelledException {
          rethrow;
        } on Object catch (error) {
          cacheStatus = PipelineCacheStatus.uncached;
          cacheReason = 'read-error';
          emit(
            PipelineEvent(
              kind: PipelineEventKind.stepLog,
              stepId: step.id,
              timestamp: DateTime.now().toUtc(),
              message: 'Cache read skipped: $error',
              stream: PipelineLogStream.stderr,
            ),
          );
        }
      }
      cancellation.throwIfCancelled();
      if (requireCache && cached == null) {
        throw PipelineCacheRequiredException(step.id);
      }
      if (cached != null) {
        outputs[step.id] = Map.unmodifiable(cached.outputs);
        emit(
          PipelineEvent(
            kind: PipelineEventKind.stepCacheHit,
            stepId: step.id,
            timestamp: DateTime.now().toUtc(),
            cacheKey: cacheKey,
            cacheStatus: cacheStatus,
            cacheReason: cacheReason,
            durationMs: stepStopwatch.elapsedMilliseconds,
          ),
        );
      } else {
        final result = await _executeWithRetries(context);
        cancellation.throwIfCancelled();
        outputs[step.id] = Map.unmodifiable(result.outputs);
        if (cache != null && cacheKey != null) {
          try {
            await cache.store(step, cacheKey, result.outputs);
          } on Object catch (error) {
            emit(
              PipelineEvent(
                kind: PipelineEventKind.stepLog,
                stepId: step.id,
                timestamp: DateTime.now().toUtc(),
                message: 'Cache write skipped: $error',
                stream: PipelineLogStream.stderr,
              ),
            );
          }
        }
      }
      cancellation.throwIfCancelled();
      await _emitArtifacts(step, projectDirectory, runId, emit);
      cancellation.throwIfCancelled();
      states[step.id] = PipelineStepState.succeeded;
      stepStopwatch.stop();
      emit(
        PipelineEvent(
          kind: PipelineEventKind.stepSucceeded,
          stepId: step.id,
          timestamp: DateTime.now().toUtc(),
          durationMs: stepStopwatch.elapsedMilliseconds,
          cacheStatus: cacheStatus,
          cacheReason: cacheReason,
        ),
      );
    } on Object catch (error) {
      stepStopwatch.stop();
      if (error is PipelineCancelledException) outputs.remove(step.id);
      errors[step.id] = error;
      states[step.id] = PipelineStepState.failed;
      final diagnostic = error is PipelineCancelledException
          ? const PipelineDiagnostic(
              code: 'CANCELLED',
              message: 'The build was cancelled.',
            )
          : PipelineDiagnostic.fromOutput(error, logTail);
      emit(
        PipelineEvent(
          kind: PipelineEventKind.stepFailed,
          stepId: step.id,
          timestamp: DateTime.now().toUtc(),
          message: error is ProcessException
              ? diagnostic.message
              : error.toString(),
          exitCode: error is ProcessException ? error.errorCode : null,
          diagnostic: diagnostic,
          durationMs: stepStopwatch.elapsedMilliseconds,
        ),
      );
      if ((step.onFailure ?? config.onFailure) == FailurePolicy.stop) stop();
    }
  }

  Future<StepResult> _executeWithRetries(PipelineStepContext context) async {
    final step = context.step;
    for (var attempt = 1; ; attempt++) {
      context.cancellation.throwIfCancelled();
      final attemptContext = PipelineStepContext(
        projectDirectory: context.projectDirectory,
        step: step,
        dependencyOutputs: context.dependencyOutputs,
        emit: context.emit,
        cancellation: context.cancellation,
        secrets: context.secrets,
        attempt: attempt,
      );
      try {
        return await _executeHandler(attemptContext);
      } on PipelineCancelledException {
        rethrow;
      } on Object catch (error) {
        context.cancellation.throwIfCancelled();
        if (attempt >= step.maxAttempts) rethrow;
        context.log(
          'Attempt $attempt/${step.maxAttempts} failed: $error. Retrying.',
        );
        context.reportProgress(0, 'Retrying step');
        await _waitForRetry(step.retryDelay, context.cancellation);
      }
    }
  }

  Future<void> _waitForRetry(
    Duration delay,
    PipelineCancellation cancellation,
  ) async {
    cancellation.throwIfCancelled();
    if (delay == Duration.zero) return;
    final elapsed = Completer<void>();
    final timer = Timer(delay, () => elapsed.complete());
    final detach = cancellation._listen(() {
      if (!elapsed.isCompleted) elapsed.complete();
    });
    try {
      await elapsed.future;
      cancellation.throwIfCancelled();
    } finally {
      timer.cancel();
      detach();
    }
  }

  Future<StepResult> _executeHandler(PipelineStepContext context) async {
    final handler = _handlers[context.step.uses]!;
    final timeout = context.step.timeout;
    if (timeout == null) return handler.run(context);

    final parent = context.cancellation;
    final child = PipelineCancellation();
    final detach = parent._listen(child.cancel);
    var timedOut = false;
    final stopwatch = Stopwatch()..start();
    final timer = Timer(timeout, () {
      timedOut = true;
      child.cancel();
    });
    try {
      child.throwIfCancelled();
      final result = await handler.run(
        PipelineStepContext(
          projectDirectory: context.projectDirectory,
          step: context.step,
          dependencyOutputs: context.dependencyOutputs,
          emit: context.emit,
          cancellation: child,
          secrets: context.secrets,
          attempt: context.attempt,
        ),
      );
      parent.throwIfCancelled();
      if (timedOut || stopwatch.elapsed >= timeout) {
        throw TimeoutException(
          'Step "${context.step.id}" exceeded its timeout.',
          timeout,
        );
      }
      return result;
    } on Object {
      parent.throwIfCancelled();
      if (timedOut || stopwatch.elapsed >= timeout) {
        throw TimeoutException(
          'Step "${context.step.id}" exceeded its timeout.',
          timeout,
        );
      }
      rethrow;
    } finally {
      timer.cancel();
      stopwatch.stop();
      detach();
    }
  }

  Future<void> _emitArtifacts(
    PipelineStepConfig step,
    String projectDirectory,
    String runId,
    PipelineEventSink emit,
  ) async {
    final root = p.absolute(projectDirectory);
    for (final output in step.outputs) {
      if (p.isAbsolute(output)) continue;
      final path = p.normalize(p.join(root, output));
      if (!p.isWithin(root, path)) continue;
      final type = FileSystemEntity.typeSync(path, followLinks: false);
      final store = artifactStore;
      if (store != null && type != FileSystemEntityType.notFound) {
        final retained = await store.retain(
          runId: runId,
          stepId: step.id,
          output: output,
        );
        emit(
          PipelineEvent(
            kind: PipelineEventKind.artifactPublished,
            stepId: step.id,
            timestamp: DateTime.now().toUtc(),
            artifactPath: retained.path,
            artifactSize: retained.size,
            artifactKind: retained.kind,
            artifactSha256: retained.sha256,
          ),
        );
        continue;
      }
      if (type == FileSystemEntityType.file) {
        final file = File(path);
        final size = await file.length();
        final digest = await sha256.bind(file.openRead()).first;
        emit(
          PipelineEvent(
            kind: PipelineEventKind.artifactPublished,
            stepId: step.id,
            timestamp: DateTime.now().toUtc(),
            artifactPath: output,
            artifactSize: size,
            artifactKind: PipelineArtifactKind.file,
            artifactSha256: digest.toString(),
          ),
        );
      } else if (type == FileSystemEntityType.directory) {
        final files =
            Directory(path)
                .listSync(recursive: true, followLinks: false)
                .whereType<File>()
                .toList()
              ..sort((a, b) => a.path.compareTo(b.path));
        final digests = <String>[];
        var size = 0;
        for (final file in files) {
          size += await file.length();
          final digest = await sha256.bind(file.openRead()).first;
          digests.add(p.relative(file.path, from: path));
          digests.add(digest.toString());
        }
        emit(
          PipelineEvent(
            kind: PipelineEventKind.artifactPublished,
            stepId: step.id,
            timestamp: DateTime.now().toUtc(),
            artifactPath: output,
            artifactSize: size,
            artifactKind: PipelineArtifactKind.directory,
            artifactSha256: sha256
                .convert(utf8.encode(jsonEncode(digests)))
                .toString(),
          ),
        );
      }
    }
  }

  LinkedHashMap<String, PipelineStepConfig> _validate(PipelineConfig config) {
    if (config.maxParallel < 1) {
      throw ArgumentError.value(config.maxParallel, 'maxParallel');
    }
    for (final limit in config.resourceLimits.entries) {
      if (limit.key.isEmpty ||
          limit.key.trim() != limit.key ||
          limit.value < 1) {
        throw FormatException('Invalid resource limit "${limit.key}".');
      }
    }
    final steps = LinkedHashMap<String, PipelineStepConfig>();
    for (final step in config.steps) {
      if (step.id.trim().isEmpty) {
        throw const FormatException('Step IDs must not be empty.');
      }
      if (steps.containsKey(step.id)) {
        throw FormatException('Duplicate step ID "${step.id}".');
      }
      _validateDeclaredPaths(step);
      _conditionMatches(
        step.when,
        config,
        const {},
        validate: true,
        needs: step.needs,
      );
      for (final cost in step.resourceCosts.entries) {
        final limit = config.resourceLimits[cost.key];
        if (cost.value < 1 || limit == null || cost.value > limit) {
          throw FormatException(
            'Step "${step.id}" has an invalid cost for resource "${cost.key}".',
          );
        }
      }
      if (step.timeout != null && step.timeout! <= Duration.zero) {
        throw FormatException('Step "${step.id}" timeout must be positive.');
      }
      if (step.maxAttempts < 1 || step.retryDelay < Duration.zero) {
        throw FormatException('Step "${step.id}" has an invalid retry policy.');
      }
      final resources = <String>{};
      for (final resource in step.resources) {
        if (resource.isEmpty ||
            resource.trim() != resource ||
            !resources.add(resource)) {
          throw FormatException(
            'Step "${step.id}" has an empty, untrimmed or duplicate resource "$resource".',
          );
        }
      }
      if (!_handlers.containsKey(step.uses)) {
        throw FormatException(
          'Step "${step.id}" uses unregistered type "${step.uses}".',
        );
      }
      steps[step.id] = step;
    }
    for (final step in steps.values) {
      if (step.needs.toSet().length != step.needs.length) {
        throw FormatException('Step "${step.id}" repeats a dependency.');
      }
      for (final dependency in step.needs) {
        if (!steps.containsKey(dependency)) {
          throw FormatException(
            'Step "${step.id}" needs missing step "$dependency".',
          );
        }
        if (dependency == step.id) {
          throw FormatException('Step "${step.id}" cannot depend on itself.');
        }
      }
    }
    _checkAcyclic(steps);
    return steps;
  }

  void _checkAcyclic(Map<String, PipelineStepConfig> steps) {
    final visited = <String>{};
    final active = <String>{};

    void visit(String id) {
      if (active.contains(id)) {
        throw FormatException('Pipeline dependency cycle reaches "$id".');
      }
      if (!visited.add(id)) return;
      active.add(id);
      for (final dependency in steps[id]!.needs) {
        visit(dependency);
      }
      active.remove(id);
    }

    for (final id in steps.keys) {
      visit(id);
    }
  }

  Map<String, int> _criticalPathCosts(
    Map<String, PipelineStepConfig> steps,
    Map<String, int> hints,
  ) {
    final dependents = <String, List<String>>{
      for (final id in steps.keys) id: [],
    };
    for (final step in steps.values) {
      for (final dep in step.needs) {
        dependents[dep]!.add(step.id);
      }
    }
    final memo = <String, int>{};
    int cost(String id) {
      if (memo.containsKey(id)) return memo[id]!;
      var maxChild = 0;
      for (final child in dependents[id]!) {
        final childCost = cost(child);
        if (childCost > maxChild) maxChild = childCost;
      }
      final total = (hints[id] ?? 0) + maxChild;
      memo[id] = total;
      return total;
    }

    for (final id in steps.keys) {
      cost(id);
    }
    return memo;
  }

  void _validateDeclaredPaths(PipelineStepConfig step) {
    for (final (label, paths) in [
      ('inputs', step.inputs),
      ('outputs', step.outputs),
    ]) {
      final seen = <String>{};
      for (final path in paths) {
        final normalized = p.normalize(path);
        if (path.trim().isEmpty ||
            p.isAbsolute(path) ||
            normalized == '..' ||
            normalized.startsWith('..${p.separator}')) {
          throw FormatException(
            'Step "${step.id}" $label must use project-relative paths: "$path".',
          );
        }
        if (!seen.add(normalized)) {
          throw FormatException(
            'Step "${step.id}" repeats $label path "$path".',
          );
        }
      }
    }
  }
}

bool _fitsResources(
  PipelineStepConfig step,
  Map<String, int> used,
  Map<String, int> limits,
) => step.resourceCosts.entries.every(
  (entry) => (used[entry.key] ?? 0) + entry.value <= (limits[entry.key] ?? 0),
);

void _changeResources(
  PipelineStepConfig step,
  Map<String, int> used,
  int sign,
) {
  for (final entry in step.resourceCosts.entries) {
    used[entry.key] = (used[entry.key] ?? 0) + sign * entry.value;
  }
}

bool _conditionMatches(
  Object? condition,
  PipelineConfig config,
  Map<String, Map<String, Object?>> outputs, {
  bool validate = false,
  List<String> needs = const [],
}) {
  if (condition == null) return true;
  if (condition is bool) return condition;
  if (condition is! Map<String, Object?> || condition.length != 1) {
    throw const FormatException(
      'when must be a boolean or a single condition mapping.',
    );
  }
  final entry = condition.entries.single;
  final value = entry.value;
  switch (entry.key) {
    case 'all':
    case 'any':
      if (value is! List || value.isEmpty)
        throw FormatException('${entry.key} requires a nonempty list.');
      final results = [
        for (final item in value)
          _conditionMatches(
            item,
            config,
            outputs,
            validate: validate,
            needs: needs,
          ),
      ];
      return entry.key == 'all'
          ? results.every((v) => v)
          : results.any((v) => v);
    case 'not':
      return !_conditionMatches(
        value,
        config,
        outputs,
        validate: validate,
        needs: needs,
      );
    case 'profile':
    case 'platform':
      final values = value is List ? value : [value];
      if (values.isEmpty || values.any((v) => v is! String))
        throw FormatException('${entry.key} requires strings.');
      return values.contains(
        entry.key == 'profile' ? config.profile : config.platform,
      );
    case 'env':
      if (value is! Map<String, Object?> ||
          value.isEmpty ||
          value.values.any((v) => v is! String)) {
        throw const FormatException(
          'when.env must map environment names to strings.',
        );
      }
      return value.entries.every((e) => Platform.environment[e.key] == e.value);
    case 'output':
      if (value is! Map<String, Object?> ||
          value['step'] is! String ||
          value['key'] is! String ||
          !value.containsKey('equals')) {
        throw const FormatException(
          'when.output requires step, key and equals.',
        );
      }
      final id = value['step'] as String;
      if (validate) {
        if (!needs.contains(id))
          throw FormatException(
            'Condition output "$id" must be a direct dependency.',
          );
        return true;
      }
      return outputs[id]?.containsKey(value['key']) == true &&
          outputs[id]![value['key']] == value['equals'];
    default:
      throw FormatException('Unknown condition "${entry.key}".');
  }
}
