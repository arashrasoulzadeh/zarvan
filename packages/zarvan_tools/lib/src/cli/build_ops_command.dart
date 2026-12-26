import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

import '../build/build_extensions.dart';
import '../build/build_insights.dart';
import '../build/pipeline_config.dart';
import '../build/pipeline_history.dart';
import '../build/remote_cache.dart';
import 'build_command.dart';

/// Build inspection, release records, trusted plugins and cache services.
class BuildOpsCommand extends Command<int> {
  /// Creates the build operations command group.
  BuildOpsCommand() {
    for (final name in [
      'doctor',
      'lock',
      'profile',
      'verify',
      'reproduce',
      'sbom',
      'provenance',
      'watch',
      'cache-serve',
      'plugin-list',
      'plugin-install',
      'plugin-inspect',
      'release-record',
      'release-promote',
      'release-rollback',
    ]) {
      addSubcommand(_BuildOp(name));
    }
  }
  @override
  String get name => 'build-ops';
  @override
  String get description => 'Inspect and manage builds, plugins and releases.';
}

class _BuildOp extends Command<int> {
  _BuildOp(this.action, {String? name}) : name = name ?? action {
    argParser
      ..addOption('project-dir', defaultsTo: '.')
      ..addMultiOption(
        'tool',
        splitCommas: false,
        help: 'Tool mapping name=executable.',
      )
      ..addOption('run-id')
      ..addOption('first')
      ..addOption('second')
      ..addOption('output')
      ..addOption('lockfile', defaultsTo: 'pubspec.lock')
      ..addMultiOption('artifact', splitCommas: false)
      ..addOption('registry')
      ..addOption('name')
      ..addOption('executable')
      ..addOption(
        'package-dir',
        help: 'Trusted local Dart plugin package to compile.',
      )
      ..addOption('file')
      ..addOption('environment')
      ..addOption('env', help: 'Alias for --environment.')
      ..addOption('id')
      ..addOption('directory')
      ..addOption('port', defaultsTo: '7423')
      ..addOption('platform')
      ..addFlag(
        'release',
        negatable: false,
        help: 'Use release mode for platform builds.',
      )
      ..addOption('build-profile');
  }
  @override
  final String name;
  final String action;
  @override
  String get description => 'Run the $action build operation.';

  String? option(String key) => argResults![key] as String?;
  String requiredOption(String key) =>
      option(key) ?? (throw FormatException('Missing --$key.'));
  void report(Object? value) => stdout.writeln(jsonEncode(value));

  Map<String, String> tools() {
    final values = <String, String>{};
    for (final pair in argResults!['tool'] as List<String>) {
      final i = pair.indexOf('=');
      if (i < 1 || i == pair.length - 1)
        throw const FormatException('Use --tool name=executable.');
      values[pair.substring(0, i)] = pair.substring(i + 1);
    }
    return values;
  }

