import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import 'build_command.dart';

/// Runs Flutter builds for ZARVAN packages and game projects through `zarvan`.
class FlutterBuildCommand extends Command<int> {
  FlutterBuildCommand({
    this.installAfterBuild = false,
    this.flutterExecutable = 'flutter',
  }) {
    argParser
      ..addOption(
        'project-dir',
        abbr: 'd',
        defaultsTo: '.',
        help: 'Flutter package or game project root.',
      )
      ..addFlag('release', help: 'Build in release mode.', negatable: false)
      ..addFlag('profile', help: 'Build in profile mode.', negatable: false)
      ..addFlag('debug', help: 'Build in debug mode.', negatable: false)
      ..addFlag(
        'no-pub',
        help: 'Skip flutter pub get when the cached package graph is current.',
        negatable: false,
      )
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
        help: 'Compile-time environment value, KEY=VALUE. May be repeated.',
      )
      ..addMultiOption(
        'flutter-arg',
        help: 'Extra argument forwarded to Flutter. May be repeated.',
      )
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
    final stalePackageGraph =
        skipPub && _hasStalePackageGraph(projectDirectory);
    if (stalePackageGraph) {
      if (_jsonOutput) {
        _emitJson({'type': 'notice', 'message': 'Cached package graph is stale; refreshing dependencies.'});
      } else {
        stdout.writeln(
          '==> Cached package graph is stale; refreshing dependencies.',
        );
      }
    }
    if (!skipPub || stalePackageGraph) {
      if (await _runFlutter(projectDirectory, ['pub', 'get'], 'Dependencies') !=
          0) {
        return 1;
      }
    }
    final pipelineConfig = File(p.join(projectDirectory, 'zarvan.build.yaml'));
    if (pipelineConfig.existsSync()) {
      if (!_jsonOutput) {
        stdout.writeln('==> Project pipeline: ${pipelineConfig.path}');
      }
      final pipelineExitCode = await BuildCommand().runForProject(
        projectDirectory,
        jsonOutput: _jsonOutput,
      );
      if (pipelineExitCode != 0) return pipelineExitCode;
    }
    if (await _runFlutter(projectDirectory, buildArgs, 'Build $target') != 0) {
      return 1;
    }
    if (installAfterBuild) {
      final installArgs = <String>['install'];
      final deviceId = argResults!['device-id'] as String?;
      if (deviceId != null) installArgs.addAll(['--device-id', deviceId]);
      if (await _runFlutter(projectDirectory, installArgs, 'Install') != 0) {
        return 1;
      }
    }
    if (_jsonOutput) {
      _emitJson({'type': 'buildSucceeded', 'target': target});
    } else {
      stdout.writeln('ZARVAN build completed successfully.');
    }
    return 0;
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

  Future<int> _runFlutter(
    String workingDirectory,
    List<String> arguments,
    String label,
  ) async {
    if (_jsonOutput) {
      _emitJson({
        'type': 'phaseStarted',
        'phase': label,
        'command': [flutterExecutable, ...arguments],
      });
    } else {
      stdout.writeln('==> $label: flutter ${arguments.join(' ')}');
    }
    final stopwatch = Stopwatch()..start();
    try {
      final process = await Process.start(
        flutterExecutable,
        arguments,
        workingDirectory: workingDirectory,
        // Windows Flutter is distributed as a batch launcher (flutter.bat).
        runInShell: Platform.isWindows,
      );
      final stdoutDone = _forward(process.stdout, stdout, 'out', label);
      final stderrDone = _forward(process.stderr, stderr, 'err', label);
      final exitCode = await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      if (exitCode != 0) {
        if (_jsonOutput) {
          _emitJson({
            'type': 'phaseFailed',
            'phase': label,
            'exitCode': exitCode,
            'durationMs': stopwatch.elapsedMilliseconds,
          });
        } else {
          stderr.writeln('==> $label failed after ${stopwatch.elapsed}.');
        }
        return exitCode;
      }
      if (_jsonOutput) {
        _emitJson({
          'type': 'phaseSucceeded',
          'phase': label,
          'durationMs': stopwatch.elapsedMilliseconds,
        });
      } else {
        stdout.writeln('==> $label finished in ${stopwatch.elapsed}.');
      }
      return 0;
    } on ProcessException catch (error) {
      _emitError('Could not start Flutter: $error', code: 'FLUTTER_START_FAILED');
      return error.errorCode;
    }
  }

  Future<void> _forward(
    Stream<List<int>> stream,
    IOSink sink,
    String source,
    String phase,
  ) async {
    if (_jsonOutput) {
      await for (final line
          in stream.transform(utf8.decoder).transform(const LineSplitter())) {
        _emitJson({
          'type': 'phaseLog',
          'phase': phase,
          'stream': source == 'err' ? 'stderr' : 'stdout',
          'message': line,
        });
      }
      return;
    }
    var atLineStart = true;
    await for (final chunk in stream.transform(utf8.decoder)) {
      final lines = chunk.split('\n');
      for (var index = 0; index < lines.length; index++) {
        if (index > 0) {
          sink.write('\n');
          atLineStart = true;
        }
        final line = lines[index];
        if (line.isEmpty) continue;
        if (atLineStart) sink.write('[$source] ');
        sink.write(line);
        atLineStart = false;
      }
    }
    if (!atLineStart) sink.writeln();
  }

  void _emitJson(Map<String, Object?> payload) {
    stdout.writeln(jsonEncode({'version': 1, ...payload}));
  }

  void _emitError(String message, {String code = 'BUILD_ERROR'}) {
    if (_jsonOutput) {
      _emitJson({'type': 'error', 'code': code, 'message': message});
    } else {
      stderr.writeln('Error: $message');
    }
  }
}
