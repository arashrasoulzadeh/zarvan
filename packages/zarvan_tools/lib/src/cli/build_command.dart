import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_tools/build.dart';

import 'asset_pipeline_steps.dart';

/// Runs a project's versioned pipeline configuration.
class BuildCommand extends Command<int> {
  bool _jsonOutput = false;
  bool _jsonSummary = false;
  bool _colorEnabled = false;
  bool _statusLineVisible = false;
  String? _runId;
  int? _pipelineDurationMs;
  final Map<String, _StepSummary> _stepSummaries = {};
  final List<Map<String, Object?>> _publishedArtifacts = [];

  @override
  final String name = 'build';

  @override
  final String description =
      'Run the game project build pipeline from zarvan.build.yaml.';

  /// Creates the `zarvan build` command.
  BuildCommand() {
    argParser
      ..addOption(
        'project-dir',
        abbr: 'd',
        defaultsTo: '.',
        help: 'Game project root.',
      )
      ..addOption(
        'config',
        abbr: 'c',
        defaultsTo: 'zarvan.build.yaml',
        help: 'Pipeline YAML path, relative to the project root.',
      )
      ..addFlag(
        'json',
        help: 'Write structured pipeline events as JSON Lines to stdout.',
        defaultsTo: false,
      )
      ..addFlag(
        'json-summary',
        help: 'Write a single compact JSON summary at the end of the run.',
        negatable: false,
      )
      ..addFlag(
        'no-color',
        help: 'Disable ANSI colors in terminal output.',
        negatable: false,
      )
      ..addFlag(
        'capabilities',
        help: 'Print executor capabilities as JSON without running a pipeline.',
        negatable: false,
      )
      ..addFlag(
        'schema',
        help: 'Print the JSON Schema for zarvan.build.yaml and exit.',
        negatable: false,
      )
      ..addFlag(
        'dry-run',
        help: 'Validate and inspect the graph without running any steps.',
        negatable: false,
      )
      ..addOption(
        'format',
        defaultsTo: 'text',
        allowed: ['text', 'mermaid', 'dot'],
        help: 'Graph output format for --dry-run (text, mermaid, dot).',
      )
      ..addOption(
        'explain',
        help: 'Explain one step (config, cache probe, and last run status).',
      )
      ..addFlag(
        'prune-cache',
        help: 'Remove expired or excess entries from .zarvan/cache/build.',
        negatable: false,
      )
      ..addOption(
        'cache-max-age-days',
        help: 'Remove cache entries older than this many days (with --prune-cache).',
      )
      ..addOption(
        'cache-max-bytes',
        help: 'Evict oldest cache entries until total size is within this byte limit.',
      )
      ..addFlag(
        'history',
        help: 'Read persisted build history without executing a pipeline.',
        negatable: false,
      )
      ..addFlag(
        'latest',
        help: 'Select only the most recent run (with --history).',
        negatable: false,
      )
      ..addOption(
        'limit',
        help: 'Maximum number of runs to return (with --history).',
      )
      ..addOption(
        'status',
        allowed: ['succeeded', 'failed', 'incomplete'],
        help: 'Filter history runs by status.',
      )
      ..addOption(
        'step',
        help: 'Filter history runs to those containing this step ID.',
      )
      ..addOption('run-id', help: 'Select a run for history or artifact export.')
      ..addFlag(
        'retain-artifacts',
        help: 'Retain copies of declared outputs for later export.',
        negatable: false,
      )
      ..addOption('export-artifact', help: 'Export a retained output by its declared path.')
      ..addOption('artifact-step', help: 'Publishing step ID for artifact export.')
      ..addOption('destination', help: 'New local path for the exported artifact.')
      ..addFlag(
        'cache',
        defaultsTo: true,
        help: 'Enable cache reads and writes; --no-cache disables both.',
      )
      ..addMultiOption('target', help: 'Run only these steps and their prerequisites.')
      ..addMultiOption(
        'rerun-step',
        help: 'Bypass cached results for these steps and their dependents.',
      );
  }

