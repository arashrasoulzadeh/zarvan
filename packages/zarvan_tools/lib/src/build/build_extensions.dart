import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:pub_semver/pub_semver.dart';
import 'package:yaml/yaml.dart';

import 'package:path/path.dart' as p;

import 'build_insights.dart';
import 'command_step.dart';
import 'flutter_step.dart';
import 'pipeline_config.dart';
import 'pipeline_event.dart';
import 'pipeline_modules.dart';
import 'pipeline_runner.dart';
import 'process_tree.dart';

/// Runs a Flutter integration test on an explicitly selected device.
class DeviceTestStepHandler implements PipelineStepHandler {
  const DeviceTestStepHandler({this.flutter = 'flutter'});

  /// Trusted Flutter executable.
  final String flutter;
  @override
  String get type => 'zarvan.device-test';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final device = context.step.options['device'];
    final test = context.step.options['test'];
    if (device is! String ||
        device.isEmpty ||
        test is! String ||
        !test.startsWith('integration_test/') ||
        test.contains('..')) {
      throw const FormatException(
        'Device tests require device and integration_test/ path.',
      );
    }
    return runFlutterProcess(context, flutter, [
      'test',
      test,
      '-d',
      device,
      '--no-pub',
    ]);
  }
}

/// Runs a trusted platform signing tool with explicit host authorization.
class SigningStepHandler implements PipelineStepHandler {
  const SigningStepHandler();
  @override
  String get type => 'zarvan.sign';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final opts = context.step.options;
    if (Platform.environment['ZARVAN_ALLOW_SIGNING'] != '1' ||
        !const [
          'android',
          'ios',
          'macos',
          'windows',
          'linux',
        ].contains(opts['platform']) ||
        opts['command'] is! String ||
        opts['args'] is! List) {
      throw const FormatException(
        'Signing requires ZARVAN_ALLOW_SIGNING=1, platform, command and args.',
      );
    }
    return const CommandStepHandler().run(
      PipelineStepContext(
        projectDirectory: context.projectDirectory,
        step: PipelineStepConfig(
          id: context.step.id,
          uses: 'command',
          options: {
            'command': opts['command'],
            'args': opts['args'],
            if (opts['secretEnv'] != null) 'secretEnv': opts['secretEnv'],
          },
        ),
        dependencyOutputs: context.dependencyOutputs,
        emit: context.emit,
        cancellation: context.cancellation,
        secrets: context.secrets,
      ),
    );
  }
}

/// Invokes a trusted provider's promotion or rollback command after opt-in.
class ReleaseDeliveryStepHandler implements PipelineStepHandler {
  const ReleaseDeliveryStepHandler(this.type);
  @override
  final String type;
  @override
  Future<StepResult> run(PipelineStepContext context) =>
      const CommandDeployStepHandler().run(context);
}

/// Writes an unsigned provenance record or a CycloneDX lockfile inventory.
class EvidenceStepHandler implements PipelineStepHandler {
  const EvidenceStepHandler(this.type);
  @override
  final String type;
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    final output = options['output'];
    if (output is! String)
      throw const FormatException('Evidence requires output.');
    Object data;
    if (type == 'zarvan.sbom') {
      final lock = options['lock'] ?? 'pubspec.lock';
      if (lock is! String) throw const FormatException('Invalid lock path.');
      data = buildSbom(
        await File(
          buildProjectPath(context.projectDirectory, lock),
        ).readAsString(),
      );
    } else {
      final artifacts = options['artifacts'];
      if (artifacts is! List || artifacts.any((v) => v is! String)) {
        throw const FormatException('Provenance requires an artifacts list.');
      }
      final tools = options['toolchain'];
      if (tools != null &&
          (tools is! Map ||
              tools.keys.any((k) => k is! String) ||
              tools.values.any((v) => v is! String)))
        throw const FormatException('Invalid toolchain.');
      data = await buildProvenance(
        context.projectDirectory,
        artifacts: artifacts.cast<String>(),
        toolchain: tools == null
            ? const {}
            : await inspectToolchain((tools as Map).cast<String, String>()),
      );
    }
    final file = File(buildProjectPath(context.projectDirectory, output));
    await file.parent.create(recursive: true);
    await file.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(data)}\n',
    );
    return StepResult(
      outputs: {'output': output, 'sha256': await buildDigest(file.path)},
    );
  }
}

