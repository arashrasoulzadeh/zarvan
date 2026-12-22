import 'dart:io';
import 'dart:convert';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:zarvan_tools/build.dart';

import 'release_plan.dart';

import 'build_pack.dart';
import 'engine_commit.dart';

/// Builds a signed release Android App Bundle (AAB) and/or iOS IPA.
/// Supports both local signing (keystore/provisioning profile) and
/// CI-friendly environment variable-based signing.
class BuildReleaseCommand extends Command<int> {
  @override
  final name = 'build-release';
  @override
  final description =
      'Build a signed release Android AAB and/or iOS IPA. '
      'Runs flutter build with appropriate signing config.';

  BuildReleaseCommand() {
    argParser
      ..addFlag(
        'android',
        abbr: 'a',
        help: 'Build Android AAB (default: true).',
        defaultsTo: true,
      )
      ..addFlag(
        'ios',
        abbr: 'i',
        help: 'Build iOS IPA (default: false, macOS only).',
        defaultsTo: false,
      )
      ..addOption(
        'project-dir',
        abbr: 'd',
        help: 'Path to Flutter project directory (default: current directory).',
        defaultsTo: '.',
      )
      ..addOption(
        'flavor',
        abbr: 'f',
        help: 'Build flavor (e.g., "prod", "staging").',
      )
      ..addOption(
        'target',
        abbr: 't',
        help: 'Target Dart file (default: lib/main.dart).',
        defaultsTo: 'lib/main.dart',
      )
      ..addOption(
        'build-name',
        help:
            'Build name (version name, e.g., "1.0.0"). Reads from pubspec.yaml if not provided.',
      )
      ..addOption(
        'build-number',
        help:
            'Build number (version code, e.g., "1"). Reads from pubspec.yaml if not provided.',
      )
      // Android signing options
      ..addOption(
        'keystore-path',
        help: 'Path to Android keystore file (.jks/.keystore).',
      )
      ..addOption('keystore-password', help: 'Keystore password.')
      ..addOption('key-alias', help: 'Key alias in keystore.')
      ..addOption('key-password', help: 'Key password.')
      // iOS signing options
      ..addOption('team-id', help: 'Apple Team ID for iOS signing.')
      ..addOption(
        'provisioning-profile',
        help: 'Path to provisioning profile (.mobileprovision).',
      )
      ..addOption(
        'codesign-identity',
        help:
            'Code signing identity (e.g., "Apple Distribution: Company Name").',
      )
      ..addOption(
        'export-options-plist',
        help: 'Path to ExportOptions.plist for iOS export.',
      )
      ..addFlag(
        'no-codesign',
        help: 'Skip iOS code signing (unsigned build for testing).',
        defaultsTo: false,
      )
      ..addFlag(
        'split-per-abi',
        help:
            'Split Android AAB per ABI (smaller downloads, larger total size).',
        defaultsTo: false,
      )
      ..addFlag(
        'verbose',
        abbr: 'v',
        help: 'Verbose output.',
        defaultsTo: false,
      )
      ..addFlag(
        'dry-run',
        help: 'Print commands without executing.',
        defaultsTo: false,
      )
      ..addFlag(
        'json',
        help: 'Write structured pipeline events as JSON Lines to stdout.',
        defaultsTo: false,
      )
      ..addFlag(
        'parallel',
        help: 'Run Android and iOS builds concurrently on macOS after assets.',
        defaultsTo: true,
      );
  }

  bool _jsonOutput = false;