  @override
  Future<int> run() async {
    final projectDirectory = p.absolute(argResults!['project-dir'] as String);
    _jsonOutput = argResults!['json'] as bool;
    _jsonSummary = argResults!['json-summary'] as bool;
    final noColor = argResults!['no-color'] as bool;
    _colorEnabled =
        !_jsonOutput &&
        !_jsonSummary &&
        !noColor &&
        stdout.hasTerminal &&
        Platform.environment['NO_COLOR'] == null;
    final configPath = argResults!['config'] as String;
    final dryRun = argResults!['dry-run'] as bool;
    final format = argResults!['format'] as String;
    final explainStep = argResults!['explain'] as String?;
    final pruneCache = argResults!['prune-cache'] as bool;
    final maxAgeDaysRaw = argResults!['cache-max-age-days'] as String?;
    final maxBytesRaw = argResults!['cache-max-bytes'] as String?;
    final history = argResults!['history'] as bool;
    final latest = argResults!['latest'] as bool;
    final limitRaw = argResults!['limit'] as String?;
    final statusFilter = argResults!['status'] as String?;
    final stepFilter = argResults!['step'] as String?;
    final capabilities = argResults!['capabilities'] as bool;
    final schema = argResults!['schema'] as bool;
    final runId = argResults!['run-id'] as String?;
    final retain = argResults!['retain-artifacts'] as bool;
    final artifact = argResults!['export-artifact'] as String?;
    final step = argResults!['artifact-step'] as String?;
    final destination = argResults!['destination'] as String?;
    final useCache = argResults!['cache'] as bool;
    final targets = (argResults!['target'] as List<String>).toSet();
    final rerunSteps = (argResults!['rerun-step'] as List<String>).toSet();

    int usageFail(String message) => _usageError(message);

    if (_jsonOutput && _jsonSummary) {
      return usageFail('Choose either --json or --json-summary, not both.');
    }
    if ((history ||
            capabilities ||
            schema ||
            pruneCache ||
            explainStep != null ||
            artifact != null) &&
        (targets.isNotEmpty || rerunSteps.isNotEmpty || !useCache)) {
      return usageFail('Cache and target controls require a build or dry run.');
    }
    if (dryRun && rerunSteps.isNotEmpty) {
      return usageFail('--rerun-step requires an actual build.');
    }
    final modeCount = [
      dryRun,
      history,
      capabilities,
      schema,
      pruneCache,
      explainStep != null,
      artifact != null,
    ].where((mode) => mode).length;
    if (modeCount > 1) {
      return usageFail('Choose only one inspection, maintenance, or export mode.');
    }
    if (retain &&
        (dryRun ||
            history ||
            capabilities ||
            schema ||
            pruneCache ||
            explainStep != null ||
            artifact != null)) {
      return usageFail('--retain-artifacts requires an actual build.');
    }
    if (runId != null && !history && artifact == null) {
      return usageFail('--run-id requires --history or --export-artifact.');
    }
    if ((latest || limitRaw != null || statusFilter != null || stepFilter != null) &&
        !history) {
      return usageFail('--latest, --limit, --status, and --step require --history.');
    }
    if (artifact == null && (step != null || destination != null)) {
      return usageFail('--artifact-step and --destination require --export-artifact.');
    }
    if (artifact != null) {
      if (runId == null || step == null || destination == null) {
        return usageFail(
          'Artifact export requires --run-id, --artifact-step and --destination.',
        );
      }
      return _exportArtifact(projectDirectory, runId, step, artifact, destination);
    }
    if (schema) {
      stdout.writeln(const JsonEncoder.withIndent('  ').convert(_pipelineJsonSchema()));
      return 0;
    }
    if (pruneCache) {
      final maxAgeDays = maxAgeDaysRaw == null ? null : int.tryParse(maxAgeDaysRaw);
      final maxBytes = maxBytesRaw == null ? null : int.tryParse(maxBytesRaw);
      if (maxAgeDaysRaw != null && (maxAgeDays == null || maxAgeDays < 0)) {
        return usageFail('--cache-max-age-days must be a non-negative integer.');
      }
      if (maxBytesRaw != null && (maxBytes == null || maxBytes < 0)) {
        return usageFail('--cache-max-bytes must be a non-negative integer.');
      }
      return _pruneCache(
        projectDirectory,
        maxAge: maxAgeDays == null ? null : Duration(days: maxAgeDays),
        maxBytes: maxBytes,
      );
    }
    if (history) {
      final limit = limitRaw == null ? null : int.tryParse(limitRaw);
      if (limitRaw != null && (limit == null || limit < 1)) {
        return usageFail('--limit must be a positive integer.');
      }
      return _readHistory(
        projectDirectory,
        runId,
        latest: latest,
        limit: limit,
        statusFilter: statusFilter,
        stepFilter: stepFilter,
      );
    }
    if (capabilities) {
      stdout.writeln(
        jsonEncode(_createRunner(projectDirectory).capabilities.toJson()),
      );
      return 0;
    }
    if (explainStep != null) {
      return _explainStep(projectDirectory, configPath, explainStep);
    }

    final cancellation = PipelineCancellation();
    final subscriptions = <StreamSubscription<ProcessSignal>>[];
    try {
      subscriptions.add(
        ProcessSignal.sigint.watch().listen((_) => cancellation.cancel()),
      );
      if (!Platform.isWindows) {
        subscriptions.add(
          ProcessSignal.sigterm.watch().listen((_) => cancellation.cancel()),
        );
      }
      return await runForProject(
        projectDirectory,
        configPath: configPath,
        jsonOutput: _jsonOutput,
        jsonSummary: _jsonSummary,
        cancellation: cancellation,
        dryRun: dryRun,
        format: format,
        retainArtifacts: retain,
        useCache: useCache,
        targets: targets,
        rerunSteps: rerunSteps,
      );
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    }
  }