/// Local immutable release records and environment pointers. Promotion changes
/// a pointer to an existing verified artifact. Rollback uses the same operation.
class ReleaseStore {
  /// Creates a release store under a trusted project directory.
  ReleaseStore(String project)
    : root = Directory(buildProjectPath(project, '.zarvan/releases'));

  /// Store directory.
  final Directory root;
  static final _id = RegExp(r'^[a-f0-9]{64}$');
  static final _env = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');

  /// Copies an artifact into immutable storage, returning its content ID.
  Future<String> record(String artifact) async {
    final file = File(artifact);
    if (FileSystemEntity.typeSync(artifact, followLinks: false) !=
        FileSystemEntityType.file) {
      throw const FormatException('Release artifact must be a regular file.');
    }
    final id = await buildDigest(artifact);
    final dir = Directory(p.join(root.path, 'artifacts'))
      ..createSync(recursive: true);
    final destination = File(p.join(dir.path, id));
    if (!destination.existsSync()) {
      final temp = File(
        p.join(dir.path, '.pending-${DateTime.now().microsecondsSinceEpoch}'),
      );
      try {
        await file.copy(temp.path);
        if (await buildDigest(temp.path) != id)
          throw StateError('Artifact changed during copy.');
        await temp.rename(destination.path);
      } finally {
        if (temp.existsSync()) await temp.delete();
      }
    }
    if (await buildDigest(destination.path) != id)
      throw StateError('Stored artifact is corrupt.');
    return id;
  }

  /// Promotes or rolls back an environment to a verified stored artifact.
  Future<void> point(String environment, String id) async {
    if (!_env.hasMatch(environment) || !_id.hasMatch(id))
      throw const FormatException('Invalid release ID or environment.');
    final artifact = File(p.join(root.path, 'artifacts', id));
    if (!artifact.existsSync() || await buildDigest(artifact.path) != id) {
      throw StateError('Release artifact is missing or corrupt.');
    }
    final refs = Directory(p.join(root.path, 'environments'))
      ..createSync(recursive: true);
    final target = File(p.join(refs.path, '$environment.json'));
    final temp = File(
      p.join(refs.path, '.pending-${DateTime.now().microsecondsSinceEpoch}'),
    );
    try {
      String? previous;
      if (target.existsSync()) {
        final old = jsonDecode(await target.readAsString());
        if (old is Map && old['artifact'] is String) {
          previous = old['artifact'] as String;
          if (previous == id) return;
        }
      }
      await temp.writeAsString(
        jsonEncode({
          'version': 1,
          'environment': environment,
          'artifact': id,
          if (previous != null) 'previous': previous,
        }),
        flush: true,
      );
      await temp.rename(target.path);
    } finally {
      if (temp.existsSync()) await temp.delete();
    }
  }

  /// Restores the previous verified artifact for an environment.
  Future<void> rollback(String environment) async {
    if (!_env.hasMatch(environment))
      throw const FormatException('Invalid environment.');
    final ref = File(p.join(root.path, 'environments', '$environment.json'));
    final data = jsonDecode(await ref.readAsString());
    if (data is! Map || data['previous'] is! String)
      throw StateError('No previous release.');
    await point(environment, data['previous'] as String);
  }
}

/// A trusted executable plugin installed from a local descriptor.
class BuildPluginRegistry {
  /// Registry path explicitly selected by the host.
  BuildPluginRegistry(this.file);

  /// Registry JSON file.
  final File file;
  static final _name = RegExp(r'^[a-zA-Z0-9_.-]+@[1-9][0-9]*$');