  @override
  Future<int> run() async {
    final args = argResults!;
    final projectDir = Directory(p.absolute(args['project-dir'] as String));
    final buildAndroid = args['android'] as bool;
    final buildIOS = args['ios'] as bool;
    final parallel = args['parallel'] as bool;
    _jsonOutput = args['json'] as bool;
    final flavor = args['flavor'] as String?;
    final target = args['target'] as String;
    final verbose = args['verbose'] as bool;
    final dryRun = args['dry-run'] as bool;

    final steps = <PipelineStepConfig>[
      PipelineStepConfig(id: 'preflight', uses: 'release.preflight'),
      PipelineStepConfig(
        id: 'assets',
        uses: 'release.assets',
        needs: const ['preflight'],
      ),
    ];
    if (buildAndroid) {
      steps.add(
        PipelineStepConfig(
          id: 'android',
          uses: 'release.android',
          needs: const ['assets'],
        ),
      );
    }
    if (buildIOS) {
      steps.add(
        PipelineStepConfig(
          id: 'ios',
          uses: 'release.ios',
          needs: [buildAndroid && !parallel ? 'android' : 'assets'],
        ),
      );
    }

    final handlers = <PipelineStepHandler>[
      _ReleaseStepHandler('release.preflight', _preflight),
      _ReleaseStepHandler('release.assets', (context) async {
        final code = await packConfiguredAtlas(
          projectDir.path,
          dryRun: dryRun,
          log: context.log,
        );
        _throwOnFailure('asset packing', code ?? 0);
        return StepResult(outputs: _upstreamOutputs(context));
      }),
      if (buildAndroid)
        _ReleaseStepHandler('release.android', (context) async {
          final release = _releaseValues(context);
          final code = await _buildAndroid(
            projectDir: projectDir,
            flavor: flavor,
            target: target,
            buildName: release.buildName,
            buildNumber: release.buildNumber,
            engineCommit: release.engineCommit,
            keystorePath: args['keystore-path'] as String?,
            keystorePassword:
                args['keystore-password'] as String? ??
                Platform.environment['ZARVAN_KEYSTORE_PASSWORD'],
            keyAlias: args['key-alias'] as String?,
            keyPassword:
                args['key-password'] as String? ??
                Platform.environment['ZARVAN_KEY_PASSWORD'],
            splitPerAbi: args['split-per-abi'] as bool,
            verbose: verbose,
            dryRun: dryRun,
            context: context,
          );
          _throwOnFailure('Android build', code);
          return StepResult(outputs: _upstreamOutputs(context));
        }),
      if (buildIOS)
        _ReleaseStepHandler('release.ios', (context) async {
          if (!Platform.isMacOS) {
            _stepLog(context, 'Error: iOS builds require macOS.', error: true);
            throw StateError('iOS builds require macOS.');
          }
          final release = _releaseValues(context);
          final code = await _buildIOS(
            projectDir: projectDir,
            flavor: flavor,
            target: target,
            buildName: release.buildName,
            buildNumber: release.buildNumber,
            engineCommit: release.engineCommit,
            teamId: args['team-id'] as String?,
            provisioningProfile: args['provisioning-profile'] as String?,
            codesignIdentity: args['codesign-identity'] as String?,
            exportOptionsPlist: args['export-options-plist'] as String?,
            noCodesign: args['no-codesign'] as bool,
            verbose: verbose,
            dryRun: dryRun,
            context: context,
          );
          _throwOnFailure('iOS build', code);
          return StepResult(outputs: _upstreamOutputs(context));
        }),
    ];
    final result =
        await PipelineRunner(
          projectDirectory: projectDir.path,
          handlers: handlers,
        ).run(
          PipelineConfig(
            steps: steps,
            maxParallel: parallel && buildAndroid && buildIOS ? 2 : 1,
            onFailure: FailurePolicy.stop,
          ),
          onEvent: _writePipelineEvent,
        );
    if (result.succeeded) return 0;
    for (final step in result.steps.values) {
      if (step.state == PipelineStepState.failed) return step.exitCode ?? 1;
    }
    return 1;
  }

  Future<StepResult> _preflight(PipelineStepContext context) async {
    final projectDir = Directory(context.projectDirectory);
    if (!projectDir.existsSync()) {
      throw StateError('Project directory ${projectDir.path} does not exist.');
    }
    final pubspecFile = File(p.join(projectDir.path, 'pubspec.yaml'));
    if (!pubspecFile.existsSync()) {
      throw StateError('pubspec.yaml not found in ${projectDir.path}');
    }
    final pubspec = loadYaml(pubspecFile.readAsStringSync()) as Map;
    final pubspecVersion = pubspec['version'] as String? ?? '1.0.0+1';
    final versionParts = pubspecVersion.split('+');
    return StepResult(
      outputs: {
        'buildName': versionParts.isNotEmpty ? versionParts.first : '1.0.0',
        'buildNumber': versionParts.length > 1 ? versionParts[1] : '1',
        'engineCommit': resolveEngineCommit(projectDir.path),
      },
    );
  }

