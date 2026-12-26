import 'dart:convert';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'command_step.dart';
import 'flutter_step.dart';
import 'pipeline_config.dart';
import 'pipeline_event.dart';
import 'pipeline_runner.dart';

/// Built-in quality, packaging, notification and deployment steps.
/// Deployment requires explicit host opt-in and an allowlisted HTTPS host.
List<PipelineStepHandler> builtInPipelineModules() => const [
  QualityStepHandler(),
  CoverageStepHandler(),
  BenchmarkStepHandler(),
  ArchiveStepHandler(),
  ArtifactManifestStepHandler(),
  NotifyStepHandler(),
  HttpDeployStepHandler(),
  CommandDeployStepHandler(),
];

String _string(Map<String, Object?> options, String key) {
  final value = options[key];
  if (value is! String || value.isEmpty)
    throw FormatException('Expected a nonempty "$key".');
  return value;
}

/// Resolves a project-relative path without traversing links.
String _path(String root, String value) {
  if (p.isAbsolute(value) || p.split(value).contains('..') || value.isEmpty) {
    throw FormatException('Expected a project-relative path: $value');
  }
  final base = p.normalize(p.absolute(root));
  final path = p.normalize(p.join(base, value));
  if (path == base || !p.isWithin(base, path))
    throw FormatException('Unsafe project path: $value');
  var current = base;
  for (final part in p.split(p.relative(path, from: base))) {
    current = p.join(current, part);
    if (FileSystemEntity.typeSync(current, followLinks: false) ==
        FileSystemEntityType.link) {
      throw FormatException('Links are not supported: $value');
    }
  }
  return path;
}

Future<String> _digest(File file) async =>
    (await sha256.bind(file.openRead()).first).toString();

