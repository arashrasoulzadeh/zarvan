import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:args/command_runner.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

import '../build/command_step.dart';
import '../build/build_extensions.dart';
import '../build/build_insights.dart';
import '../build/pipeline_modules.dart';
import '../build/flutter_step.dart';
import '../build/pipeline_artifact_store.dart';
import '../build/pipeline_config.dart';
import '../build/pipeline_event.dart';
import '../build/pipeline_history.dart';
import '../build/pipeline_runner.dart';
import 'asset_pipeline_steps.dart';

/// A loopback-only service for running a host-owned, trusted build configuration.
/// The caller cannot select commands, paths or projects. This is not an OS sandbox.
class BuildServer {
  BuildServer._(this._server, this.project, this.state, this._tokenHash) {
    _server.listen((request) => unawaited(_handle(request)));
  }

  /// Starts a service with a separate state directory and a bearer token.
  static Future<BuildServer> start({
    required String project,
    required String state,
    required String token,
    int port = 7422,
  }) async {
    if (token.length < 32)
      throw ArgumentError('Token must have 32 characters.');
    final root = p.normalize(Directory(project).resolveSymbolicLinksSync());
    await Directory(state).create(recursive: true);
    final storage = p.normalize(Directory(state).resolveSymbolicLinksSync());
    if (root == storage ||
        p.isWithin(root, storage) ||
        p.isWithin(storage, root)) {
      throw ArgumentError('State and project directories must be separate.');
    }
    if (!File(p.join(root, 'zarvan.build.yaml')).existsSync()) {
      throw ArgumentError('Project requires zarvan.build.yaml.');
    }
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
    return BuildServer._(server, root, storage, _hash(token));
  }

  final HttpServer _server;
  final String project;
  final String state;
  final List<int> _tokenHash;
  PipelineCancellation? _active;
  String? _activeId;
  Future<void>? _execution;
  List<PipelineEvent> _liveEvents = [];
  StreamController<PipelineEvent>? _live;
  bool _starting = false;

  /// Bound loopback port, including the selected port when zero was requested.
  int get port => _server.port;

  static List<int> _hash(String token) =>
      sha256.convert(utf8.encode(token)).bytes;

  bool _authorized(HttpRequest request) {
    final header = request.headers.value(HttpHeaders.authorizationHeader) ?? '';
    if (!header.startsWith('Bearer ')) return false;
    final hash = _hash(header.substring(7));
    var difference = 0;
    for (var i = 0; i < hash.length; i++) {
      difference |= hash[i] ^ _tokenHash[i];
    }
    return difference == 0;
  }

  Future<void> _json(HttpRequest request, int status, Object body) async {
    request.response.statusCode = status;
    request.response.headers.contentType = ContentType.json;
    request.response.headers.set('Cache-Control', 'no-store');
    request.response.write(jsonEncode(body));
    await request.response.close();
  }

  Directory _run(String id) => Directory(p.join(state, id));
  File _events(String id) =>
      File(p.join(_run(id).path, 'project', '.zarvan', 'build', 'runs.jsonl'));