  _ReleaseValues _releaseValues(PipelineStepContext context) {
    final values = _upstreamOutputs(context);
    return _ReleaseValues(
      buildName:
          argResults!['build-name'] as String? ?? values['buildName'] as String,
      buildNumber:
          argResults!['build-number'] as String? ??
          values['buildNumber'] as String,
      engineCommit: values['engineCommit'] as String?,
    );
  }

  void _writePipelineEvent(PipelineEvent event) {
    if (_jsonOutput) {
      stdout.writeln(jsonEncode(event.toJson()));
      return;
    }
    final step = event.stepId == null ? '' : '[${event.stepId}] ';
    switch (event.kind) {
      case PipelineEventKind.pipelineStarted:
      case PipelineEventKind.pipelineSucceeded:
      case PipelineEventKind.pipelineFailed:
        break;
      case PipelineEventKind.stepStarted:
        stdout.writeln('${step}started');
      case PipelineEventKind.stepProgress:
        stdout.writeln(
          '$step${((event.progress ?? 0) * 100).round()}% ${event.message ?? ''}',
        );
      case PipelineEventKind.stepLog:
        final sink = event.stream == PipelineLogStream.stderr ? stderr : stdout;
        sink.writeln('$step${event.message ?? ''}');
      case PipelineEventKind.stepSucceeded:
        stdout.writeln('${step}succeeded');
      case PipelineEventKind.stepCacheHit:
        stdout.writeln('${step}cache hit');
      case PipelineEventKind.artifactPublished:
        stdout.writeln(
          '${step}artifact ${event.artifactPath} (${event.artifactSize} bytes, sha256 ${event.artifactSha256})',
        );
      case PipelineEventKind.stepFailed:
        stderr.writeln('${step}failed: ${event.message}');
      case PipelineEventKind.stepBlocked:
        stderr.writeln('${step}blocked: ${event.message}');
    }
  }

  Future<int> _buildAndroid({
    required Directory projectDir,
    String? flavor,
    required String target,
    required String buildName,
    required String buildNumber,
    String? engineCommit,
    String? keystorePath,
    String? keystorePassword,
    String? keyAlias,
    String? keyPassword,
    required bool splitPerAbi,
    required bool verbose,
    required bool dryRun,
    required PipelineStepContext context,
  }) async {
    String? gradle;
    for (final name in ['build.gradle.kts', 'build.gradle']) {
      final f = File(p.join(projectDir.path, 'android', 'app', name));
      if (f.existsSync()) {
        gradle = f.readAsStringSync();
        break;
      }
    }
    final plan = planAndroid(
      target: target,
      buildName: buildName,
      buildNumber: buildNumber,
      engineCommit: engineCommit,
      flavor: flavor,
      keystorePath: keystorePath,
      keystorePassword: keystorePassword,
      keyAlias: keyAlias,
      keyPassword: keyPassword,
      splitPerAbi: splitPerAbi,
      verbose: verbose,
      keystoreExists: keystorePath == null || File(keystorePath).existsSync(),
      gradleText: gradle,
    );
    return _execute(projectDir, plan, dryRun, context);
  }

  Future<int> _buildIOS({
    required Directory projectDir,
    String? flavor,
    required String target,
    required String buildName,
    required String buildNumber,
    String? engineCommit,
    String? teamId,
    String? provisioningProfile,
    String? codesignIdentity,
    String? exportOptionsPlist,
    required bool noCodesign,
    required bool verbose,
    required bool dryRun,
    required PipelineStepContext context,
  }) async {
    if (exportOptionsPlist != null && !File(exportOptionsPlist).existsSync()) {
      _stepLog(
        context,
        'Error: ExportOptions.plist not found at $exportOptionsPlist',
        error: true,
      );
      return 1;
    }
    final plan = planIos(
      target: target,
      buildName: buildName,
      buildNumber: buildNumber,
      engineCommit: engineCommit,
      flavor: flavor,
      teamId: teamId,
      provisioningProfile: provisioningProfile,
      codesignIdentity: codesignIdentity,
      exportOptionsPlist: exportOptionsPlist,
      noCodesign: noCodesign,
      verbose: verbose,
    );
    return _execute(projectDir, plan, dryRun, context);
  }