  /// Runs the configured project pipeline without starting another CLI process.
  ///
  /// Flutter builds call this when a project has [configPath], so generated
  /// assets and other declared build inputs are prepared before Flutter
  /// resolves packages and compiles the target. Embedded callers can pass
  /// their own cancellation token without installing process signal handlers.
  Future<int> runForProject(
    String projectDirectory, {
    String configPath = 'zarvan.build.yaml',
    bool jsonOutput = false,
    bool jsonSummary = false,
    PipelineCancellation? cancellation,
    bool dryRun = false,
    String format = 'text',
    bool retainArtifacts = false,
    bool useCache = true,
    Set<String> targets = const {},
    Set<String> rerunSteps = const {},
  }) async {
    projectDirectory = p.absolute(projectDirectory);
    _jsonOutput = jsonOutput;
    _jsonSummary = jsonSummary;
    _stepSummaries.clear();
    _publishedArtifacts.clear();
    _runId = null;
    _pipelineDurationMs = null;

    final configFile = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (!Directory(projectDirectory).existsSync()) {
      _writeError(
        'Project directory $projectDirectory does not exist.',
        code: 'PROJECT_NOT_FOUND',
        hint: 'Pass an existing directory with --project-dir.',
      );
      return 1;
    }
    if (!configFile.existsSync()) {
      _writeError(
        'Pipeline config ${configFile.path} does not exist.',
        code: 'CONFIG_NOT_FOUND',
        hint: 'Create zarvan.build.yaml or pass --config <path>.',
      );
      return 1;
    }

    final PipelineConfig config;
    try {
      config = PipelineConfig.fromYaml(configFile.readAsStringSync());
    } on Object catch (error) {
      _writeError(
        'Error reading pipeline config: $error',
        code: 'CONFIG_INVALID',
        hint: 'Run `zarvan build --schema` to inspect the valid YAML schema.',
      );
      return 1;
    }

    final PipelineResult result;
    try {
      final cache = FilePipelineCache(projectDirectory: projectDirectory);
      final runner = _createRunner(
        projectDirectory,
        retainArtifacts: retainArtifacts,
        cache: cache,
      );
      if (dryRun) {
        final inspection = runner.inspect(config, targets: targets);
        if (format == 'mermaid') {
          stdout.write(inspection.toMermaid());
          return 0;
        }
        if (format == 'dot') {
          stdout.write(inspection.toDot());
          return 0;
        }
        final cacheProbes = <String, Map<String, Object?>>{};
        if (useCache) {
          for (final step in inspection.config.steps) {
            final probe = await cache.probe(step, const {});
            cacheProbes[step.id] = probe.toJson();
          }
        }
        if (jsonOutput || jsonSummary) {
          final report = inspection.toJson();
          if (useCache) report['cache'] = cacheProbes;
          stdout.writeln(jsonEncode(report));
        } else {
          stdout.writeln(
            'Validated pipeline (maxParallel: ${config.maxParallel}).',
          );
          for (var index = 0; index < inspection.batches.length; index++) {
            final labels = inspection.batches[index].map((id) {
              final probe = cacheProbes[id];
              if (probe == null) return id;
              final tag = (probe['hit'] as bool)
                  ? 'cache:hit'
                  : 'cache:${probe['reason']}';
              return '$id ($tag)';
            });
            stdout.writeln('Batch ${index + 1}: ${labels.join(', ')}');
          }
          stdout.writeln('Dry run only; no steps executed.');
        }
        return 0;
      }

      final durationHints = await _loadDurationHints(projectDirectory);
      result = await runner.run(
        config,
        onEvent: _writeEvent,
        cancellation: cancellation,
        useCache: useCache,
        targets: targets,
        rerunSteps: rerunSteps,
        stepDurationHints: durationHints,
      );
    } on Object catch (error) {
      _finishStatusLine();
      _writeError(
        'Pipeline could not run: $error',
        code: 'PIPELINE_ERROR',
      );
      return 1;
    }
    _finishStatusLine();
    final exitCode = result.cancelled ? 130 : (result.succeeded ? 0 : 1);
    if (_jsonSummary) {
      _writeJsonSummary(result, exitCode);
    } else if (!_jsonOutput) {
      _writeSummaryTable(result);
    }
    return exitCode;
  }