  Future<void> _handle(HttpRequest request) async {
    try {
      if (!_authorized(request)) {
        await _json(request, 401, {'error': 'Unauthorized'});
        return;
      }
      final parts = request.uri.pathSegments;
      if (parts.length == 1 &&
          parts[0] == 'identity' &&
          request.method == 'GET') {
        final identity = await buildProvenance(project, artifacts: const []);
        await _json(request, 200, {
          'version': 1,
          'commit': identity['commit'],
          'dirty': identity['dirty'],
        });
        return;
      }
      if (parts.length == 1 && parts[0] == 'runs') {
        if (request.method == 'POST') {
          if (_active != null || _starting) {
            await _json(request, 409, {'error': 'A build is already active.'});
            return;
          }
          _starting = true;
          try {
            final random = Random.secure();
            final id =
                'run-${DateTime.now().toUtc().microsecondsSinceEpoch}-${random.nextInt(1 << 32).toRadixString(16)}';
            final dir = _run(id);
            await dir.create();
            try {
              await _copyProject(
                Directory(project),
                Directory(p.join(dir.path, 'project')),
              );
            } on Object {
              await dir.delete(recursive: true);
              rethrow;
            }
            final token = PipelineCancellation();
            _active = token;
            _activeId = id;
            _liveEvents = [];
            _live = StreamController<PipelineEvent>.broadcast();
            _execution = _execute(id, token);
            await _json(request, 202, {'runId': id});
          } finally {
            _starting = false;
          }
          return;
        }
        if (request.method == 'GET') {
          final runs = <Map<String, Object?>>[];
          await for (final entity in Directory(
            state,
          ).list(followLinks: false)) {
            final id = p.basename(entity.path);
            if (entity is! Directory || !_validId(id)) continue;
            final history = await PipelineHistory.read(_events(id));
            final run = history.find(id);
            runs.add({
              'runId': id,
              if (run != null) ...run.toJson(),
              'status': _activeId == id
                  ? 'running'
                  : File(p.join(_run(id).path, 'cancelled')).existsSync()
                  ? 'cancelled'
                  : File(p.join(_run(id).path, 'error.txt')).existsSync()
                  ? 'failed'
                  : run?.status.name ?? 'interrupted',
            });
          }
          runs.sort(
            (a, b) => (b['runId'] as String).compareTo(a['runId'] as String),
          );
          await _json(request, 200, {'version': 1, 'runs': runs});
          return;
        }
      }
      if (parts.length >= 2 &&
          parts[0] == 'runs' &&
          _validId(parts[1]) &&
          await _run(parts[1]).exists()) {
        final id = parts[1];
        if (parts.length == 3 &&
            parts[2] == 'cancel' &&
            request.method == 'POST') {
          if (_activeId != id || _active == null) {
            await _json(request, 409, {'error': 'Run is not active.'});
          } else {
            _active!.cancel();
            await _json(request, 202, {'runId': id});
          }
          return;
        }
        if (parts.length == 3 &&
            parts[2] == 'stream' &&
            request.method == 'GET') {
          request.response.headers.contentType = ContentType(
            'application',
            'x-ndjson',
          );
          request.response.headers.set('Cache-Control', 'no-store');
          final live = _activeId == id ? _live : null;
          if (live != null) {
            // Subscribe before yielding so no event is lost between replay and live output.
            final snapshot = List<PipelineEvent>.of(_liveEvents);
            final queue = StreamController<List<int>>();
            final subscription = live.stream.listen(
              (event) =>
                  queue.add(utf8.encode('${jsonEncode(event.toJson())}\n')),
              onDone: queue.close,
            );
            Stream<List<int>> bytes() async* {
              for (final event in snapshot) {
                yield utf8.encode('${jsonEncode(event.toJson())}\n');
              }
              yield* queue.stream;
            }

            request.response.bufferOutput = false;
            try {
              await request.response.addStream(bytes());
            } finally {
              await subscription.cancel();
              unawaited(queue.close());
            }
          } else {
            final file = _events(id);
            if (await file.exists())
              await request.response.addStream(file.openRead());
          }
          await request.response.close();
          return;
        }
        if (parts.length == 3 &&
            parts[2] == 'events' &&
            request.method == 'GET') {
          final offset =
              int.tryParse(request.uri.queryParameters['offset'] ?? '0') ?? -1;
          if (offset < 0) {
            await _json(request, 400, {'error': 'Invalid offset.'});
            return;
          }
          if (_activeId == id) {
            final events = _liveEvents
                .skip(offset)
                .take(500)
                .map((e) => e.toJson())
                .toList();
            await _json(request, 200, {
              'events': events,
              'nextOffset': offset + events.length,
            });
            return;
          }
          final events = <Object?>[];
          var index = 0;
          final file = _events(id);
          if (await file.exists()) {
            await for (final line
                in file
                    .openRead()
                    .transform(utf8.decoder)
                    .transform(const LineSplitter())) {
              if (line.trim().isEmpty) continue;
              if (index++ < offset) continue;
              try {
                events.add(jsonDecode(line));
              } on FormatException {
                continue;
              }
              if (events.length >= 500) break;
            }
          }
          await _json(request, 200, {
            'events': events,
            'nextOffset': index > offset ? index : offset,
          });
          return;
        }
        if (parts.length == 4 &&
            parts[2] == 'artifacts' &&
            request.method == 'GET') {
          final index = int.tryParse(parts[3]);
          final run = (await PipelineHistory.read(_events(id))).find(id);
          if (index == null ||
              index < 0 ||
              run == null ||
              index >= run.artifacts.length) {
            await _json(request, 404, {'error': 'Artifact not found.'});
            return;
          }
          final ref = run.artifacts[index];
          if (ref.kind != PipelineArtifactKind.file) {
            await _json(request, 415, {
              'error': 'Only file artifacts can be downloaded.',
            });
            return;
          }
          final temp = await _run(id).createTemp('.download-');
          try {
            final file = File(p.join(temp.path, 'artifact'));
            await FilePipelineArtifactStore(
              projectDirectory: p.join(_run(id).path, 'project'),
            ).export(ref, file.path);
            request.response.headers.contentType = ContentType.binary;
            request.response.headers.set('Cache-Control', 'no-store');
            request.response.headers.set('X-Content-SHA256', ref.sha256);
            await request.response.addStream(file.openRead());
            await request.response.close();
          } finally {
            await temp.delete(recursive: true);
          }
          return;
        }
      }
      await _json(request, 404, {'error': 'Not found.'});
    } on Object {
      try {
        await _json(request, 500, {'error': 'Build service request failed.'});
      } on Object {
        // The client may have disconnected.
      }
    }
  }