/// Runs Dart or Flutter analysis and tests through the build event stream.
class QualityStepHandler implements PipelineStepHandler {
  const QualityStepHandler();
  @override
  String get type => 'zarvan.quality';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    final tool = options['tool'] ?? 'dart';
    final check = _string(options, 'check');
    if (tool != 'dart' && tool != 'flutter' ||
        check != 'analyze' && check != 'test') {
      throw const FormatException(
        'quality requires tool dart/flutter and check analyze/test.',
      );
    }
    final extra = options['args'] ?? const [];
    if (extra is! List || extra.any((v) => v is! String))
      throw const FormatException('quality args must be strings.');
    final args = [
      check,
      if (check == 'analyze') '--fatal-infos',
      if (tool == 'flutter') '--no-pub',
      ...extra.cast<String>(),
    ];
    if (tool == 'flutter') return runFlutterProcess(context, 'flutter', args);
    return const CommandStepHandler().run(
      PipelineStepContext(
        projectDirectory: context.projectDirectory,
        step: PipelineStepConfig(
          id: context.step.id,
          uses: 'command',
          options: {
            'command': Platform.environment['ZARVAN_TOOL_DART'] ?? 'dart',
            'args': args,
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

/// Checks the line coverage in an LCOV report against a percentage threshold.
class CoverageStepHandler implements PipelineStepHandler {
  const CoverageStepHandler();
  @override
  String get type => 'zarvan.coverage';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    final minimum = options['minimum'] ?? 100;
    if (minimum is! num || minimum < 0 || minimum > 100)
      throw const FormatException('coverage minimum must be 0..100.');
    final file = File(
      _path(context.projectDirectory, _string(options, 'report')),
    );
    String? source;
    final hits = <String, bool>{};
    await for (final line
        in file
            .openRead()
            .transform(utf8.decoder)
            .transform(const LineSplitter())) {
      context.cancellation.throwIfCancelled();
      if (line.startsWith('SF:')) source = line.substring(3);
      if (line.startsWith('DA:') && source != null) {
        final parts = line.substring(3).split(',');
        final number = parts.isEmpty ? null : int.tryParse(parts[0]);
        final count = parts.length < 2 ? null : int.tryParse(parts[1]);
        if (number == null || number < 1 || count == null || count < 0)
          throw const FormatException('Invalid LCOV line.');
        final key = '$source:$number';
        hits[key] = (hits[key] ?? false) || count > 0;
      }
      if (line == 'end_of_record') source = null;
    }
    if (hits.isEmpty)
      throw const FormatException('LCOV report has no line records.');
    final covered = hits.values.where((v) => v).length;
    final percent = covered * 100 / hits.length;
    context.log(
      'Line coverage ${percent.toStringAsFixed(2)}% ($covered/${hits.length}).',
    );
    if (percent < minimum)
      throw StateError(
        'Coverage ${percent.toStringAsFixed(2)}% is below $minimum%.',
      );
    return StepResult(
      outputs: {'percent': percent, 'covered': covered, 'total': hits.length},
    );
  }
}

/// Compares lower-is-better numeric metrics against a JSON baseline.
class BenchmarkStepHandler implements PipelineStepHandler {
  const BenchmarkStepHandler();
  @override
  String get type => 'zarvan.benchmark';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    final tolerance = options['maxRegressionPercent'] ?? 5;
    if (tolerance is! num || tolerance < 0)
      throw const FormatException('Invalid benchmark tolerance.');
    Future<Map<String, dynamic>> metrics(String key) async {
      final data = jsonDecode(
        await File(
          _path(context.projectDirectory, _string(options, key)),
        ).readAsString(),
      );
      if (data is! Map || data['metrics'] is! Map)
        throw const FormatException('Benchmark JSON requires metrics.');
      return Map<String, dynamic>.from(data['metrics'] as Map);
    }

    final baseline = await metrics('baseline');
    final current = await metrics('current');
    if (baseline.isEmpty)
      throw const FormatException('Benchmark baseline is empty.');
    for (final e in baseline.entries) {
      final actual = current[e.key];
      final expected = e.value;
      if (expected is! num || expected <= 0 || actual is! num || actual < 0)
        throw FormatException('Invalid metric ${e.key}.');
      final regression = (actual / expected - 1) * 100;
      context.log('${e.key}: ${regression.toStringAsFixed(2)}% change.');
      if (regression > tolerance)
        throw StateError('Benchmark ${e.key} exceeds $tolerance% regression.');
    }
    return StepResult(outputs: {'metricsChecked': baseline.length});
  }
}

/// Creates a ZIP archive from a project file or directory and reports its hash.
class ArchiveStepHandler implements PipelineStepHandler {
  const ArchiveStepHandler();
  @override
  String get type => 'zarvan.archive';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final source = _path(
      context.projectDirectory,
      _string(context.step.options, 'source'),
    );
    final output = _path(
      context.projectDirectory,
      _string(context.step.options, 'output'),
    );
    if (source == output || p.isWithin(source, output))
      throw const FormatException('Archive output must be outside source.');
    final type = FileSystemEntity.typeSync(source, followLinks: false);
    if (type != FileSystemEntityType.file &&
        type != FileSystemEntityType.directory)
      throw const FormatException('Archive source is missing.');
    if (type == FileSystemEntityType.directory) {
      await for (final item in Directory(
        source,
      ).list(recursive: true, followLinks: false)) {
        if (item is Link)
          throw const FormatException('Archive source contains links.');
      }
    }
    final target = File(output);
    await target.parent.create(recursive: true);
    final temporary = await target.parent.createTemp('.zarvan-archive-');
    final staged = File(p.join(temporary.path, 'archive.zip'));
    try {
      final encoder = ZipFileEncoder()..create(staged.path);
      try {
        if (type == FileSystemEntityType.directory) {
          await encoder.addDirectory(Directory(source), followLinks: false);
        } else {
          await encoder.addFile(File(source));
        }
      } finally {
        await encoder.close();
      }
      context.cancellation.throwIfCancelled();
      await staged.rename(output);
      return StepResult(
        outputs: {
          'path': p.relative(output, from: context.projectDirectory),
          'sha256': await _digest(target),
        },
      );
    } finally {
      await temporary.delete(recursive: true);
    }
  }
}

/// Writes a deterministic SHA-256 manifest for declared files.
class ArtifactManifestStepHandler implements PipelineStepHandler {
  const ArtifactManifestStepHandler();
  @override
  String get type => 'zarvan.artifact.manifest';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final files = context.step.options['files'];
    if (files is! List || files.isEmpty || files.any((v) => v is! String))
      throw const FormatException(
        'manifest files must be a nonempty string list.',
      );
    final entries = <String, Object?>{};
    for (final name in files.cast<String>().toList()..sort()) {
      context.cancellation.throwIfCancelled();
      final file = File(_path(context.projectDirectory, name));
      entries[name] = {
        'size': await file.length(),
        'sha256': await _digest(file),
      };
    }
    final output = File(
      _path(context.projectDirectory, _string(context.step.options, 'output')),
    );
    await output.parent.create(recursive: true);
    await output.writeAsString(
      '${jsonEncode({'version': 1, 'files': entries})}\n',
    );
    return StepResult(outputs: {'files': entries.length});
  }
}

Future<void> _post(
  PipelineStepContext context, {
  required String method,
  required List<int> body,
  required String contentType,
}) async {
  final options = context.step.options;
  final uri = Uri.tryParse(_string(options, 'url'));
  final hosts = options['allowedHosts'];
  if (Platform.environment['ZARVAN_ALLOW_DEPLOY'] != '1' ||
      uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      hosts is! List ||
      !hosts.contains(uri.host)) {
    throw const FormatException(
      'Network delivery requires ZARVAN_ALLOW_DEPLOY=1 and an allowlisted HTTPS URL without credentials or query.',
    );
  }
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 30);
  try {
    context.cancellation.throwIfCancelled();
    final request = await client.openUrl(method, uri);
    request.followRedirects = false;
    request.headers.set(HttpHeaders.contentTypeHeader, contentType);
    final token = options['tokenSecret'];
    if (token != null) {
      if (token is! String)
        throw const FormatException('tokenSecret must be a secret alias.');
      request.headers.set(
        HttpHeaders.authorizationHeader,
        'Bearer ${context.secret(token)}',
      );
    }
    request.add(body);
    final response = await request.close().timeout(const Duration(minutes: 2));
    final status = response.statusCode;
    await response.drain<void>();
    if (status < 200 || status >= 300)
      throw StateError('Delivery returned HTTP $status.');
    context.cancellation.throwIfCancelled();
  } finally {
    client.close(force: true);
  }
}