  /// Reads registered descriptors. No executable code is loaded here.
  Map<String, Map<String, Object?>> read() {
    if (!file.existsSync()) return {};
    final data = jsonDecode(file.readAsStringSync());
    if (data is! Map<String, Object?> ||
        data['protocol'] != 1 ||
        data['plugins'] is! Map) {
      throw const FormatException('Invalid plugin registry.');
    }
    return {
      for (final e in (data['plugins'] as Map).entries)
        if (e.key is String && e.value is Map<String, Object?>)
          e.key as String: e.value as Map<String, Object?>,
    };
  }

  /// Installs a locally supplied executable with a pinned digest and protocol.
  Future<void> install(String name, String executable) async {
    if (!_name.hasMatch(name) ||
        !p.isAbsolute(executable) ||
        FileSystemEntity.typeSync(executable, followLinks: false) !=
            FileSystemEntityType.file) {
      throw const FormatException(
        'Use name@major and an absolute regular executable path.',
      );
    }
    final plugins = read();
    plugins[name] = {
      'protocol': 1,
      'executable': executable,
      'sha256': await buildDigest(executable),
    };
    await file.parent.create(recursive: true);
    final temp = File('${file.path}.pending');
    await temp.writeAsString(
      jsonEncode({'protocol': 1, 'plugins': plugins}),
      flush: true,
    );
    await temp.rename(file.path);
  }

  /// Compiles a trusted local Dart package declaring protocol 1 and installs it.
  /// The package must have resolved dependencies before installation.
  Future<void> installPackage(
    String name,
    String directory, {
    String? dartExecutable,
  }) async {
    final root = p.absolute(directory);
    final manifest = loadYaml(
      await File(p.join(root, 'pubspec.yaml')).readAsString(),
    );
    if (!_name.hasMatch(name) ||
        manifest is! Map ||
        manifest['name'] is! String ||
        manifest['version'] is! String ||
        manifest['zarvan_plugin'] is! Map) {
      throw const FormatException(
        'Expected a versioned Dart package with zarvan_plugin metadata.',
      );
    }
    final metadata = manifest['zarvan_plugin'] as Map;
    final version = Version.parse(manifest['version'] as String);
    if (metadata['protocol'] != 1 ||
        metadata['executable'] is! String ||
        !name.endsWith('@${version.major}')) {
      throw const FormatException('Plugin protocol or major version mismatch.');
    }
    final entry = buildProjectPath(root, metadata['executable'] as String);
    final storage = Directory('${file.absolute.path}.plugins')
      ..createSync(recursive: true);
    final staging = await storage.createTemp('.compile-');
    try {
      final binary = p.join(
        staging.path,
        Platform.isWindows ? 'plugin.exe' : 'plugin',
      );
      final dart =
          dartExecutable ?? Platform.environment['ZARVAN_TOOL_DART'] ?? 'dart';
      final result = await Process.run(dart, [
        'compile',
        'exe',
        entry,
        '-o',
        binary,
      ], workingDirectory: root);
      if (result.exitCode != 0)
        throw StateError('Plugin compilation failed: ${result.stderr}');
      final digest = await buildDigest(binary);
      final destination = File(
        p.join(storage.path, digest + (Platform.isWindows ? '.exe' : '')),
      );
      if (!destination.existsSync()) await File(binary).copy(destination.path);
      await install(name, destination.absolute.path);
      final plugins = read();
      plugins[name] = {
        ...plugins[name]!,
        'package': manifest['name'],
        'version': version.toString(),
      };
      final temp = File('${file.path}.pending');
      await temp.writeAsString(
        jsonEncode({'protocol': 1, 'plugins': plugins}),
        flush: true,
      );
      await temp.rename(file.path);
    } finally {
      if (staging.existsSync()) await staging.delete(recursive: true);
    }
  }

