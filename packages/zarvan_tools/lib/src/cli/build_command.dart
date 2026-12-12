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
  bool _statusLineVisible = false;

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
        'capabilities',
        help: 'Print executor capabilities as JSON without running a pipeline.',
        negatable: false,
      )
      ..addFlag(
        'dry-run',
        help: 'Validate and inspect the graph without running any steps.',
        negatable: false,
      )
      ..addFlag(
        'history',
        help: 'Read persisted build history without executing a pipeline.',
        negatable: false,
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
      ..addFlag('cache', defaultsTo: true,
          help: 'Enable cache reads and writes; --no-cache disables both.')
      ..addMultiOption('target', help: 'Run only these steps and their prerequisites.')
      ..addMultiOption('rerun-step', help: 'Bypass cached results for these steps and their dependents.');
  }

  @override
  Future<int> run() async {
    final projectDirectory = p.absolute(argResults!['project-dir'] as String);
    _jsonOutput = argResults!['json'] as bool;
    final configPath = argResults!['config'] as String;
    final dryRun = argResults!['dry-run'] as bool;
    final history = argResults!['history'] as bool;
    final capabilities = argResults!['capabilities'] as bool;
    final runId = argResults!['run-id'] as String?;
    final retain = argResults!['retain-artifacts'] as bool;
    final artifact = argResults!['export-artifact'] as String?;
    final step = argResults!['artifact-step'] as String?;
    final destination = argResults!['destination'] as String?;
    final useCache = argResults!['cache'] as bool;
    final targets = (argResults!['target'] as List<String>).toSet();
    final rerunSteps = (argResults!['rerun-step'] as List<String>).toSet();
    if ((history || capabilities || artifact != null) &&
        (targets.isNotEmpty || rerunSteps.isNotEmpty || !useCache)) {
      usageException('Cache and target controls require a build or dry run.');
    }
    if (dryRun && (rerunSteps.isNotEmpty || !useCache)) {
      usageException('Cache execution controls require an actual build.');
    }
    if ([dryRun, history, capabilities, artifact != null]
        .where((mode) => mode).length > 1) {
      usageException('Choose only one inspection or export mode.');
    }
    if (retain && (dryRun || history || capabilities || artifact != null)) {
      usageException('--retain-artifacts requires an actual build.');
    }
    if (runId != null && !history && artifact == null) {
      usageException('--run-id requires --history or --export-artifact.');
    }
    if (artifact == null && (step != null || destination != null)) {
      usageException('--artifact-step and --destination require --export-artifact.');
    }
    if (artifact != null) {
      if (runId == null || step == null || destination == null) {
        usageException('Artifact export requires --run-id, --artifact-step and --destination.');
      }
      return _exportArtifact(projectDirectory, runId, step, artifact, destination);
    }
    if (history) return _readHistory(projectDirectory, runId);
    if (capabilities) {
      stdout.writeln(jsonEncode(_createRunner(projectDirectory).capabilities.toJson()));
      return 0;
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
        cancellation: cancellation,
        dryRun: dryRun,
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
    PipelineCancellation? cancellation,
    bool dryRun = false,
    bool retainArtifacts = false,
    bool useCache = true,
    Set<String> targets = const {},
    Set<String> rerunSteps = const {},
  }) async {
    projectDirectory = p.absolute(projectDirectory);
    _jsonOutput = jsonOutput;
    final configFile = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (!Directory(projectDirectory).existsSync()) {
      _writeError('Project directory $projectDirectory does not exist.');
      return 1;
    }
    if (!configFile.existsSync()) {
      _writeError('Pipeline config ${configFile.path} does not exist.');
      return 1;
    }

    final PipelineConfig config;
    try {
      config = PipelineConfig.fromYaml(configFile.readAsStringSync());
    } on Object catch (error) {
      _writeError('Error reading pipeline config: $error');
      return 1;
    }

    final PipelineResult result;
    try {
      final runner = _createRunner(projectDirectory, retainArtifacts: retainArtifacts);
      if (dryRun) {
        final inspection = runner.inspect(config, targets: targets);
        if (jsonOutput) {
          stdout.writeln(jsonEncode(inspection.toJson()));
        } else {
          stdout.writeln('Validated pipeline (maxParallel: ${config.maxParallel}).');
          for (var index = 0; index < inspection.batches.length; index++) {
            stdout.writeln('Batch ${index + 1}: ${inspection.batches[index].join(', ')}');
          }
          stdout.writeln('Dry run only; no steps executed.');
        }
        return 0;
      }
      result = await runner.run(
        config,
        onEvent: _writeEvent,
        cancellation: cancellation,
        useCache: useCache,
        targets: targets,
        rerunSteps: rerunSteps,
      );
    } on Object catch (error) {
      _finishStatusLine();
      _writeError('Pipeline could not run: $error');
      return 1;
    }
    _finishStatusLine();
    if (result.cancelled) return 130;
    return result.succeeded ? 0 : 1;
  }

  Future<int> _readHistory(String projectDirectory, String? runId) async {
    if (!Directory(projectDirectory).existsSync()) {
      _writeError('Project directory $projectDirectory does not exist.');
      return 1;
    }
    try {
      final history = await PipelineHistory.read(
        File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl')),
      );
      final selected = runId == null ? null : history.find(runId);
      if (runId != null && selected == null) {
        _writeError('Unknown build run "$runId".');
        return 1;
      }
      if (_jsonOutput) {
        stdout.writeln(jsonEncode(history.toJson(selected: selected)));
      } else {
        for (final run in selected == null ? history.runs : [selected]) {
          stdout.writeln(
            '${run.runId}: ${run.status.name} (${run.events.length} events, '
            '${run.artifacts.length} artifacts)',
          );
          if (selected != null) {
            for (final entry in run.steps.entries) {
              stdout.writeln('  ${entry.key}: ${entry.value.name}');
            }
            for (final artifact in run.artifacts) {
              stdout.writeln('  artifact ${artifact.path} (${artifact.size} bytes)');
            }
          }
        }
        if (history.invalidLines.isNotEmpty) {
          stderr.writeln('Invalid history lines: ${history.invalidLines.join(', ')}');
        }
        if (history.runs.isEmpty) stdout.writeln('No recorded build runs.');
      }
      return 0;
    } on Object catch (error) {
      _writeError('Could not read build history: $error');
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
      final matches = run?.artifacts.where(
        (reference) => reference.stepId == step && reference.path == artifact,
      ).toList() ?? [];
      if (matches.length != 1) {
        _writeError('Expected exactly one artifact for the selected run, step and path.');
        return 1;
      }
      final reference = matches.single;
      await FilePipelineArtifactStore(projectDirectory: projectDirectory)
          .export(reference, destination);
      if (_jsonOutput) {
        stdout.writeln(jsonEncode({
          'version': 1, 'artifact': reference.toJson(),
          'destination': p.absolute(destination),
        }));
      } else {
        stdout.writeln('Exported artifact to ${p.absolute(destination)}.');
      }
      return 0;
    } on Object catch (error) {
      _writeError('Could not export artifact: $error');
      return 1;
    }
  }

  PipelineRunner _createRunner(
    String projectDirectory, {
    bool retainArtifacts = false,
  }) => PipelineRunner(
    projectDirectory: projectDirectory,
    handlers: const [
      CommandStepHandler(),
      ZarvanAssetValidateStepHandler(),
      ZarvanAssetPackStepHandler(),
      ZarvanRemoteAssetManifestStepHandler(),
    ],
    cache: FilePipelineCache(projectDirectory: projectDirectory),
    eventLogFile: '.zarvan/build/runs.jsonl',
    artifactStore: retainArtifacts
        ? FilePipelineArtifactStore(projectDirectory: projectDirectory)
        : null,
  );

  void _writeEvent(PipelineEvent event) {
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
          );
        case PipelineEventKind.stepSucceeded:
          _drawStatus(event, 'succeeded');
        case PipelineEventKind.stepCacheHit:
          _drawStatus(event, 'cache hit');
        case PipelineEventKind.artifactPublished:
          _writeTerminalLog(
            stdout,
            '${step}artifact ${event.artifactPath} (${event.artifactSize} bytes)',
            event,
          );
        case PipelineEventKind.stepFailed:
          _writeTerminalLog(stderr, '${step}failed: ${event.message}', event);
        case PipelineEventKind.stepBlocked:
          _writeTerminalLog(stderr, '${step}blocked: ${event.message}', event);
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

  void _drawStatus(PipelineEvent event, String state) {
    final progress = ((event.overallProgress ?? 0) * 100).round();
    final step = event.stepId == null ? 'pipeline' : event.stepId!;
    final inlineState = state.replaceAll(RegExp(r'[\r\n]+'), ' ');
    stdout.write('\r\x1B[2K[$progress%] $step: $inlineState');
    _statusLineVisible = true;
  }

  void _writeTerminalLog(IOSink sink, String message, PipelineEvent event) {
    if (_statusLineVisible) {
      stdout.write('\r\x1B[2K');
      _statusLineVisible = false;
    }
    sink.writeln(message);
    _drawStatus(event, 'running');
  }

  void _finishStatusLine() {
    if (!_statusLineVisible) return;
    stdout.writeln();
    _statusLineVisible = false;
  }

  void _writeError(String message) {
    if (_jsonOutput) {
      stdout.writeln(jsonEncode({'type': 'error', 'message': message}));
    } else {
      stderr.writeln('Error: $message');
    }
  }
}