  Future<Map<String, int>> _loadDurationHints(String projectDirectory) async {
    try {
      final file = File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl'));
      if (!file.existsSync()) return const {};
      final history = await PipelineHistory.read(file);
      for (final run in history.runs) {
        if (run.stepDurations.isNotEmpty) return run.stepDurations;
      }
    } on Object {
      // Historical hints are purely opportunistic.
    }
    return const {};
  }

  Future<int> _explainStep(
    String projectDirectory,
    String configPath,
    String stepId,
  ) async {
    final configFile = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (!configFile.existsSync()) {
      _writeError(
        'Pipeline config ${configFile.path} does not exist.',
        code: 'CONFIG_NOT_FOUND',
      );
      return 1;
    }
    final PipelineConfig config;
    try {
      config = PipelineConfig.fromYaml(configFile.readAsStringSync());
    } on Object catch (error) {
      _writeError('Error reading pipeline config: $error', code: 'CONFIG_INVALID');
      return 1;
    }
    final step = config.steps.where((s) => s.id == stepId).firstOrNull;
    if (step == null) {
      _writeError('Unknown step "$stepId".', code: 'UNKNOWN_STEP');
      return 1;
    }
    final cache = FilePipelineCache(projectDirectory: projectDirectory);
    final probe = await cache.probe(step, const {});
    final historyFile = File(
      p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl'),
    );
    Map<String, Object?>? lastRun;
    if (historyFile.existsSync()) {
      final history = await PipelineHistory.read(historyFile);
      for (final run in history.runs) {
        if (run.steps.containsKey(stepId)) {
          lastRun = {
            'runId': run.runId,
            'state': run.steps[stepId]!.name,
            if (run.stepDurations[stepId] != null)
              'durationMs': run.stepDurations[stepId],
          };
          break;
        }
      }
    }
    final explanation = <String, Object?>{
      'version': 1,
      'id': step.id,
      'uses': step.uses,
      'needs': step.needs,
      'inputs': step.inputs,
      'outputs': step.outputs,
      'resources': step.resources,
      'onFailure': (step.onFailure ?? config.onFailure) == FailurePolicy.stop
          ? 'stop'
          : 'continue',
      'cache': probe.toJson(),
      if (lastRun != null) 'lastRun': lastRun,
    };
    if (_jsonOutput || _jsonSummary) {
      stdout.writeln(jsonEncode(explanation));
    } else {
      stdout.writeln('Step: ${step.id} (${step.uses})');
      stdout.writeln('  needs: ${step.needs.isEmpty ? '(none)' : step.needs.join(', ')}');
      stdout.writeln('  inputs: ${step.inputs.isEmpty ? '(none)' : step.inputs.join(', ')}');
      stdout.writeln('  outputs: ${step.outputs.isEmpty ? '(none)' : step.outputs.join(', ')}');
      stdout.writeln('  cache: ${probe.hit ? 'hit' : 'miss'} (${probe.reason})');
      if (lastRun != null) {
        stdout.writeln('  lastRun: ${lastRun['runId']} -> ${lastRun['state']}');
      }
    }
    return 0;
  }

  Future<int> _pruneCache(
    String projectDirectory, {
    Duration? maxAge,
    int? maxBytes,
  }) async {
    try {
      final cache = FilePipelineCache(projectDirectory: projectDirectory);
      final summary = await cache.prune(maxAge: maxAge, maxBytes: maxBytes);
      if (_jsonOutput || _jsonSummary) {
        stdout.writeln(jsonEncode({'version': 1, ...summary.toJson()}));
      } else {
        stdout.writeln(
          'Pruned ${summary.removedEntries} cache entries '
          '(freed ${_formatBytes(summary.freedBytes)}). '
          'Remaining: ${summary.remainingEntries} '
          '(${_formatBytes(summary.remainingBytes)}).',
        );
      }
      return 0;
    } on Object catch (error) {
      _writeError('Could not prune cache: $error', code: 'CACHE_PRUNE_FAILED');
      return 1;
    }
  }