  /// Returns handlers for explicitly installed plugins.
  List<PipelineStepHandler> handlers() => [
    for (final entry in read().entries)
      if (_name.hasMatch(entry.key)) _PluginHandler(entry.key, entry.value),
  ];
}

class _PluginHandler implements PipelineStepHandler {
  _PluginHandler(this.type, this.descriptor);
  @override
  final String type;
  final Map<String, Object?> descriptor;
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final executable = descriptor['executable'];
    if (descriptor['protocol'] != 1 ||
        executable is! String ||
        !p.isAbsolute(executable) ||
        await buildDigest(executable) != descriptor['sha256']) {
      throw const FormatException(
        'Plugin protocol or executable digest mismatch.',
      );
    }
    // Protocol 1 passes a JSON request on stdin and accepts JSON log/result lines.
    final process = await Process.start(
      executable,
      ['--zarvan-plugin-v1'],
      workingDirectory: context.projectDirectory,
      runInShell: false,
    );
    process.stdin.writeln(
      jsonEncode({
        'version': 1,
        'step': context.step.id,
        'options': context.step.options,
        'dependencies': context.dependencyOutputs,
      }),
    );
    await process.stdin.close();
    Map<String, Object?>? outputs;
    final stdoutDone = () async {
      await for (final line
          in process.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final value = jsonDecode(line);
        if (value is! Map)
          throw const FormatException('Invalid plugin response.');
        if (value['log'] is String) context.log(value['log'] as String);
        if (value['outputs'] is Map<String, Object?>)
          outputs = value['outputs'] as Map<String, Object?>;
      }
    }();
    final stderrDone = () async {
      await for (final line
          in process.stderr
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        context.log(line);
      }
    }();
    try {
      final exit = await Future.any<int?>([
        process.exitCode,
        context.cancellation.whenCancelled.then<int?>((_) => null),
      ]);
      if (exit == null) await terminateBuildProcess(process);
      final code = exit ?? await process.exitCode;
      await Future.wait([stdoutDone, stderrDone]);
      context.cancellation.throwIfCancelled();
      if (code != 0 || outputs == null)
        throw StateError('Plugin failed or omitted outputs.');
      return StepResult(outputs: outputs!);
    } finally {
      process.kill(ProcessSignal.sigkill);
    }
  }
}

/// Executes a host-preconfigured pipeline on an authenticated build worker.
/// The worker must report the expected clean Git revision before execution.
class RemoteBuildStepHandler implements PipelineStepHandler {
  const RemoteBuildStepHandler();
  @override
  String get type => 'zarvan.worker';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    final endpoint = Uri.tryParse(options['url']?.toString() ?? '');
    final revision = options['revision'];
    final tokenAlias = options['tokenSecret'];
    if (endpoint == null ||
        endpoint.userInfo.isNotEmpty ||
        endpoint.hasQuery ||
        endpoint.hasFragment ||
        (endpoint.path.isNotEmpty && endpoint.path != '/') ||
        !(endpoint.scheme == 'https' ||
            (endpoint.scheme == 'http' &&
                const [
                  'localhost',
                  '127.0.0.1',
                  '::1',
                ].contains(endpoint.host))) ||
        revision is! String ||
        !RegExp(r'^[a-f0-9]{40}$').hasMatch(revision) ||
        tokenAlias is! String)
      throw const FormatException(
        'Worker requires secure URL, revision and tokenSecret.',
      );
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    final token = context.secret(tokenAlias);
    Future<Object?> request(String method, String path) async {
      final req = await client.openUrl(method, endpoint.replace(path: path));
      req.followRedirects = false;
      req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      final res = await req.close().timeout(const Duration(seconds: 30));
      final body = await res.transform(utf8.decoder).join();
      if (res.statusCode < 200 || res.statusCode >= 300)
        throw StateError('Worker HTTP ${res.statusCode}.');
      return jsonDecode(body);
    }

