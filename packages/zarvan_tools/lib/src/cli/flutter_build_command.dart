import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';
import 'package:zarvan_tools/build.dart';

import 'build_command.dart';
import 'build_console.dart';

/// Runs Flutter builds for ZARVAN packages and game projects through `zarvan`.
class FlutterBuildCommand extends Command<int> {
  FlutterBuildCommand({
    this.installAfterBuild = false,
    String? flutterExecutable,
  }) : flutterExecutable =
           flutterExecutable ??
           Platform.environment['ZARVAN_TOOL_FLUTTER'] ??
           'flutter' {
    argParser
      ..addOption(
        'project-dir',
        abbr: 'd',
        defaultsTo: '.',
        help: 'Flutter package or game project root.',
      )
      ..addOption(
        'config',
        defaultsTo: 'zarvan.build.yaml',
        help:
            'Optional project pipeline YAML path, relative to the project root.',
      )
      ..addOption(
        'cache-dir',
        defaultsTo: '.zarvan/cache/build',
        help: 'Trusted local or shared pipeline cache directory.',
      )
      ..addFlag('release', help: 'Build in release mode.', negatable: false)
      ..addFlag('profile', help: 'Build in profile mode.', negatable: false)
      ..addFlag('debug', help: 'Build in debug mode.', negatable: false)
      ..addFlag(
        'no-pub',
        help: 'Skip flutter pub get when the cached package graph is current.',
        negatable: false,
      )
      ..addFlag(
        'offline',
        help: 'Resolve Flutter dependencies from the local cache only.',
        negatable: false,
      )
      ..addFlag(
        'verbose',
        help: 'Enable verbose Flutter build output.',
        negatable: false,
      )
      ..addOption('build-profile', help: 'Select a named pipeline profile.')
      ..addOption('base-href', help: 'Base URL for web builds.')
      ..addOption('pwa-strategy', help: 'PWA strategy for web builds.')
      ..addOption('target', abbr: 't', help: 'Dart entrypoint to compile.')
      ..addOption('build-name', help: 'Application version name.')
      ..addOption('build-number', help: 'Application version number.')
      ..addOption(
        'device-id',
        help: 'Device ID to use when installing the build.',
      )
      ..addMultiOption(
        'dart-define',
        splitCommas: false,
        help: 'Compile-time environment value, KEY=VALUE. May be repeated.',
      )
      ..addMultiOption(
        'flutter-arg',
        splitCommas: false,
        help: 'Extra argument forwarded to Flutter. May be repeated.',
      )
      ..addOption(
        'console',
        defaultsTo: 'auto',
        allowed: ['auto', 'plain', 'pretty'],
        help: 'Console presentation mode.',
      )
      ..addFlag('no-color', negatable: false, help: 'Disable console colors.')
      ..addFlag('ascii', negatable: false, help: 'Use ASCII console symbols.')
      ..addFlag(
        'json',
        help: 'Write structured build events as JSON Lines to stdout.',
        defaultsTo: false,
      );
  }

  bool _jsonOutput = false;

  final bool installAfterBuild;

  /// Executable used for Flutter subprocesses.
  final String flutterExecutable;

  @override
  String get name => installAfterBuild ? 'build-install' : 'build-flutter';

  @override
  String get description => installAfterBuild
      ? 'Run the project pipeline, build a Flutter target, and install it on a connected device.'
      : 'Run the project pipeline, resolve dependencies, and build a Flutter target.';

  @override
  String get invocation => '${runner!.executableName} $name <target>';