  static bool _validId(String id) =>
      RegExp(r'^run-[0-9]+-[a-f0-9]+$').hasMatch(id);

  static Future<void> _copyProject(
    Directory source,
    Directory destination, {
    bool root = true,
  }) async {
    await destination.create(recursive: true);
    await for (final entry in source.list(followLinks: false)) {
      final name = p.basename(entry.path);
      if (const {
            '.git',
            'ephemeral',
            '.symlinks',
            '.flutter-plugins',
            '.flutter-plugins-dependencies',
          }.contains(name) ||
          (root &&
              const {
                '.dart_tool',
                '.zarvan',
                'build',
                '.studio',
              }.contains(name))) {
        continue;
      }
      final target = p.join(destination.path, name);
      if (entry is Link)
        throw const FormatException('Project links are unsupported.');
      if (entry is Directory) {
        await _copyProject(entry, Directory(target), root: false);
      } else if (entry is File) {
        await entry.copy(target);
      }
    }
    if (root) {
      final original = File(p.join(source.path, 'pubspec_overrides.yaml'));
      final copied = File(p.join(destination.path, 'pubspec_overrides.yaml'));
      if (await original.exists()) {
        final data = loadYaml(await original.readAsString());
        Object? plain(Object? value) {
          if (value is Map) {
            return {
              for (final entry in value.entries)
                entry.key.toString(): plain(entry.value),
            };
          }
          if (value is List) return value.map(plain).toList();
          return value;
        }

        final map = plain(data);
        if (map is Map<String, Object?>) {
          final overrides = map['dependency_overrides'];
          if (overrides is Map<String, Object?>) {
            for (final dependency in overrides.values) {
              if (dependency is Map<String, Object?> &&
                  dependency['path'] is String) {
                final path = dependency['path'] as String;
                if (!p.isAbsolute(path))
                  dependency['path'] = p.normalize(p.join(source.path, path));
              }
            }
          }
          await copied.writeAsString(jsonEncode(map));
        }
      }
    }
  }