  Future<int> _readHistory(
    String projectDirectory,
    String? runId, {
    bool latest = false,
    int? limit,
    String? statusFilter,
    String? stepFilter,
  }) async {
    if (!Directory(projectDirectory).existsSync()) {
      _writeError(
        'Project directory $projectDirectory does not exist.',
        code: 'PROJECT_NOT_FOUND',
      );
      return 1;
    }
    try {
      final history = await PipelineHistory.read(
        File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl')),
      );
      final selected = runId == null ? null : history.find(runId);
      if (runId != null && selected == null) {
        _writeError('Unknown build run "$runId".', code: 'UNKNOWN_RUN');
        return 1;
      }
      var filteredRuns = selected != null ? [selected] : history.runs;
      if (selected == null) {
        if (statusFilter != null) {
          filteredRuns = filteredRuns
              .where((run) => run.status.name == statusFilter)
              .toList();
        }
        if (stepFilter != null) {
          filteredRuns = filteredRuns
              .where((run) => run.steps.containsKey(stepFilter))
              .toList();
        }
        if (latest && filteredRuns.isNotEmpty) {
          filteredRuns = [filteredRuns.first];
        } else if (limit != null && filteredRuns.length > limit) {
          filteredRuns = filteredRuns.take(limit).toList();
        }
      }
      if (_jsonOutput || _jsonSummary) {
        stdout.writeln(
          jsonEncode({
            'version': 1,
            'invalidLines': history.invalidLines,
            'runs': filteredRuns
                .map((run) => run.toJson(includeEvents: selected != null))
                .toList(),
          }),
        );
      } else {
        for (final run in filteredRuns) {
          final dur = run.durationMs == null
              ? ''
              : ', ${_formatDuration(run.durationMs!)}';
          stdout.writeln(
            '${run.runId}: ${run.status.name} (${run.events.length} events, '
            '${run.artifacts.length} artifacts$dur)',
          );
          if (selected != null || latest) {
            for (final entry in run.steps.entries) {
              final stepDur = run.stepDurations[entry.key];
              final suffix = stepDur == null
                  ? ''
                  : ' (${_formatDuration(stepDur)})';
              stdout.writeln('  ${entry.key}: ${entry.value.name}$suffix');
            }
            for (final artifact in run.artifacts) {
              stdout.writeln(
                '  artifact ${artifact.path} (${_formatBytes(artifact.size)})',
              );
            }
          }
        }
        if (history.invalidLines.isNotEmpty) {
          stderr.writeln(
            'Invalid history lines: ${history.invalidLines.join(', ')}',
          );
        }
        if (filteredRuns.isEmpty) stdout.writeln('No recorded build runs.');
      }
      return 0;
    } on Object catch (error) {
      _writeError('Could not read build history: $error', code: 'HISTORY_ERROR');
      return 1;
    }
  }

  Future<int> _exportArtifact(
    String projectDirectory,
    String runId,
    String step,
    String artifact,
    String destination,
  ) async {
    try {
      final history = await PipelineHistory.read(
        File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl')),
      );
      final run = history.find(runId);
      final matches =
          run?.artifacts
              .where(
                (reference) =>
                    reference.stepId == step && reference.path == artifact,
              )
              .toList() ??
          [];
      if (matches.length != 1) {
        _writeError(
          'Expected exactly one artifact for the selected run, step and path.',
          code: 'ARTIFACT_NOT_FOUND',
        );
        return 1;
      }
      final reference = matches.single;
      await FilePipelineArtifactStore(
        projectDirectory: projectDirectory,
      ).export(reference, destination);
      if (_jsonOutput || _jsonSummary) {
        stdout.writeln(
          jsonEncode({
            'version': 1,
            'artifact': reference.toJson(),
            'destination': p.absolute(destination),
          }),
        );
      } else {
        stdout.writeln('Exported artifact to ${p.absolute(destination)}.');
      }
      return 0;
    } on Object catch (error) {
      _writeError(
        'Could not export artifact: $error',
        code: 'ARTIFACT_EXPORT_FAILED',
      );
      return 1;
    }
  }

  PipelineRunner _createRunner(
    String projectDirectory, {
    bool retainArtifacts = false,
    PipelineCache? cache,
  }) => PipelineRunner(
    projectDirectory: projectDirectory,
    handlers: const [
      CommandStepHandler(),
      ZarvanAssetValidateStepHandler(),
      ZarvanAssetPackStepHandler(),
      ZarvanRemoteAssetManifestStepHandler(),
    ],
    cache: cache ?? FilePipelineCache(projectDirectory: projectDirectory),
    eventLogFile: '.zarvan/build/runs.jsonl',
    artifactStore: retainArtifacts
        ? FilePipelineArtifactStore(projectDirectory: projectDirectory)
        : null,
  );