/// Logs a notification and optionally delivers it to an HTTPS webhook.
class NotifyStepHandler implements PipelineStepHandler {
  const NotifyStepHandler();
  @override
  String get type => 'zarvan.notify';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final message = _string(context.step.options, 'message');
    context.log(message);
    if (context.step.options.containsKey('url')) {
      await _post(
        context,
        method: 'POST',
        body: utf8.encode(jsonEncode({'message': message})),
        contentType: 'application/json',
      );
    }
    return const StepResult();
  }
}

/// Uploads a project file to an allowlisted HTTPS endpoint with PUT.
class HttpDeployStepHandler implements PipelineStepHandler {
  const HttpDeployStepHandler();
  @override
  String get type => 'zarvan.deploy.http';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final file = File(
      _path(context.projectDirectory, _string(context.step.options, 'file')),
    );
    // Bound memory use for the in-memory HTTP request body.
    if (await file.length() > 64 * 1024 * 1024)
      throw const FormatException(
        'HTTP deployment files must be at most 64 MiB.',
      );
    await _post(
      context,
      method: 'PUT',
      body: await file.readAsBytes(),
      contentType: 'application/octet-stream',
    );
    return StepResult(outputs: {'sha256': await _digest(file)});
  }
}

/// Runs a trusted, explicitly enabled deployment tool for a named provider.
/// Supports web hosting, app stores and CDNs through the configured executable.
class CommandDeployStepHandler implements PipelineStepHandler {
  const CommandDeployStepHandler();
  @override
  String get type => 'zarvan.deploy.command';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    final options = context.step.options;
    if (Platform.environment['ZARVAN_ALLOW_DEPLOY'] != '1' ||
        !const ['web', 'appstore', 'cdn'].contains(options['provider'])) {
      throw const FormatException(
        'Deployment requires ZARVAN_ALLOW_DEPLOY=1 and provider web, appstore or cdn.',
      );
    }
    final command = _string(options, 'command');
    context.log('Starting ${options['provider']} deployment.');
    return const CommandStepHandler().run(
      PipelineStepContext(
        projectDirectory: context.projectDirectory,
        step: PipelineStepConfig(
          id: context.step.id,
          uses: 'command',
          options: {
            'command': command,
            if (options['args'] != null) 'args': options['args'],
            if (options['secretEnv'] != null) 'secretEnv': options['secretEnv'],
            if (options['env'] != null) 'env': options['env'],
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
