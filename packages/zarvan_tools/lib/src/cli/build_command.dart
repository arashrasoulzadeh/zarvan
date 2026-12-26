import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';
import 'package:zarvan_tools/build.dart';
import '../build/process_tree.dart';

import 'asset_pipeline_steps.dart';
import 'build_console.dart';
import 'build_ops_command.dart';
import 'flutter_build_command.dart';

/// Runs a project's versioned pipeline configuration.
class BuildCommand extends Command<int> {
  bool _jsonOutput = false;
  bool _jsonSummary = false;
  late BuildConsole _console;
  String _cacheDirectory = '.zarvan/cache/build';
  int? _pipelineDurationMs;
  final Map<String, _StepSummary> _stepSummaries = {};
  final List<Map<String, Object?>> _publishedArtifacts = [];

  @override
  final String name = 'build';

  @override
  final String description =
      'Build a game for a platform or run its configured build pipeline.';

  /// Creates the `zarvan build` command.
  BuildCommand({String? flutterExecutable})
    : flutterExecutable =
          flutterExecutable ??
          Platform.environment['ZARVAN_TOOL_FLUTTER'] ??
          'flutter' {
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
        'release',
        help: 'Build the platform target in release mode.',
        negatable: false,
      )
      ..addFlag(
        'profile',
        help: 'Build the platform target in profile mode.',
        negatable: false,
      )
      ..addFlag(
        'debug',
        help: 'Build the platform target in debug mode.',
        negatable: false,
      )
      ..addFlag(
        'no-pub',
        help: 'Skip dependency resolution when the package graph is current.',
        negatable: false,
      )
      ..addFlag(
        'offline',
        help: 'Resolve Flutter dependencies from the local cache only.',
        negatable: false,
      )
      ..addFlag(
        'verbose',
        help: 'Enable verbose Flutter output during platform builds.',
        negatable: false,
      )
      ..addOption('build-profile', help: 'Select a named pipeline profile.')
      ..addFlag(
        'doctor',
        negatable: false,
        help: 'Check the locked build toolchain.',
      )
      ..addFlag(
        'profile-report',
        negatable: false,
        help: 'Report the recorded build critical path.',
      )
      ..addFlag(
        'watch',
        negatable: false,
        help: 'Rebuild on declared input changes.',
      )
      ..addFlag(
        'verify-reproducible',
        negatable: false,
        help: 'Compare two independently built artifacts.',
      )
      ..addOption(
        'first',
        help: 'First artifact for reproducibility comparison.',
      )
      ..addOption(
        'second',
        help: 'Second artifact for reproducibility comparison.',
      )
      ..addOption('explain-cache', help: 'Explain a step cache entry.')
      ..addOption('entrypoint', help: 'Dart entrypoint for a platform build.')
      ..addOption('base-href', help: 'Base URL for web builds.')
      ..addOption('pwa-strategy', help: 'PWA strategy for web builds.')
      ..addOption('build-name', help: 'Application version name.')
      ..addOption('build-number', help: 'Application version number.')
      ..addMultiOption(
        'dart-define',
        splitCommas: false,
        help: 'Compile-time KEY=VALUE.',
      )
      ..addMultiOption(
        'flutter-arg',
        splitCommas: false,
        help: 'Extra Flutter argument.',
      )
      ..addFlag(
        'json-summary',
        help: 'Write a single compact JSON summary at the end of the run.',
        negatable: false,
      )
      ..addFlag(
        'plan',
        negatable: false,
        help: 'Inspect the build without executing it.',
      )
      ..addFlag(
        'preflight',
        negatable: false,
        help: 'Check local build prerequisites.',
      )
      ..addOption(
        'resume',
        help:
            'Resume a failed or incomplete pipeline run using verified cache entries.',
      )
      ..addOption(
        'compare',
        help: 'Compare this historical run with --against.',
      )
      ..addOption('against', help: 'Second run ID for --compare.')
      ..addOption(
        'diagnose',
        help: 'Report structured failures for a historical run.',
      )
      ..addOption(
        'cache-dir',
        defaultsTo: '.zarvan/cache/build',
        help: 'Trusted local or shared cache directory.',
      )
      ..addOption(
        'console',
        defaultsTo: 'auto',
        allowed: ['auto', 'plain', 'pretty'],
        help: 'Console presentation mode.',
      )
      ..addFlag(
        'ascii',
        negatable: false,
        help: 'Use ASCII symbols in the console.',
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
        help:
            'Remove cache entries older than this many days (with --prune-cache).',
      )
      ..addOption(
        'cache-max-bytes',
        help:
            'Evict oldest cache entries until total size is within this byte limit.',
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
      ..addOption(
        'run-id',
        help: 'Select a run for history or artifact export.',
      )
      ..addFlag(
        'retain-artifacts',
        help: 'Retain copies of declared outputs for later export.',
        negatable: false,
      )
      ..addOption(
        'export-artifact',
        help: 'Export a retained output by its declared path.',
      )
      ..addOption(
        'artifact-step',
        help: 'Publishing step ID for artifact export.',
      )
      ..addOption(
        'destination',
        help: 'New local path for the exported artifact.',
      )
      ..addFlag(
        'cache',
        defaultsTo: true,
        help: 'Enable cache reads and writes; --no-cache disables both.',
      )
      ..addMultiOption(
        'target',
        help: 'Run only these steps and their prerequisites.',
      )
      ..addMultiOption(
        'rerun-step',
        help: 'Bypass cached results for these steps and their dependents.',
      );
  }