    String? id;
    try {
      final identity = await request('GET', '/identity');
      if (identity is! Map ||
          identity['commit'] != revision ||
          identity['dirty'] != false) {
        throw StateError(
          'Worker revision does not match the requested clean source.',
        );
      }
      final started = await request('POST', '/runs');
      if (started is! Map || started['runId'] is! String)
        throw StateError('Invalid worker run.');
      id = started['runId'] as String;
      if (!RegExp(r'^run-[0-9]+-[a-f0-9]+$').hasMatch(id))
        throw StateError('Invalid worker run ID.');
      while (true) {
        if (context.cancellation.isCancelled) {
          await request('POST', '/runs/$id/cancel');
          context.cancellation.throwIfCancelled();
        }
        final list = await request('GET', '/runs');
        if (list is! Map || list['runs'] is! List)
          throw StateError('Invalid worker status.');
        final run = (list['runs'] as List)
            .whereType<Map>()
            .where((r) => r['runId'] == id)
            .firstOrNull;
        if (run == null) throw StateError('Worker run not found.');
        if (run['status'] == 'succeeded') {
          final requested = options['artifacts'] ?? const <String, Object?>{};
          if (requested is! Map ||
              requested.keys.any((k) => k is! String) ||
              requested.values.any((v) => v is! String)) {
            throw const FormatException(
              'Worker artifacts must map remote paths to local paths.',
            );
          }
          final artifacts = run['artifacts'];
          if (artifacts is! List)
            throw StateError('Worker artifact list is missing.');
          for (final entry in requested.entries) {
            final index = artifacts.indexWhere(
              (a) => a is Map && a['path'] == entry.key && a['kind'] == 'file',
            );
            if (index < 0)
              throw StateError('Worker artifact not found: ${entry.key}.');
            final ref = artifacts[index] as Map;
            final dest = File(
              buildProjectPath(context.projectDirectory, entry.value as String),
            );
            final req = await client.getUrl(
              endpoint.replace(path: '/runs/$id/artifacts/$index'),
            );
            req.followRedirects = false;
            req.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
            final res = await req.close().timeout(const Duration(minutes: 2));
            if (res.statusCode != 200)
              throw StateError('Worker artifact download failed.');
            final bytes = <int>[];
            await for (final chunk in res) {
              context.cancellation.throwIfCancelled();
              if (bytes.length + chunk.length > 256 * 1024 * 1024)
                throw StateError('Worker artifact too large.');
              bytes.addAll(chunk);
            }
            if (sha256.convert(bytes).toString() != ref['sha256'])
              throw StateError('Worker artifact digest mismatch.');
            await dest.parent.create(recursive: true);
            await dest.writeAsBytes(bytes, flush: true);
          }
          return StepResult(outputs: {'runId': id, 'worker': endpoint.host});
        }
        if (run['status'] != 'running')
          throw StateError('Worker run ${run['status']}.');
        await Future.any([
          Future<void>.delayed(const Duration(seconds: 1)),
          context.cancellation.whenCancelled,
        ]);
      }
    } finally {
      if (id != null && context.cancellation.isCancelled) {
        try {
          await request('POST', '/runs/$id/cancel');
        } on Exception {
          /* best effort */
        }
      }
      client.close(force: true);
    }
  }
}

/// Standard evidence, signing, device and worker handlers.
List<PipelineStepHandler> buildExtensionHandlers() => const [
  DeviceTestStepHandler(),
  SigningStepHandler(),
  EvidenceStepHandler('zarvan.sbom'),
  EvidenceStepHandler('zarvan.provenance'),
  RemoteBuildStepHandler(),
  ReleaseDeliveryStepHandler('zarvan.release.promote'),
  ReleaseDeliveryStepHandler('zarvan.release.rollback'),
];

/// Loads a host-selected plugin registry when explicitly configured.
List<PipelineStepHandler> installedBuildPlugins() {
  final path = Platform.environment['ZARVAN_PLUGIN_REGISTRY'];
  return path == null || path.isEmpty
      ? const []
      : BuildPluginRegistry(File(path)).handlers();
}