  Future<void> _execute(String id, PipelineCancellation token) async {
    final root = p.join(_run(id).path, 'project');
    try {
      final config = PipelineConfig.fromYaml(
        await File(p.join(root, 'zarvan.build.yaml')).readAsString(),
      );
      final runner = PipelineRunner(
        projectDirectory: root,
        handlers: [
          const CommandStepHandler(),
          const FlutterStepHandler(),
          const ZarvanAssetValidateStepHandler(),
          const ZarvanAssetPackStepHandler(),
          const ZarvanRemoteAssetManifestStepHandler(),
          ...builtInPipelineModules(),
          ...buildExtensionHandlers(),
          ...installedBuildPlugins(),
        ],
        eventLogFile: '.zarvan/build/runs.jsonl',
        artifactStore: FilePipelineArtifactStore(projectDirectory: root),
      );
      await runner.run(
        config,
        runId: id,
        cancellation: token,
        useCache: false,
        onEvent: (event) {
          _liveEvents.add(event);
          _live?.add(event);
          if (_liveEvents.length >= 100000) token.cancel();
        },
      );
      if (token.isCancelled) {
        await File(
          p.join(_run(id).path, 'cancelled'),
        ).writeAsString('cancelled');
      }
    } on Object {
      await File(
        p.join(_run(id).path, 'error.txt'),
      ).writeAsString('Build could not complete.');
    } finally {
      try {
        await _prune();
      } on FileSystemException catch (error) {
        stderr.writeln(
          'Build service retention cleanup failed: ${error.message}',
        );
      } finally {
        await _live?.close();
        _live = null;
        _active = null;
        _activeId = null;
      }
    }
  }

  Future<void> _prune() async {
    final dirs = <Directory>[];
    await for (final entry in Directory(state).list(followLinks: false)) {
      if (entry is Directory && _validId(p.basename(entry.path)))
        dirs.add(entry);
    }
    dirs.sort((a, b) => b.path.compareTo(a.path));
    for (final dir in dirs.skip(20)) {
      if (p.basename(dir.path) != _activeId) await dir.delete(recursive: true);
    }
  }

  /// Stops accepting requests and waits for active work to terminate.
  Future<void> close() async {
    _active?.cancel();
    await _execution;
    await _server.close(force: true);
  }
}

/// Starts the authenticated build service for a trusted local project.
class BuildServerCommand extends Command<int> {
  /// Defines the service's host-owned project and state locations.
  BuildServerCommand() {
    argParser
      ..addOption('project-dir', defaultsTo: '.')
      ..addOption('state-dir', mandatory: true)
      ..addOption('port', defaultsTo: '7422');
  }

  @override
  String get name => 'build-server';

  @override
  String get description => 'Serve a trusted project pipeline on loopback.';

  @override
  Future<int> run() async {
    final token = Platform.environment['ZARVAN_BUILD_TOKEN'] ?? '';
    final port = int.tryParse(argResults!['port'] as String);
    if (token.length < 32 || port == null || port < 0 || port > 65535) {
      stderr.writeln(
        'Set ZARVAN_BUILD_TOKEN to at least 32 characters and use a valid port.',
      );
      return 64;
    }
    try {
      final server = await BuildServer.start(
        project: argResults!['project-dir'] as String,
        state: argResults!['state-dir'] as String,
        token: token,
        port: port,
      );
      stdout.writeln('Build service listening on 127.0.0.1:${server.port}');
      final stopped = Completer<void>();
      void stop(ProcessSignal _) {
        if (!stopped.isCompleted) stopped.complete();
      }

      final signals = [
        ProcessSignal.sigint.watch().listen(stop),
        if (!Platform.isWindows) ProcessSignal.sigterm.watch().listen(stop),
      ];
      try {
        await stopped.future;
      } finally {
        for (final signal in signals) {
          await signal.cancel();
        }
        await server.close();
      }
      return 0;
    } on Object catch (error) {
      stderr.writeln('Cannot start build service: $error');
      return 1;
    }
  }
}