  /// Flutter executable used for platform builds.
  final String flutterExecutable;

  static const _platformTargets = {
    'web',
    'android',
    'apk',
    'appbundle',
    'ios',
    'ipa',
    'macos',
    'windows',
    'linux',
  };

  static const _platformOptions = {
    'release',
    'profile',
    'debug',
    'no-pub',
    'offline',
    'verbose',
    'entrypoint',
    'base-href',
    'pwa-strategy',
    'build-name',
    'build-number',
    'dart-define',
    'flutter-arg',
  };

  Future<int?> _runAssistance(String projectDirectory) async {
    final args = argResults!;
    final plan = args['plan'] as bool;
    final preflight = args['preflight'] as bool;
    final compare = args['compare'] as String?;
    final against = args['against'] as String?;
    final diagnose = args['diagnose'] as String?;
    if (!plan &&
        !preflight &&
        compare == null &&
        against == null &&
        diagnose == null) {
      return null;
    }
    if ([
              plan,
              preflight,
              compare != null,
              diagnose != null,
            ].where((v) => v).length !=
            1 ||
        (compare == null) != (against == null) ||
        args['resume'] != null) {
      return _usageError(
        'Choose one of --plan, --preflight, --compare with --against, or --diagnose.',
      );
    }
    const incompatible = {
      'dry-run',
      'history',
      'schema',
      'capabilities',
      'explain',
      'prune-cache',
      'export-artifact',
      'rerun-step',
      'retain-artifacts',
      'cache',
    };
    if (incompatible.any(args.wasParsed)) {
      return _usageError(
        'Build assistance cannot be combined with pipeline execution or maintenance controls.',
      );
    }
    if (!Directory(projectDirectory).existsSync()) {
      _writeError(
        'Project directory does not exist.',
        code: 'PROJECT_NOT_FOUND',
      );
      return 1;
    }
    void report(Map<String, Object?> value) {
      stdout.writeln(
        _jsonOutput || _jsonSummary
            ? jsonEncode(value)
            : const JsonEncoder.withIndent('  ').convert(value),
      );
    }

    try {
      if (compare != null || diagnose != null) {
        if (args.rest.isNotEmpty ||
            _platformOptions.any(args.wasParsed) ||
            (args['target'] as List<String>).isNotEmpty) {
          return _usageError(
            'History reports cannot be combined with build targets or options.',
          );
        }
        final history = await PipelineHistory.read(
          File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl')),
        );
        final first = history.find(compare ?? diagnose!);
        final second = against == null ? null : history.find(against);
        if (first == null || (compare != null && second == null)) {
          _writeError(
            'A requested build run was not found.',
            code: 'UNKNOWN_RUN',
          );
          return 1;
        }
        const assistance = PipelineBuildAssistance();
        report(
          compare == null
              ? assistance.diagnose(first)
              : assistance.compare(first, second!),
        );
        return 0;
      }
      if (args.rest.length > 1)
        return _usageError('Provide at most one platform target.');
      final configPath = args['config'] as String;
      final file = File(
        p.isAbsolute(configPath)
            ? configPath
            : p.join(projectDirectory, configPath),
      );
      String? target = args.rest.firstOrNull;
      if (target == null &&
          (args['target'] as List<String>).isEmpty &&
          file.existsSync()) {
        final root = loadYaml(file.readAsStringSync());
        if (root is YamlMap && root['gameBuild'] is YamlMap) {
          final value = (root['gameBuild'] as YamlMap)['defaultTarget'];
          if (value != null && value is! String) {
            return _usageError(
              'gameBuild.defaultTarget must be a platform target.',
            );
          }
          target = value as String?;
        }
      }
      if (target != null && !_platformTargets.contains(target)) {
        return _usageError('Unknown platform target "$target".');
      }
      if (target == null && _platformOptions.any(args.wasParsed)) {
        return _usageError('Platform options require a platform target.');
      }
      if (target != null && (args['target'] as List<String>).isNotEmpty) {
        return _usageError(
          '--target selects pipeline steps and cannot accompany a platform target.',
        );
      }
      if (!file.existsSync() &&
          (target == null || configPath != 'zarvan.build.yaml')) {
        _writeError(
          'Pipeline config ${file.path} does not exist.',
          code: 'CONFIG_NOT_FOUND',
        );
        return 1;
      }
      PipelineConfig? config;
      Map<String, Object?>? pipelinePlan;
      if (file.existsSync()) {
        config = PipelineConfig.fromYaml(
          file.readAsStringSync(),
          profile: argResults!['build-profile'] as String?,
        );
        pipelinePlan = await const PipelineBuildAssistance().plan(
          runner: _createRunner(projectDirectory),
          config: config,
          cache: FilePipelineCache(
            projectDirectory: projectDirectory,
            directory: _cacheDirectory,
          ),
          targets: (args['target'] as List<String>).toSet(),
          durationHints: await _loadDurationHints(projectDirectory),
        );
      }
      if (plan) {
        report({
          'version': 1,
          'platformTarget': target == 'android' ? 'appbundle' : target,
          'phases': [
            if (target != null) 'resolve-dependencies',
            if (config != null) 'project-pipeline',
            if (target != null) 'flutter-build',
          ],
          if (pipelinePlan != null) 'pipeline': pipelinePlan,
          'notes': [
            'Cache results for dependent steps and tool versions are resolved during execution.',
          ],
        });
        return 0;
      }
      final checks = <Map<String, Object?>>[];
      void check(String id, bool ok, String action, {bool warning = false}) {
        checks.add({
          'id': id,
          'status': ok ? 'ok' : (warning ? 'warning' : 'error'),
          if (!ok) 'suggestedAction': action,
        });
      }

      if (target != null) {
        check(
          'flutter',
          _executableExists(flutterExecutable, projectDirectory),
          'Install Flutter or add its executable to PATH.',
        );
        check(
          'pubspec',
          File(p.join(projectDirectory, 'pubspec.yaml')).existsSync(),
          'Select a Flutter project root.',
        );
        final host = switch (target) {
          'ios' || 'ipa' || 'macos' => Platform.isMacOS,
          'windows' => Platform.isWindows,
          'linux' => Platform.isLinux,
          _ => true,
        };
        check(
          'host-platform',
          host,
          'Build on a host supported by Flutter for this target.',
        );
        if (_executableExists(flutterExecutable, projectDirectory)) {
          final versions = await _flutterVersions(projectDirectory);
          check(
            'flutter-version',
            versions != null,
            'Run flutter --version --machine and repair the Flutter SDK.',
            warning: true,
          );
          if (versions != null) {
            final pubspec = File(p.join(projectDirectory, 'pubspec.yaml'));
            if (pubspec.existsSync()) {
              final yaml = loadYaml(await pubspec.readAsString());
              final environment = yaml is YamlMap ? yaml['environment'] : null;
              if (environment is YamlMap) {
                for (final name in ['sdk', 'flutter']) {
                  final constraint = environment[name];
                  final version = versions[name];
                  if (constraint is String && version != null) {
                    bool compatible;
                    try {
                      compatible = VersionConstraint.parse(
                        constraint,
                      ).allows(Version.parse(version));
                    } on FormatException {
                      compatible = false;
                    }
                    check(
                      'sdk-constraint:$name',
                      compatible,
                      'Select an SDK satisfying the pubspec $name constraint.',
                    );
                  }
                }
              }
            }
          }
        }
        if (target == 'android' || target == 'apk' || target == 'appbundle') {
          final home = Platform.environment['HOME'] ?? '';
          final sdkRoots = [
            if (Platform.environment['ANDROID_SDK_ROOT'] != null)
              Platform.environment['ANDROID_SDK_ROOT']!,
            if (Platform.environment['ANDROID_HOME'] != null)
              Platform.environment['ANDROID_HOME']!,
            if (Platform.isMacOS) p.join(home, 'Library', 'Android', 'sdk'),
            if (Platform.isLinux) p.join(home, 'Android', 'Sdk'),
            if (Platform.isWindows &&
                Platform.environment['LOCALAPPDATA'] != null)
              p.join(Platform.environment['LOCALAPPDATA']!, 'Android', 'Sdk'),
          ];
          final sdkFound = sdkRoots.any(
            (root) =>
                Directory(p.join(root, 'platforms')).existsSync() &&
                Directory(p.join(root, 'build-tools')).existsSync(),
          );
          check(
            'android-sdk',
            sdkFound,
            'Verify the Android SDK path in Flutter or set ANDROID_HOME.',
            warning: true,
          );
        }
        if (host && (target == 'ios' || target == 'ipa' || target == 'macos')) {
          check(
            'xcodebuild',
            _executableExists('xcodebuild', projectDirectory),
            'Install and select Xcode command-line tools.',
          );
        }
        if (target == 'android' ||
            target == 'apk' ||
            target == 'appbundle' ||
            target == 'ipa') {
          check(
            'signing',
            false,
            'Verify release signing in the platform project.',
            warning: true,
          );
        }
      }
      if (config != null) {
        final selected = _createRunner(projectDirectory)
            .inspect(config, targets: (args['target'] as List<String>).toSet())
            .config
            .steps;
        for (final step in selected.where((s) => s.uses == 'command')) {
          final command = step.options['command'];
          final cwd = step.options['cwd'];
          final root = cwd is String
              ? (p.isAbsolute(cwd) ? cwd : p.join(projectDirectory, cwd))
              : projectDirectory;
          check(
            'command:${step.id}',
            command is String && _executableExists(command, root),
            'Check the configured command and PATH.',
          );
        }
      }
      final ok = checks.every((check) => check['status'] != 'error');
      report({
        'version': 1,
        'ready': ok,
        'platformTarget': target,
        'checks': checks,
        'notes': [
          'SDK constraints are checked when version information is available. Verify signing with platform tools.',
        ],
      });
      return ok ? 0 : 1;
    } on Object catch (error) {
      _writeError('Could not inspect build: $error', code: 'INSPECTION_FAILED');
      return 1;
    }
  }