  /// Prints the plan's warnings and errors, writes its temporary files (removed again afterwards,
  /// since they can hold passwords), and runs its command.
  Future<int> _execute(
    Directory projectDir,
    ReleasePlan plan,
    bool dryRun,
    PipelineStepContext context,
  ) async {
    for (final w in plan.warnings) {
      _stepLog(context, 'Warning: $w');
    }
    if (!plan.ok) {
      for (final e in plan.errors) {
        _stepLog(context, 'Error: $e', error: true);
      }
      return 1;
    }
    final written = <File>[];
    try {
      if (!dryRun) {
        for (final entry in plan.writes.entries) {
          final f = File(p.join(projectDir.path, entry.key));
          f.parent.createSync(recursive: true);
          f.writeAsStringSync(entry.value);
          written.add(f);
        }
      } else {
        for (final path in plan.writes.keys) {
          _stepLog(context, '[dry-run] Would write $path');
        }
      }
      return await _runCommand(projectDir.path, plan.command, dryRun, context);
    } finally {
      for (final f in written) {
        if (f.existsSync()) f.deleteSync();
      }
    }
  }

  Future<int> _runCommand(
    String workingDir,
    List<String> args,
    bool dryRun,
    PipelineStepContext context,
  ) async {
    final cmd = args.join(' ');
    _stepLog(context, 'Running: $cmd');
    if (dryRun) {
      _stepLog(context, '[dry-run] Would execute in $workingDir');
      return 0;
    }

    final process = await Process.start(
      args.first,
      args.sublist(1),
      workingDirectory: workingDir,
      runInShell: Platform.isWindows,
    );

    final stdoutStream = _forwardCommandOutput(
      process.stdout,
      context,
      error: false,
    );
    final stderrStream = _forwardCommandOutput(
      process.stderr,
      context,
      error: true,
    );
    final exitCode = await process.exitCode;
    await Future.wait([stdoutStream, stderrStream]);

    if (exitCode != 0) {
      _stepLog(context, 'Command failed with exit code $exitCode', error: true);
    } else {
      _stepLog(context, 'Command completed successfully.');
    }
    return exitCode;
  }

  Future<void> _forwardCommandOutput(
    Stream<List<int>> stream,
    PipelineStepContext context, {
    required bool error,
  }) async {
    await for (final line
        in stream.transform(utf8.decoder).transform(const LineSplitter())) {
      _stepLog(context, line, error: error);
    }
  }

  void _stepLog(
    PipelineStepContext context,
    String message, {
    bool error = false,
  }) {
    context.emit(
      PipelineEvent(
        kind: PipelineEventKind.stepLog,
        stepId: context.step.id,
        timestamp: DateTime.now().toUtc(),
        message: message,
        stream: error ? PipelineLogStream.stderr : PipelineLogStream.stdout,
      ),
    );
  }
}

typedef _ReleaseStepAction =
    Future<StepResult> Function(PipelineStepContext context);

class _ReleaseStepHandler implements PipelineStepHandler {
  const _ReleaseStepHandler(this.type, this.action);

  @override
  final String type;
  final _ReleaseStepAction action;

  @override
  Future<StepResult> run(PipelineStepContext context) => action(context);
}

class _ReleaseValues {
  const _ReleaseValues({
    required this.buildName,
    required this.buildNumber,
    required this.engineCommit,
  });

  final String buildName;
  final String buildNumber;
  final String? engineCommit;
}

Map<String, Object?> _upstreamOutputs(PipelineStepContext context) {
  if (context.dependencyOutputs.isEmpty) return const {};
  return context.dependencyOutputs.values.first;
}

void _throwOnFailure(String label, int exitCode) {
  if (exitCode == 0) return;
  throw ProcessException(label, const [], '$label failed.', exitCode);
}