  void _recordSummaryEvent(PipelineEvent event) {
    if (event.runId != null) _runId = event.runId;
    if (event.kind == PipelineEventKind.pipelineSucceeded ||
        event.kind == PipelineEventKind.pipelineFailed) {
      _pipelineDurationMs = event.durationMs;
    }
    final stepId = event.stepId;
    if (stepId == null) return;
    final summary = _stepSummaries.putIfAbsent(stepId, _StepSummary.new);
    switch (event.kind) {
      case PipelineEventKind.stepStarted:
        summary.state = PipelineStepState.running;
      case PipelineEventKind.stepCacheHit:
        summary.cacheStatus = event.cacheStatus ?? PipelineCacheStatus.hit;
        summary.cacheReason = event.cacheReason;
        summary.durationMs = event.durationMs;
      case PipelineEventKind.stepSucceeded:
        summary.state = PipelineStepState.succeeded;
        summary.durationMs = event.durationMs;
        summary.cacheStatus ??= event.cacheStatus;
        summary.cacheReason ??= event.cacheReason;
      case PipelineEventKind.stepFailed:
        summary.state = PipelineStepState.failed;
        summary.durationMs = event.durationMs;
        summary.exitCode = event.exitCode;
        summary.errorMessage = event.message;
      case PipelineEventKind.stepBlocked:
        summary.state = PipelineStepState.blocked;
        summary.errorMessage = event.message;
      case PipelineEventKind.stepLog:
        if (event.stream == PipelineLogStream.stderr && event.message != null) {
          summary.addErrorTail(event.message!);
        }
      case PipelineEventKind.artifactPublished:
        summary.artifactCount++;
        summary.artifactBytes += event.artifactSize ?? 0;
        _publishedArtifacts.add({
          'stepId': stepId,
          'path': event.artifactPath,
          'size': event.artifactSize,
          if (event.artifactKind != null) 'kind': event.artifactKind!.name,
          if (event.artifactSha256 != null) 'sha256': event.artifactSha256,
        });
      case PipelineEventKind.pipelineStarted:
      case PipelineEventKind.pipelineSucceeded:
      case PipelineEventKind.pipelineFailed:
      case PipelineEventKind.stepProgress:
        break;
    }
  }

  void _writeEvent(PipelineEvent event) {
    _recordSummaryEvent(event);
    if (_jsonSummary) return;
    if (_jsonOutput) {
      stdout.writeln(jsonEncode(event.toJson()));
      return;
    }
    final step = event.stepId == null ? '' : '[${event.stepId}] ';
    final percent = '${((event.overallProgress ?? 0) * 100).round()}%';
    if (stdout.hasTerminal) {
      switch (event.kind) {
        case PipelineEventKind.pipelineStarted:
          _drawStatus(event, 'starting');
        case PipelineEventKind.pipelineSucceeded:
          _drawStatus(event, 'complete');
        case PipelineEventKind.pipelineFailed:
          _drawStatus(event, 'failed');
        case PipelineEventKind.stepStarted:
          _drawStatus(event, 'running');
        case PipelineEventKind.stepProgress:
          _drawStatus(event, event.message ?? 'running');
        case PipelineEventKind.stepLog:
          _writeTerminalLog(
            event.stream == PipelineLogStream.stderr ? stderr : stdout,
            '$step${event.message ?? ''}',
            event,
            redrawState: 'running',
          );
        case PipelineEventKind.stepSucceeded:
          _drawStatus(event, 'succeeded');
        case PipelineEventKind.stepCacheHit:
          _drawStatus(event, 'cache hit');
        case PipelineEventKind.artifactPublished:
          _writeTerminalLog(
            stdout,
            '${step}artifact ${event.artifactPath} (${_formatBytes(event.artifactSize ?? 0)})',
            event,
            redrawState: 'running',
          );
        case PipelineEventKind.stepFailed:
          _writeTerminalLog(
            stderr,
            _color('31', '${step}failed: ${event.message}'),
            event,
            redrawState: 'failed',
          );
        case PipelineEventKind.stepBlocked:
          _writeTerminalLog(
            stderr,
            _color('33', '${step}blocked: ${event.message}'),
            event,
            redrawState: 'blocked',
          );
      }
      return;
    }
    switch (event.kind) {
      case PipelineEventKind.pipelineStarted:
        stdout.writeln('[$percent] Pipeline ${event.runId} started.');
      case PipelineEventKind.pipelineSucceeded:
        stdout.writeln('[$percent] Pipeline ${event.runId} succeeded.');
      case PipelineEventKind.pipelineFailed:
        stderr.writeln('[$percent] Pipeline ${event.runId} failed.');
      case PipelineEventKind.stepStarted:
        stdout.writeln('[$percent] ${step}started');
      case PipelineEventKind.stepProgress:
        stdout.writeln(
          '[$percent] $step${((event.progress ?? 0) * 100).round()}% ${event.message ?? ''}',
        );
      case PipelineEventKind.stepLog:
        final sink = event.stream == PipelineLogStream.stderr ? stderr : stdout;
        sink.writeln('[$percent] $step${event.message ?? ''}');
      case PipelineEventKind.stepSucceeded:
        stdout.writeln('[$percent] ${step}succeeded');
      case PipelineEventKind.stepCacheHit:
        stdout.writeln('[$percent] ${step}cache hit');
      case PipelineEventKind.artifactPublished:
        stdout.writeln(
          '[$percent] ${step}artifact ${event.artifactPath} (${event.artifactSize} bytes, sha256 ${event.artifactSha256})',
        );
      case PipelineEventKind.stepFailed:
        stderr.writeln(
          '[$percent] ${step}failed${event.exitCode == null ? '' : ' (exit ${event.exitCode})'}: ${event.message}',
        );
      case PipelineEventKind.stepBlocked:
        stderr.writeln('[$percent] ${step}blocked: ${event.message}');
    }
  }