  Future<Map<String, String>?> _flutterVersions(String cwd) async {
    Process? process;
    try {
      process = await Process.start(
        flutterExecutable,
        ['--version', '--machine'],
        workingDirectory: cwd,
        runInShell: Platform.isWindows,
      );
      final output = process.stdout.transform(utf8.decoder).join();
      final errors = process.stderr.drain<void>();
      final code = await process.exitCode.timeout(const Duration(seconds: 20));
      final text = await output;
      await errors;
      if (code != 0) return null;
      final data = jsonDecode(text) as Map<String, dynamic>;
      final dart = (data['dartSdkVersion'] as String?)?.split(' ').first;
      final flutter = data['frameworkVersion'] as String?;
      if (dart == null || flutter == null) return null;
      return {'sdk': dart, 'flutter': flutter};
    } on Object {
      if (process != null) await terminateBuildProcess(process);
      return null;
    }
  }

  bool _executableExists(String executable, String cwd) {
    final candidates = executable.contains('/') || executable.contains('\\')
        ? [p.isAbsolute(executable) ? executable : p.join(cwd, executable)]
        : (Platform.environment['PATH'] ?? '')
              .split(Platform.isWindows ? ';' : ':')
              .where((dir) => dir.isNotEmpty)
              .map((dir) => p.join(dir, executable));
    for (final candidate in candidates) {
      for (final path in [
        candidate,
        if (Platform.isWindows) '$candidate.exe',
        if (Platform.isWindows) '$candidate.bat',
        if (Platform.isWindows) '$candidate.cmd',
      ]) {
        final file = File(path);
        if (file.existsSync() &&
            (Platform.isWindows || (file.statSync().mode & 0x49) != 0)) {
          return true;
        }
      }
    }
    return false;
  }