  @override
  Future<int> run() async {
    try {
      final root = p.absolute(option('project-dir')!);
      final artifacts = argResults!['artifact'] as List<String>;
      final lockPath = p.join(root, 'zarvan.toolchain.lock.json');
      switch (action) {
        case 'doctor':
        case 'lock':
          final lock = File(lockPath);
          final expected = <String, String>{};
          if (action == 'doctor' && lock.existsSync()) {
            final data = jsonDecode(await lock.readAsString());
            if (data is! Map || data['version'] != 1 || data['tools'] is! Map) {
              throw const FormatException('Invalid toolchain lockfile.');
            }
            for (final entry in (data['tools'] as Map).entries) {
              if (entry.key is! String || entry.value is! String)
                throw const FormatException('Invalid tool version.');
              expected[entry.key as String] = entry.value as String;
            }
          }
          final overrides = tools();
          final names = <String>{
            if (expected.isEmpty && overrides.isEmpty) ...['dart', 'flutter'],
            ...expected.keys,
            ...overrides.keys,
          };
          final result = await inspectToolchain({
            for (final n in names)
              n:
                  overrides[n] ??
                  Platform.environment['ZARVAN_TOOL_${n.toUpperCase()}'] ??
                  n,
          }, expected: expected);
          if (action == 'lock') {
            if (result['healthy'] != true) {
              report(result);
              return 1;
            }
            final versions = result['tools'] as Map;
            await lock.writeAsString(
              jsonEncode({
                'version': 1,
                'tools': {
                  for (final n in names) n: (versions[n] as Map)['version'],
                },
              }),
              flush: true,
            );
            report({'version': 1, 'lockfile': lock.path});
            return 0;
          }
          final hasLock = lock.existsSync();
          report({...result, 'lockfilePresent': hasLock});
          return result['healthy'] == true && hasLock ? 0 : 1;
        case 'profile':
          final config = PipelineConfig.fromYaml(
            await File(p.join(root, 'zarvan.build.yaml')).readAsString(),
            profile: option('build-profile'),
          );
          final history = await PipelineHistory.read(
            File(p.join(root, '.zarvan', 'build', 'runs.jsonl')),
          );
          final run = option('run-id') == null
              ? history.runs.firstOrNull
              : history.find(option('run-id')!);
          if (run == null) throw StateError('Build run not found.');
          report(profileBuild(config, run));
          return 0;
        case 'verify':
          final result = await compareBuildArtifacts(
            requiredOption('first'),
            requiredOption('second'),
          );
          report(result);
          return result['identical'] == true ? 0 : 1;
        case 'reproduce':
          if (artifacts.isEmpty)
            throw const FormatException('Provide at least one --artifact.');
          return await reproduce(root, artifacts);
        case 'sbom':
          final data = buildSbom(
            await File(
              buildProjectPath(root, option('lockfile')!),
            ).readAsString(),
          );
          await writeReport(root, option('output'), data);
          return 0;
        case 'provenance':
          final toolMap = tools();
          final data = await buildProvenance(
            root,
            artifacts: artifacts,
            toolchain: toolMap.isEmpty
                ? const {}
                : await inspectToolchain(toolMap),
          );
          await writeReport(root, option('output'), data);
          return 0;
        case 'plugin-list':
        case 'plugin-inspect':
        case 'plugin-install':
          final registry = BuildPluginRegistry(
            File(p.absolute(requiredOption('registry'))),
          );
          if (action == 'plugin-install') {
            if (option('package-dir') != null) {
              await registry.installPackage(
                requiredOption('name'),
                option('package-dir')!,
              );
            } else {
              await registry.install(
                requiredOption('name'),
                requiredOption('executable'),
              );
            }
          }
          final plugins = registry.read();
          if (action == 'plugin-inspect') {
            final plugin = plugins[requiredOption('name')];
            if (plugin == null) throw StateError('Plugin not found.');
            report(plugin);
          } else {
            report({'version': 1, 'plugins': plugins});
          }
          return 0;
        case 'release-record':
          report({
            'version': 1,
            'id': await ReleaseStore(root).record(requiredOption('file')),
          });
          return 0;
        case 'release-promote':
        case 'release-rollback':
          final store = ReleaseStore(root);
          final env = option('environment') ?? requiredOption('env');
          if (action == 'release-rollback' &&
              option('id') == null &&
              argResults!.rest.isEmpty) {
            await store.rollback(env);
          } else {
            await store.point(
              env,
              option('id') ??
                  (argResults!.rest.isNotEmpty
                      ? argResults!.rest.first
                      : requiredOption('id')),
            );
          }
          report({'version': 1, 'environment': env, 'updated': true});
          return 0;
        case 'cache-serve':
          final port = int.tryParse(option('port')!);
          if (port == null || port < 0 || port > 65535)
            throw const FormatException('Invalid port.');
          final server = await BuildCacheServer.start(
            directory: requiredOption('directory'),
            token: Platform.environment['ZARVAN_REMOTE_CACHE_TOKEN'] ?? '',
            port: port,
          );
          report({'version': 1, 'port': server.port, 'address': '127.0.0.1'});
          await waitForStop();
          await server.close();
          return 0;
        case 'watch':
          return await watch(root);
      }
      throw StateError('Unknown build operation.');
    } on Object catch (error) {
      stderr.writeln('Build operation failed: $error');
      return 1;
    }
  }

  Future<void> writeReport(String root, String? output, Object data) async {
    if (output == null) {
      report(data);
      return;
    }
    final file = File(buildProjectPath(root, output));
    await file.parent.create(recursive: true);
    await file.writeAsString('${jsonEncode(data)}\n');
    report({'version': 1, 'output': output});
  }