  void _writeJsonSummary(PipelineResult result, int exitCode) {
    final summary = <String, Object?>{
      'version': 1,
      'runId': result.runId,
      'status': result.cancelled
          ? 'cancelled'
          : (result.succeeded ? 'succeeded' : 'failed'),
      'exitCode': exitCode,
      if (_pipelineDurationMs != null) 'durationMs': _pipelineDurationMs,
      'steps': {
        for (final entry in result.steps.entries)
          entry.key: {
            'state': entry.value.state.name,
            if (_stepSummaries[entry.key]?.durationMs != null)
              'durationMs': _stepSummaries[entry.key]!.durationMs,
            if (_stepSummaries[entry.key]?.cacheStatus != null)
              'cacheStatus': _stepSummaries[entry.key]!.cacheStatus!.name,
            if (_stepSummaries[entry.key]?.cacheReason != null)
              'cacheReason': _stepSummaries[entry.key]!.cacheReason,
            if (entry.value.exitCode != null) 'exitCode': entry.value.exitCode,
            if (_stepSummaries[entry.key]?.errorTail.isNotEmpty ?? false)
              'errorTail': _stepSummaries[entry.key]!.errorTail,
          },
      },
      'artifacts': _publishedArtifacts,
    };
    stdout.writeln(jsonEncode(summary));
  }

  void _writeSummaryTable(PipelineResult result) {
    if (result.steps.isEmpty) return;
    final rows = <(String, String, String, String)>[];
    var succeeded = 0;
    var cacheHits = 0;
    var failed = 0;
    var blocked = 0;
    for (final entry in result.steps.entries) {
      final info = _stepSummaries[entry.key];
      final state = entry.value.state;
      switch (state) {
        case PipelineStepState.succeeded:
          succeeded++;
        case PipelineStepState.failed:
          failed++;
        case PipelineStepState.blocked:
          blocked++;
        case PipelineStepState.pending:
        case PipelineStepState.running:
          break;
      }
      if (info?.cacheStatus == PipelineCacheStatus.hit) cacheHits++;
      final dur = info?.durationMs == null
          ? '-'
          : _formatDuration(info!.durationMs!);
      final extra = <String>[];
      if (info?.cacheStatus != null) {
        extra.add(info!.cacheStatus!.name);
      }
      if (info != null && info.artifactCount > 0) {
        extra.add(
          '${info.artifactCount} art (${_formatBytes(info.artifactBytes)})',
        );
      }
      rows.add((entry.key, state.name, dur, extra.join(' · ')));
    }
    final stepWidth = rows.fold<int>(
      4,
      (max, r) => r.$1.length > max ? r.$1.length : max,
    );
    stdout.writeln();
    stdout.writeln(
      '${'Step'.padRight(stepWidth)}  ${'Status'.padRight(9)}  ${'Time'.padRight(7)}  Cache / Artifacts',
    );
    stdout.writeln('${'─' * (stepWidth + 42)}');
    for (final row in rows) {
      final statusColored = switch (row.$2) {
        'succeeded' => _color('32', row.$2.padRight(9)),
        'failed' => _color('31', row.$2.padRight(9)),
        'blocked' => _color('33', row.$2.padRight(9)),
        _ => row.$2.padRight(9),
      };
      stdout.writeln(
        '${row.$1.padRight(stepWidth)}  $statusColored  ${row.$3.padRight(7)}  ${row.$4}',
      );
    }
    final totalDur = _pipelineDurationMs == null
        ? ''
        : ' in ${_formatDuration(_pipelineDurationMs!)}';
    stdout.writeln(
      'Run ${_runId ?? result.runId}: $succeeded succeeded, $cacheHits cache hit, '
      '$failed failed, $blocked blocked$totalDur.',
    );

    if (failed > 0) {
      for (final entry in result.steps.entries) {
        if (entry.value.state != PipelineStepState.failed) continue;
        final tail = _stepSummaries[entry.key]?.errorTail ?? const [];
        if (tail.isEmpty) continue;
        stderr.writeln(_color('31', '── ${entry.key} stderr tail ──'));
        for (final line in tail) {
          stderr.writeln('  $line');
        }
      }
    }
  }