  Future<int?> _tryPlatformBuild(String projectDirectory) async {
    final args = argResults!;
    if (args.rest.length > 1) {
      return _usageError('Provide at most one platform target.');
    }
    final explicitTarget = args.rest.isEmpty ? null : args.rest.single;
    final pipelineControls = {
      'json-summary',
      'capabilities',
      'schema',
      'dry-run',
      'format',
      'explain',
      'prune-cache',
      'cache-max-age-days',
      'cache-max-bytes',
      'history',
      'latest',
      'limit',
      'status',
      'step',
      'run-id',
      'retain-artifacts',
      'export-artifact',
      'artifact-step',
      'destination',
      'cache',
      'target',
      'rerun-step',
      'resume',
    }.any(args.wasParsed);
    final platformOptions = _platformOptions.any(args.wasParsed);
    if (explicitTarget == null && pipelineControls) {
      if (platformOptions) {
        return _usageError(
          'Platform options cannot be combined with pipeline controls.',
        );
      }
      return null;
    }
    if (explicitTarget != null && pipelineControls) {
      return _usageError(
        'Platform targets cannot be combined with pipeline controls.',
      );
    }
    String? target = explicitTarget;
    final configPath = args['config'] as String;
    final configFile = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (target == null && configFile.existsSync()) {
      try {
        final root = loadYaml(configFile.readAsStringSync());
        if (root is YamlMap && root.containsKey('gameBuild')) {
          final gameBuild = root['gameBuild'];
          if (gameBuild is! YamlMap) {
            return _usageError('gameBuild must be a mapping.');
          }
          final value = gameBuild['defaultTarget'];
          if (value != null && value is! String) {
            return _usageError(
              'gameBuild.defaultTarget must be a platform target.',
            );
          }
          target = value as String?;
        }
      } on YamlException {
        // The pipeline parser reports invalid YAML with its standard error code.
      } on FileSystemException {
        // The pipeline parser reports invalid YAML with its standard error code.
      }
    }
    if (target == null) {
      if (platformOptions) {
        return _usageError(
          'Provide a platform target or configure gameBuild.defaultTarget.',
        );
      }
      return null;
    }
    if (!_platformTargets.contains(target)) {
      return _usageError(
        'Unknown platform target "$target". Choose ${_platformTargets.join(', ')}.',
      );
    }
    if (args['json-summary'] as bool) {
      return _usageError(
        '--json-summary is available for pipeline builds only.',
      );
    }
    final forwarded = <String>[
      'build-flutter',
      target == 'android' ? 'appbundle' : target,
      '--project-dir=$projectDirectory',
      '--config=$configPath',
      '--cache-dir=${args['cache-dir']}',
      if (args['json'] as bool) '--json',
      '--console=${args['console']}',
      if (args['no-color'] as bool) '--no-color',
      if (args['ascii'] as bool) '--ascii',
      for (final flag in [
        'release',
        'profile',
        'debug',
        'no-pub',
        'offline',
        'verbose',
      ])
        if (args[flag] as bool) '--$flag',
      if (args['entrypoint'] != null) '--target=${args['entrypoint']}',
      for (final option in [
        'build-profile',
        'base-href',
        'pwa-strategy',
        'build-name',
        'build-number',
      ])
        if (args[option] != null) '--$option=${args[option]}',
      for (final option in ['dart-define', 'flutter-arg'])
        for (final value in args[option] as List<String>) '--$option=$value',
    ];
    final runner = CommandRunner<int>('zarvan', 'Build a game')
      ..addCommand(FlutterBuildCommand(flutterExecutable: flutterExecutable));
    return await runner.run(forwarded) ?? 1;
  }