  Future<int> reproduce(String root, List<String> artifacts) async {
    final configFile = File(p.join(root, 'zarvan.build.yaml'));
    if (configFile.existsSync()) {
      final config = PipelineConfig.fromYaml(
        await configFile.readAsString(),
        profile: option('build-profile'),
        platform: option('platform'),
      );
      for (final step in config.steps) {
        if (step.uses.startsWith('zarvan.deploy.') ||
            step.uses.startsWith('zarvan.release.') ||
            const {
              'zarvan.sign',
              'zarvan.worker',
              'zarvan.device-test',
              'zarvan.notify',
            }.contains(step.uses) ||
            step.uses.contains('@')) {
          throw FormatException(
            'Reproduction cannot run side-effect step ${step.id}.',
          );
        }
      }
    }
    final temp = await Directory.systemTemp.createTemp('zarvan-reproduce-');
    final hashes = <Map<String, String>>[];
    Future<void> copy(
      Directory source,
      Directory destination, {
      bool top = false,
    }) async {
      await destination.create(recursive: true);
      await for (final entity in source.list(followLinks: false)) {
        final name = p.basename(entity.path);
        if ((top && name == 'build') ||
            const {
              '.git',
              '.dart_tool',
              '.zarvan',
              '.studio',
              'ephemeral',
              '.symlinks',
              '.flutter-plugins',
              '.flutter-plugins-dependencies',
            }.contains(name))
          continue;
        final target = p.join(destination.path, name);
        if (entity is Link)
          throw FormatException(
            'Reproducibility copies do not support links: $name.',
          );
        if (entity is Directory) {
          await copy(entity, Directory(target));
        } else if (entity is File) {
          await entity.copy(target);
        }
      }
    }

    try {
      for (var i = 0; i < 2; i++) {
        final workspace = Directory(p.join(temp.path, 'run-$i'));
        await copy(Directory(root), workspace, top: true);
        final runner = CommandRunner<int>('zarvan', 'Reproducibility check')
          ..addCommand(BuildCommand());
        final code = await runner.run([
          'build',
          '--project-dir=${workspace.path}',
          '--no-cache',
          if (option('platform') != null) ...[
            option('platform')!,
            '--offline',
            if (argResults!['release'] as bool) '--release',
          ],
          if (option('build-profile') != null)
            '--build-profile=${option('build-profile')}',
        ]);
        if (code != 0) throw StateError('Independent build $i failed.');
        hashes.add({
          for (final artifact in artifacts)
            artifact: await buildDigest(
              buildProjectPath(workspace.path, artifact),
            ),
        });
      }
      final identical = artifacts.every((a) => hashes[0][a] == hashes[1][a]);
      report({'version': 1, 'identical': identical, 'builds': hashes});
      return identical ? 0 : 1;
    } finally {
      await temp.delete(recursive: true);
    }
  }

  Future<int> watch(String root) async {
    final stop = Completer<void>();
    final signals = <StreamSubscription<ProcessSignal>>[];
    void finish(ProcessSignal _) {
      if (!stop.isCompleted) stop.complete();
    }

    signals.add(ProcessSignal.sigint.watch().listen(finish));
    if (!Platform.isWindows)
      signals.add(ProcessSignal.sigterm.watch().listen(finish));
    Future<String> fingerprint() async {
      final configFile = File(p.join(root, 'zarvan.build.yaml'));
      final inputs = <String>{
        'zarvan.build.yaml',
        'pubspec.yaml',
        'pubspec.lock',
        'lib',
      };
      if (configFile.existsSync()) {
        final config = PipelineConfig.fromYaml(
          await configFile.readAsString(),
          profile: option('build-profile'),
        );
        for (final step in config.steps) {
          inputs.addAll(step.inputs);
        }
      }
      final values = <String, String>{};
      for (final input in inputs.toList()..sort()) {
        final path = buildProjectPath(root, input);
        if (FileSystemEntity.typeSync(path, followLinks: false) !=
            FileSystemEntityType.notFound) {
          values[input] = await buildDigest(path);
        }
      }
      return jsonEncode(values);
    }

    try {
      String? previous;
      while (!stop.isCompleted) {
        final current = await fingerprint();
        if (current != previous) {
          previous = current;
          final runner = CommandRunner<int>('zarvan', 'Build watch')
            ..addCommand(BuildCommand());
          await runner.run([
            'build',
            '--project-dir',
            root,
            if (option('platform') != null) option('platform')!,
            if (option('platform') != null && argResults!['release'] as bool)
              '--release',
            if (option('build-profile') != null)
              '--build-profile=${option('build-profile')}',
          ]);
        }
        await Future.any([
          Future<void>.delayed(const Duration(seconds: 1)),
          stop.future,
        ]);
      }
    } finally {
      for (final sub in signals) {
        await sub.cancel();
      }
    }
    return 0;
  }
}

Future<void> waitForStop() async {
  final done = Completer<void>();
  final subscriptions = <StreamSubscription<ProcessSignal>>[];
  void finish(ProcessSignal _) {
    if (!done.isCompleted) done.complete();
  }

  subscriptions.add(ProcessSignal.sigint.watch().listen(finish));
  if (!Platform.isWindows)
    subscriptions.add(ProcessSignal.sigterm.watch().listen(finish));
  await done.future;
  for (final subscription in subscriptions) {
    await subscription.cancel();
  }
}

/// Short form for inspecting and installing trusted build plugins.
class BuildPluginsCommand extends Command<int> {
  /// Creates the plugin command group.
  BuildPluginsCommand() {
    for (final name in ['list', 'install', 'inspect']) {
      addSubcommand(_BuildOp('plugin-$name', name: name));
    }
  }
  @override
  String get name => 'build-plugins';
  @override
  String get description => 'Manage trusted executable build plugins.';
}

/// Adds artifact promotion commands to the existing release command.
class BuildReleaseEnvironmentCommands {
  /// Registers local release record operations alongside signed feed commands.
  static void register(Command<int> command) {
    for (final name in ['record', 'promote', 'rollback']) {
      command.addSubcommand(_BuildOp('release-$name', name: name));
    }
  }
}