  @override
  Future<int> run() async {
    final target = argResults!.rest.isEmpty ? null : argResults!.rest.first;
    if (target == null || argResults!.rest.length > 1) {
      usageException('Provide exactly one Flutter build target.');
    }
    _jsonOutput = argResults!['json'] as bool;
    final projectDirectory = p.absolute(argResults!['project-dir'] as String);
    if (!Directory(projectDirectory).existsSync()) {
      _emitError(
        'Project directory $projectDirectory does not exist.',
        code: 'PROJECT_NOT_FOUND',
      );
      return 1;
    }
    final configPath = argResults!['config'] as String;
    final pipelineConfig = File(
      p.isAbsolute(configPath)
          ? configPath
          : p.join(projectDirectory, configPath),
    );
    if (configPath != 'zarvan.build.yaml' && !pipelineConfig.existsSync()) {
      _emitError(
        'Pipeline config ${pipelineConfig.path} does not exist.',
        code: 'CONFIG_NOT_FOUND',
      );
      return 1;
    }
    final modeCount = [
      argResults!['release'] as bool,
      argResults!['profile'] as bool,
      argResults!['debug'] as bool,
    ].where((enabled) => enabled).length;
    if (modeCount > 1) usageException('Choose only one build mode.');

    final buildArgs = <String>['build', target];
    if (argResults!['no-pub'] as bool) buildArgs.add('--no-pub');
    if (argResults!['release'] as bool) buildArgs.add('--release');
    if (argResults!['profile'] as bool) buildArgs.add('--profile');
    if (argResults!['debug'] as bool) buildArgs.add('--debug');
    if (argResults!['verbose'] as bool) buildArgs.add('--verbose');
    for (final option in [
      'base-href',
      'pwa-strategy',
      'target',
      'build-name',
      'build-number',
    ]) {
      final value = argResults![option] as String?;
      if (value != null) buildArgs.addAll(['--$option', value]);
    }
    for (final value in argResults!['dart-define'] as List<String>) {
      buildArgs.addAll(['--dart-define', value]);
    }
    buildArgs.addAll(argResults!['flutter-arg'] as List<String>);

    final skipPub = argResults!['no-pub'] as bool;
    final offline = argResults!['offline'] as bool;
    if (skipPub && offline) {
      usageException('Choose either --offline or --no-pub.');
    }
    final refreshDependencies =
        !skipPub || _hasStalePackageGraph(projectDirectory);
    if (!buildArgs.contains('--no-pub')) buildArgs.add('--no-pub');
    final leading = [
      if (refreshDependencies)
        PipelineStepConfig(
          id: 'zarvan_flutter_pub',
          uses: 'zarvan.flutter',
          options: {
            'args': ['pub', 'get', if (offline) '--offline'],
          },
        ),
    ];
    final trailing = [
      PipelineStepConfig(
        id: 'zarvan_flutter_build',
        uses: 'zarvan.flutter',
        options: {'args': buildArgs},
      ),
      if (installAfterBuild)
        PipelineStepConfig(
          id: 'zarvan_flutter_install',
          uses: 'zarvan.flutter',
          options: {
            'args': [
              'install',
              if (argResults!['device-id'] != null) ...[
                '--device-id',
                argResults!['device-id'] as String,
              ],
            ],
          },
        ),
    ];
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
      final code = await BuildCommand(flutterExecutable: flutterExecutable)
          .runForProject(
            projectDirectory,
            configPath: configPath,
            buildProfile: argResults!['build-profile'] as String?,
            platform: target,
            cacheDirectory: argResults!['cache-dir'] as String,
            jsonOutput: _jsonOutput,
            consoleMode: argResults!['console'] as String,
            noColor: argResults!['no-color'] as bool,
            ascii: argResults!['ascii'] as bool,
            cancellation: cancellation,
            leadingSteps: leading,
            trailingSteps: trailing,
            allowMissingConfig: configPath == 'zarvan.build.yaml',
          );
      if (code == 0) {
        if (_jsonOutput) {
          _emitJson({'type': 'buildSucceeded', 'target': target});
        }
      }
      return code;
    } finally {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    }
  }

  bool _hasStalePackageGraph(String projectDirectory) {
    final pubspecFile = File(p.join(projectDirectory, 'pubspec.yaml'));
    final graphFile = File(
      p.join(projectDirectory, '.dart_tool', 'package_graph.json'),
    );
    if (!pubspecFile.existsSync()) return false;
    if (!graphFile.existsSync()) return true;
    try {
      final pubspec = loadYaml(pubspecFile.readAsStringSync());
      if (pubspec is! YamlMap || pubspec['name'] is! String) return true;
      final packageGraph = jsonDecode(graphFile.readAsStringSync());
      if (packageGraph is! Map<String, dynamic>) return true;
      final packages = packageGraph['packages'];
      if (packages is! List) return true;
      final root = packages.whereType<Map<String, dynamic>>().firstWhere(
        (package) => package['name'] == pubspec['name'],
        orElse: () => const {},
      );
      final graphDependencies = root['dependencies'];
      if (graphDependencies is! List) return true;
      final declaredDependencies = _dependencyNames(pubspec['dependencies']);
      final declaredDevDependencies = _dependencyNames(
        pubspec['dev_dependencies'],
      );
      final graphDevDependencies = root['devDependencies'];
      return !_sameNames(declaredDependencies, graphDependencies) ||
          !_sameNames(
            declaredDevDependencies,
            graphDevDependencies is List ? graphDevDependencies : const [],
          );
    } on Object {
      return true;
    }
  }

  Set<String> _dependencyNames(Object? dependencies) => dependencies is YamlMap
      ? dependencies.keys.whereType<String>().toSet()
      : <String>{};

  bool _sameNames(Set<String> expected, Object? actual) =>
      actual is List &&
      actual.length == expected.length &&
      actual.whereType<String>().toSet().containsAll(expected);

  void _emitJson(Map<String, Object?> payload) {
    stdout.writeln(jsonEncode({'version': 1, ...payload}));
  }

  void _emitError(String message, {String code = 'BUILD_ERROR'}) {
    if (_jsonOutput) {
      _emitJson({'type': 'error', 'code': code, 'message': message});
    } else {
      BuildConsole(
        mode: argResults!['console'] as String,
        noColor: argResults!['no-color'] as bool,
        ascii: argResults!['ascii'] as bool,
      ).error(message, code: code);
    }
  }
}