  @override
  Future<int> run() async {
    final projectDirectory = p.absolute(argResults!['project-dir'] as String);
    _jsonOutput = argResults!['json'] as bool;
    _jsonSummary = argResults!['json-summary'] as bool;
    _console = BuildConsole(
      mode: argResults!['console'] as String,
      noColor: argResults!['no-color'] as bool,
      ascii: argResults!['ascii'] as bool,
    );
    _cacheDirectory = argResults!['cache-dir'] as String;
    if (_jsonOutput && _jsonSummary) {
      return _usageError('Choose either --json or --json-summary, not both.');
    }
    final aliases = <String, bool>{
      'doctor': argResults!['doctor'] as bool,
      'profile': argResults!['profile-report'] as bool,
      'watch': argResults!['watch'] as bool,
      'verify': argResults!['verify-reproducible'] as bool,
    }.entries.where((e) => e.value).map((e) => e.key).toList();
    if (aliases.length > 1) return _usageError('Choose one build operation.');
    if (aliases.isNotEmpty) {
      final op = aliases.single;
      final runner = CommandRunner<int>('zarvan', 'Build operations')
        ..addCommand(BuildOpsCommand());
      return await runner.run([
            'build-ops',
            op,
            '--project-dir=$projectDirectory',
            if (argResults!['run-id'] != null)
              '--run-id=${argResults!['run-id']}',
            if (argResults!['build-profile'] != null)
              '--build-profile=${argResults!['build-profile']}',
            if (argResults!['first'] != null) '--first=${argResults!['first']}',
            if (argResults!['second'] != null)
              '--second=${argResults!['second']}',
            if (op == 'watch' && argResults!.rest.isNotEmpty)
              '--platform=${argResults!.rest.first}',
          ]) ??
          1;
    }
    final assistance = await _runAssistance(projectDirectory);
    if (assistance != null) return assistance;
    final platformResult = await _tryPlatformBuild(projectDirectory);
    if (platformResult != null) return platformResult;
    final configPath = argResults!['config'] as String;
    final dryRun = argResults!['dry-run'] as bool;
    final format = argResults!['format'] as String;
    final explainStep =
        (argResults!['explain-cache'] ?? argResults!['explain']) as String?;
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
    final resume = argResults!['resume'] as String?;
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
      return usageFail(
        'Choose only one inspection, maintenance, or export mode.',
      );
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
    if ((latest ||
            limitRaw != null ||
            statusFilter != null ||
            stepFilter != null) &&
        !history) {
      return usageFail(
        '--latest, --limit, --status, and --step require --history.',
      );
    }
    if (artifact == null && (step != null || destination != null)) {
      return usageFail(
        '--artifact-step and --destination require --export-artifact.',
      );
    }
    Set<String> requiredCache = const {};
    if (resume != null) {
      if (!useCache ||
          rerunSteps.isNotEmpty ||
          dryRun ||
          targets.isNotEmpty ||
          history ||
          capabilities ||
          schema ||
          pruneCache ||
          explainStep != null ||
          artifact != null) {
        return usageFail(
          '--resume requires a full pipeline build with caching enabled.',
        );
      }
      final previousHistory = await PipelineHistory.read(
        File(p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl')),
      );
      final previous = previousHistory.find(resume);
      if (previous == null ||
          previous.status == PipelineHistoryStatus.succeeded) {
        _writeError(
          'Resume requires a failed or incomplete run.',
          code: 'INVALID_RESUME_RUN',
        );
        return 1;
      }
      requiredCache = previous.steps.entries
          .where((entry) => entry.value == PipelineStepState.succeeded)
          .map((entry) => entry.key)
          .toSet();
    }
    if (artifact != null) {
      if (runId == null || step == null || destination == null) {
        return usageFail(
          'Artifact export requires --run-id, --artifact-step and --destination.',
        );
      }
      return _exportArtifact(
        projectDirectory,
        runId,
        step,
        artifact,
        destination,
      );
    }
    if (schema) {
      stdout.writeln(
        const JsonEncoder.withIndent('  ').convert(_pipelineJsonSchema()),
      );
      return 0;
    }
    if (pruneCache) {
      final maxAgeDays = maxAgeDaysRaw == null
          ? null
          : int.tryParse(maxAgeDaysRaw);
      final maxBytes = maxBytesRaw == null ? null : int.tryParse(maxBytesRaw);
      if (maxAgeDaysRaw != null && (maxAgeDays == null || maxAgeDays < 0)) {
        return usageFail(
          '--cache-max-age-days must be a non-negative integer.',
        );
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
        buildProfile: argResults!['build-profile'] as String?,
        jsonOutput: _jsonOutput,
        jsonSummary: _jsonSummary,
        consoleMode: argResults!['console'] as String,
        noColor: argResults!['no-color'] as bool,
        ascii: argResults!['ascii'] as bool,
        cancellation: cancellation,
        dryRun: dryRun,
        format: format,
        retainArtifacts: retain,
        useCache: useCache,
        targets: targets,
        rerunSteps: rerunSteps,
        cacheDirectory: _cacheDirectory,
        requireCacheForSteps: requiredCache,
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
    String? buildProfile,
    String? platform,
    bool jsonOutput = false,
    bool jsonSummary = false,
    String consoleMode = 'auto',
    bool noColor = false,
    bool ascii = false,
    PipelineCancellation? cancellation,
    bool dryRun = false,
    String format = 'text',
    bool retainArtifacts = false,
    bool useCache = true,
    Set<String> targets = const {},
    Set<String> rerunSteps = const {},
    String cacheDirectory = '.zarvan/cache/build',
    Set<String> requireCacheForSteps = const {},
    List<PipelineStepConfig> leadingSteps = const [],
    List<PipelineStepConfig> trailingSteps = const [],
    bool allowMissingConfig = false,
  }) async {
    projectDirectory = p.absolute(projectDirectory);
    _jsonOutput = jsonOutput;
    _jsonSummary = jsonSummary;
    _console = BuildConsole(mode: consoleMode, noColor: noColor, ascii: ascii);
    _stepSummaries.clear();
    _publishedArtifacts.clear();
    _pipelineDurationMs = null;

    final configFile = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (buildProfile != null && !configFile.existsSync()) {
      _writeError(
        'A build profile requires a pipeline configuration.',
        code: 'CONFIG_NOT_FOUND',
      );
      return 1;
    }
    if (!Directory(projectDirectory).existsSync()) {
      _writeError(
        'Project directory $projectDirectory does not exist.',
        code: 'PROJECT_NOT_FOUND',
        hint: 'Pass an existing directory with --project-dir.',
      );
      return 1;
    }
    if (!configFile.existsSync() && !allowMissingConfig) {
      _writeError(
        'Pipeline config ${configFile.path} does not exist.',
        code: 'CONFIG_NOT_FOUND',
        hint: 'Create zarvan.build.yaml or pass --config <path>.',
      );
      return 1;
    }

    final PipelineConfig projectConfig;
    try {
      projectConfig = configFile.existsSync()
          ? PipelineConfig.fromYaml(
              configFile.readAsStringSync(),
              profile: buildProfile,
              platform: platform,
            )
          : PipelineConfig(steps: const []);
    } on Object catch (error) {
      _writeError(
        'Error reading pipeline config: $error',
        code: 'CONFIG_INVALID',
        hint: 'Run `zarvan build --schema` to inspect the valid YAML schema.',
      );
      return 1;
    }

    final hookIds = projectConfig.hooks.values.expand((ids) => ids).toSet();
    final config = projectConfig.withSteps([
      ...leadingSteps,
      for (final step in projectConfig.steps)
        if (!hookIds.contains(step.id) &&
            step.needs.isEmpty &&
            leadingSteps.isNotEmpty)
          step.withNeeds([leadingSteps.last.id])
        else
          step,
      for (var index = 0; index < trailingSteps.length; index++)
        trailingSteps[index].withNeeds([
          ...trailingSteps[index].needs,
          if (index == 0) ...[
            ...leadingSteps.map((step) => step.id),
            ...projectConfig.steps
                .where((step) => !hookIds.contains(step.id))
                .map((step) => step.id),
          ] else
            trailingSteps[index - 1].id,
        ]),
    ]);

    final PipelineResult result;
    try {
      final cache = FilePipelineCache(
        projectDirectory: projectDirectory,
        directory: cacheDirectory,
      );
      final runner = _createRunner(
        projectDirectory,
        retainArtifacts: retainArtifacts,
        cache: useCache ? remoteCacheFromEnvironment(cache) : cache,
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

      final lock = File(p.join(projectDirectory, 'zarvan.toolchain.lock.json'));
      if (lock.existsSync()) {
        final expected = readToolchainLock(await lock.readAsString());
        final check = await inspectToolchain({
          for (final name in expected.keys)
            name:
                Platform.environment['ZARVAN_TOOL_${name.toUpperCase()}'] ??
                (name == 'flutter' ? flutterExecutable : name),
        }, expected: expected);
        if (check['healthy'] != true) {
          _console.close();
          _writeError(
            'Toolchain differs from zarvan.toolchain.lock.json: ${jsonEncode(check)}',
            code: 'TOOLCHAIN_MISMATCH',
            hint: 'Run zarvan build --doctor.',
          );
          return 1;
        }
      }
      final durationHints = await _loadDurationHints(projectDirectory);
      result = await runner.run(
        config,
        onEvent: _writeEvent,
        cancellation: cancellation,
        useCache: useCache,
        targets: targets,
        rerunSteps: rerunSteps,
        requireCacheForSteps: requireCacheForSteps,
        stepDurationHints: durationHints,
      );
    } on Object catch (error) {
      _console.close();
      _writeError('Pipeline could not run: $error', code: 'PIPELINE_ERROR');
      return 1;
    }
    _console.close();
    final exitCode = result.cancelled ? 130 : (result.succeeded ? 0 : 1);
    if (_jsonSummary) {
      _writeJsonSummary(result, exitCode);
    } else if (!_jsonOutput) {
      _console.finish(result);
    }
    return exitCode;
  }

  Future<Map<String, int>> _loadDurationHints(String projectDirectory) async {
    try {
      final file = File(
        p.join(projectDirectory, '.zarvan', 'build', 'runs.jsonl'),
      );
      if (!file.existsSync()) return const {};
      final history = await PipelineHistory.read(file);
      final hints = <String, int>{};
      for (final run in history.runs) {
        for (final event in run.events.reversed) {
          if (event.kind == PipelineEventKind.stepSucceeded &&
              event.cacheStatus != PipelineCacheStatus.hit &&
              event.stepId != null &&
              event.durationMs != null) {
            hints.putIfAbsent(event.stepId!, () => event.durationMs!);
          }
        }
      }
      return hints;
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
      config = PipelineConfig.fromYaml(
        configFile.readAsStringSync(),
        profile: argResults!['build-profile'] as String?,
      );
    } on Object catch (error) {
      _writeError(
        'Error reading pipeline config: $error',
        code: 'CONFIG_INVALID',
      );
      return 1;
    }
    final step = config.steps.where((s) => s.id == stepId).firstOrNull;
    if (step == null) {
      _writeError('Unknown step "$stepId".', code: 'UNKNOWN_STEP');
      return 1;
    }
    final cache = FilePipelineCache(
      projectDirectory: projectDirectory,
      directory: _cacheDirectory,
    );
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
      stdout.writeln(
        '  needs: ${step.needs.isEmpty ? '(none)' : step.needs.join(', ')}',
      );
      stdout.writeln(
        '  inputs: ${step.inputs.isEmpty ? '(none)' : step.inputs.join(', ')}',
      );
      stdout.writeln(
        '  outputs: ${step.outputs.isEmpty ? '(none)' : step.outputs.join(', ')}',
      );
      stdout.writeln(
        '  cache: ${probe.hit ? 'hit' : 'miss'} (${probe.reason})',
      );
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
      final cache = FilePipelineCache(
        projectDirectory: projectDirectory,
        directory: _cacheDirectory,
      );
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
      _writeError(
        'Could not read build history: $error',
        code: 'HISTORY_ERROR',
      );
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
    handlers: [
      const CommandStepHandler(),
      const ZarvanAssetValidateStepHandler(),
      const ZarvanAssetPackStepHandler(),
      const ZarvanRemoteAssetManifestStepHandler(),
      FlutterStepHandler(executable: flutterExecutable),
      ...builtInPipelineModules(),
      ...buildExtensionHandlers(),
      ...installedBuildPlugins(),
    ],
    cache:
        cache ??
        FilePipelineCache(
          projectDirectory: projectDirectory,
          directory: _cacheDirectory,
        ),
    eventLogFile: '.zarvan/build/runs.jsonl',
    artifactStore: retainArtifacts
        ? FilePipelineArtifactStore(projectDirectory: projectDirectory)
        : null,
  );

  void _recordSummaryEvent(PipelineEvent event) {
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
        summary.diagnostic = event.diagnostic;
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
    } else {
      _console.write(event);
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
            if (_stepSummaries[entry.key]?.diagnostic != null)
              'diagnostic': _stepSummaries[entry.key]!.diagnostic!.toJson(),
            if (_stepSummaries[entry.key]?.errorTail.isNotEmpty ?? false)
              'errorTail': _stepSummaries[entry.key]!.errorTail,
          },
      },
      'artifacts': _publishedArtifacts,
    };
    stdout.writeln(jsonEncode(summary));
  }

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
          'diagnostic': PipelineDiagnostic(
            code: code,
            message: message,
            suggestedActions: hint == null ? const [] : [hint],
          ).toJson(),
        }),
      );
    } else {
      _console.error(message, code: code, hint: hint, exitCode: exitCode);
    }
  }
}