  void _drawStatus(PipelineEvent event, String state) {
    final fraction = (event.overallProgress ?? 0).clamp(0.0, 1.0);
    final progress = (fraction * 100).round();
    final step = event.stepId ?? 'pipeline';
    final inlineState = state.replaceAll(RegExp(r'[\r\n]+'), ' ');
    final activeCount = _stepSummaries.values
        .where((s) => s.state == PipelineStepState.running)
        .length;
    final suffix = activeCount > 1 ? ' ($activeCount active)' : '';
    stdout.write('\r\x1B[2K[$progress%] $step: $inlineState$suffix');
    _statusLineVisible = true;
  }

  void _writeTerminalLog(
    IOSink sink,
    String message,
    PipelineEvent event, {
    required String redrawState,
  }) {
    if (_statusLineVisible) {
      stdout.write('\r\x1B[2K');
      _statusLineVisible = false;
    }
    sink.writeln(message);
    _drawStatus(event, redrawState);
  }

  void _finishStatusLine() {
    if (!_statusLineVisible) return;
    stdout.writeln();
    _statusLineVisible = false;
  }

  String _color(String code, String text) =>
      _colorEnabled ? '\x1B[${code}m$text\x1B[0m' : text;

  int _usageError(String message) {
    if (_jsonOutput || _jsonSummary) {
      _writeError(message, code: 'INVALID_USAGE', exitCode: 64);
      return 64;
    }
    usageException(message);
  }

  void _writeError(
    String message, {
    String code = 'BUILD_ERROR',
    String? hint,
    int exitCode = 1,
  }) {
    if (_jsonOutput || _jsonSummary) {
      stdout.writeln(
        jsonEncode({
          'type': 'error',
          'code': code,
          'message': message,
          if (hint != null) 'hint': hint,
          'exitCode': exitCode,
        }),
      );
    } else {
      stderr.writeln('Error: $message');
      if (hint != null) stderr.writeln('Hint: $hint');
    }
  }
}

class _StepSummary {
  PipelineStepState state = PipelineStepState.pending;
  int? durationMs;
  int? exitCode;
  String? errorMessage;
  PipelineCacheStatus? cacheStatus;
  String? cacheReason;
  int artifactCount = 0;
  int artifactBytes = 0;
  final List<String> errorTail = [];

  void addErrorTail(String line) {
    errorTail.add(line);
    if (errorTail.length > 10) errorTail.removeAt(0);
  }
}

String _formatDuration(int ms) {
  if (ms < 1000) return '${ms}ms';
  final seconds = ms / 1000.0;
  if (seconds < 60) return '${seconds.toStringAsFixed(1)}s';
  final minutes = ms ~/ 60000;
  final rem = (ms % 60000) / 1000.0;
  return '${minutes}m${rem.toStringAsFixed(0)}s';
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

Map<String, Object?> _pipelineJsonSchema() => {
  r'$schema': 'https://json-schema.org/draft/2020-12/schema',
  'title': 'ZARVAN Build Pipeline',
  'type': 'object',
  'required': ['pipeline'],
  'properties': {
    'version': {'type': 'integer', 'const': 1},
    'pipeline': {
      'type': 'object',
      'required': ['steps'],
      'properties': {
        'maxParallel': {'type': 'integer', 'minimum': 1, 'default': 4},
        'onFailure': {'type': 'string', 'enum': ['stop', 'continue']},
        'steps': {
          'type': 'object',
          'additionalProperties': {
            'type': 'object',
            'required': ['uses'],
            'properties': {
              'uses': {'type': 'string'},
              'needs': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'inputs': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'outputs': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'resources': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'onFailure': {'type': 'string', 'enum': ['stop', 'continue']},
              'timeoutSeconds': {'type': 'integer', 'minimum': 1},
              'maxAttempts': {'type': 'integer', 'minimum': 1, 'default': 1},
              'retryDelaySeconds': {'type': 'integer', 'minimum': 0, 'default': 0},
              'with': {'type': 'object'},
            },
          },
        },
      },
    },
  },
};