class _StepSummary {
  PipelineStepState state = PipelineStepState.pending;
  int? durationMs;
  int? exitCode;
  String? errorMessage;
  PipelineDiagnostic? diagnostic;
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
    'profiles': {
      'type': 'object',
      'additionalProperties': {'type': 'object'},
    },
    'gameBuild': {
      'type': 'object',
      'properties': {
        'defaultTarget': {
          'type': 'string',
          'enum': BuildCommand._platformTargets.toList(),
        },
      },
    },
    'pipeline': {
      'type': 'object',
      'required': ['steps'],
      'properties': {
        'profile': {'type': 'string'},
        'plugins': {
          'type': 'object',
          'additionalProperties': {'type': 'object'},
        },
        'secrets': {
          'type': 'object',
          'additionalProperties': {'type': 'string'},
        },
        'hooks': {
          'type': 'object',
          'properties': {
            for (final phase in ['before', 'after', 'onFailure', 'finally'])
              phase: {
                'type': 'array',
                'items': {'type': 'string'},
              },
          },
          'additionalProperties': false,
        },
        'maxParallel': {'type': 'integer', 'minimum': 1, 'default': 4},
        'resourceLimits': {
          'type': 'object',
          'additionalProperties': {'type': 'integer', 'minimum': 1},
        },
        'onFailure': {
          'type': 'string',
          'enum': ['stop', 'continue'],
        },
        'steps': {
          'type': 'object',
          'additionalProperties': {
            'type': 'object',
            'required': ['uses'],
            'properties': {
              'uses': {'type': 'string'},
              'when': {
                'description':
                    'Boolean or structured condition using all, any, not, profile, platform, env or output.',
              },
              'matrix': {
                'type': 'object',
                'additionalProperties': {
                  'type': 'array',
                  'items': {'type': 'string'},
                  'minItems': 1,
                },
              },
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
              'resourceCosts': {
                'type': 'object',
                'additionalProperties': {'type': 'integer', 'minimum': 1},
              },
              'cacheEnv': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'cacheTools': {
                'type': 'array',
                'items': {'type': 'string'},
              },
              'onFailure': {
                'type': 'string',
                'enum': ['stop', 'continue'],
              },
              'timeoutSeconds': {'type': 'integer', 'minimum': 1},
              'maxAttempts': {'type': 'integer', 'minimum': 1, 'default': 1},
              'retryDelaySeconds': {
                'type': 'integer',
                'minimum': 0,
                'default': 0,
              },
              'with': {'type': 'object'},
            },
          },
        },
      },
    },
  },
};
