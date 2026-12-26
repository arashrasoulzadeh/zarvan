import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pipeline_config.dart';

/// Read-only result of probing the cache for one step without modifying files.
class CacheProbeResult {
  /// Creates a probe result.
  const CacheProbeResult({
    required this.hit,
    required this.reason,
    this.cacheKey,
  });

  /// Whether a valid cache manifest exists for this step.
  final bool hit;

  /// Machine-readable reason describing the probe outcome.
  final String reason;

  /// Computed cache key, when the step is cacheable.
  final String? cacheKey;

  /// Serializes this probe result for `--dry-run` and `--explain`.
  Map<String, Object?> toJson() => {
    'hit': hit,
    'reason': reason,
    if (cacheKey != null) 'cacheKey': cacheKey,
  };
}

/// Summary returned by [FilePipelineCache.prune].
class CachePruneResult {
  /// Creates a prune summary.
  const CachePruneResult({
    required this.removedEntries,
    required this.freedBytes,
    required this.remainingEntries,
    required this.remainingBytes,
  });

  /// Number of cache entry directories removed.
  final int removedEntries;

  /// Total bytes freed across removed entries.
  final int freedBytes;

  /// Number of cache entry directories remaining.
  final int remainingEntries;

  /// Total bytes remaining in the cache.
  final int remainingBytes;

  /// Serializes this summary for CLI `--json` output.
  Map<String, Object?> toJson() => {
    'removedEntries': removedEntries,
    'freedBytes': freedBytes,
    'remainingEntries': remainingEntries,
    'remainingBytes': remainingBytes,
  };
}

/// A cache entry for one successful pipeline step.
class CachedStepResult {
  /// Creates a cache result with the values originally returned by the step.
  const CachedStepResult(this.outputs);

  /// Values published to dependent steps.
  final Map<String, Object?> outputs;
}

/// Stores successful steps and their declared filesystem outputs.
abstract interface class PipelineCache {
  /// Returns a stable key, or null when declared inputs are not cacheable yet.
  Future<String?> keyFor(
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> dependencyOutputs,
  );

  /// Restores an entry and returns its outputs, or null on a cache miss.
  Future<CachedStepResult?> restore(PipelineStepConfig step, String key);

  /// Saves outputs and declared files for a successful step.
  Future<void> store(
    PipelineStepConfig step,
    String key,
    Map<String, Object?> outputs,
  );
}

/// Content-addressed local cache for steps with declared inputs and outputs.
class FilePipelineCache implements PipelineCache {
  /// Creates a cache rooted at [directory], relative to [projectDirectory].
  FilePipelineCache({
    required String projectDirectory,
    String directory = '.zarvan/cache/build',
  }) : _projectDirectory = p.normalize(p.absolute(projectDirectory)),
       _directory = p.normalize(
         p.isAbsolute(directory)
             ? directory
             : p.join(p.absolute(projectDirectory), directory),
       );

  final String _projectDirectory;
  final String _directory;
  final Map<String, ({int size, int modifiedMicros, String sha256})>
  _statHashCache = {};
  final Map<String, Future<String?>> _toolVersions = {};

  /// Absolute path to the local cache directory.
  String get directory => _directory;

  /// Clears per-run file and tool-version memoization.
  void resetMemoizedState() {
    _statHashCache.clear();
    _toolVersions.clear();
  }

  /// Probes whether [step] would hit or miss the cache without restoring files.
  Future<CacheProbeResult> probe(
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> dependencyOutputs,
  ) async {
    if (step.cacheTools.isNotEmpty) {
      return const CacheProbeResult(hit: false, reason: 'toolchain-unresolved');
    }
    if (step.inputs.isEmpty || step.outputs.isEmpty) {
      return const CacheProbeResult(
        hit: false,
        reason: 'no-inputs-or-outputs',
      );
    }
    final key = await keyFor(step, dependencyOutputs);
    if (key == null) {
      return const CacheProbeResult(hit: false, reason: 'input-unavailable');
    }
    final entry = Directory(p.join(_directory, key));
    final manifestFile = File(p.join(entry.path, 'manifest.json'));
    if (!manifestFile.existsSync()) {
      return CacheProbeResult(hit: false, reason: 'no-entry', cacheKey: key);
    }
    try {
      final manifest = jsonDecode(await manifestFile.readAsString());
      if (manifest is! Map || manifest['version'] != 1) {
        return CacheProbeResult(
          hit: false,
          reason: 'invalid-entry',
          cacheKey: key,
        );
      }
      final declaredOutputs = manifest['declaredOutputs'];
      if (declaredOutputs is! List ||
          declaredOutputs.length != step.outputs.length ||
          !List.generate(
            step.outputs.length,
            (index) => index,
          ).every((index) => declaredOutputs[index] == step.outputs[index])) {
        return CacheProbeResult(
          hit: false,
          reason: 'outputs-changed',
          cacheKey: key,
        );
      }
      return CacheProbeResult(hit: true, reason: 'hit', cacheKey: key);
    } on Object {
      return CacheProbeResult(
        hit: false,
        reason: 'invalid-entry',
        cacheKey: key,
      );
    }
  }

  /// Removes old or excess cache entries using LRU/mtime order.
  Future<CachePruneResult> prune({Duration? maxAge, int? maxBytes}) async {
    final root = Directory(_directory);
    if (!root.existsSync()) {
      return const CachePruneResult(
        removedEntries: 0,
        freedBytes: 0,
        remainingEntries: 0,
        remainingBytes: 0,
      );
    }
    final entries = <({Directory dir, DateTime modified, int bytes})>[];
    for (final entity in root.listSync(followLinks: false)) {
      if (entity is! Directory) continue;
      final name = p.basename(entity.path);
      if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(name)) continue;
      final manifest = File(p.join(entity.path, 'manifest.json'));
      final modified = manifest.existsSync()
          ? manifest.statSync().modified
          : entity.statSync().modified;
      var bytes = 0;
      for (final child in entity.listSync(
        recursive: true,
        followLinks: false,
      )) {
        if (child is File) bytes += child.lengthSync();
      }
      entries.add((dir: entity, modified: modified, bytes: bytes));
    }
    // Oldest entries first so they are evicted before newer ones.
    entries.sort((a, b) => a.modified.compareTo(b.modified));
    final cutoff = maxAge == null ? null : DateTime.now().subtract(maxAge);
    var totalBytes = entries.fold<int>(0, (sum, entry) => sum + entry.bytes);
    var removedEntries = 0;
    var freedBytes = 0;
    var remainingEntries = entries.length;

    for (final entry in entries) {
      final expired = cutoff != null && entry.modified.isBefore(cutoff);
      final overBudget = maxBytes != null && totalBytes > maxBytes;
      if (!expired && !overBudget) continue;
      await entry.dir.delete(recursive: true);
      removedEntries++;
      remainingEntries--;
      freedBytes += entry.bytes;
      totalBytes -= entry.bytes;
    }

    return CachePruneResult(
      removedEntries: removedEntries,
      freedBytes: freedBytes,
      remainingEntries: remainingEntries,
      remainingBytes: totalBytes,
    );
  }

  @override
  Future<String?> keyFor(
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> dependencyOutputs,
  ) async {
    if (step.inputs.isEmpty || step.outputs.isEmpty) return null;
    final toolVersions = <String, String>{};
    final configuredEnvironment = step.options['env'];
    final environment = <String, String>{
      if (configuredEnvironment is Map)
        for (final entry in configuredEnvironment.entries)
          if (entry.key is String && entry.value is String)
            entry.key as String: entry.value as String,
    };
    for (final tool in [...step.cacheTools]..sort()) {
      final lookup = jsonEncode([tool, _sortedValue(environment)]);
      final version = await _toolVersions.putIfAbsent(
        lookup, () => _readToolVersion(tool, environment),
      );
      if (version == null) return null;
      toolVersions[tool] = version;
    }
    final environmentNames = [...step.cacheEnv]..sort();
    final cacheEnvironment = {
      for (final name in environmentNames)
        name: environment[name] ?? Platform.environment[name],
    };
    final inputs = <String, Object?>{};
    final orderedInputs = [...step.inputs]..sort();
    const concurrency = 8;
    for (var start = 0; start < orderedInputs.length; start += concurrency) {
      final slice = orderedInputs.skip(start).take(concurrency).toList();
      final results = await Future.wait(
        slice.map((input) async {
          final path = _resolveProjectPath(input);
          final type = FileSystemEntity.typeSync(path, followLinks: false);
          if (type == FileSystemEntityType.notFound ||
              type == FileSystemEntityType.link) {
            return null;
          }
          if (type == FileSystemEntityType.directory &&
              (path == _directory ||
                  p.isWithin(path, _directory) ||
                  p.isWithin(_directory, path) ||
                  Directory(path)
                      .listSync(recursive: true, followLinks: false)
                      .any((entity) => entity is Link))) {
            return null;
          }
          return MapEntry(input, await _hashPath(path, type));
        }),
      );
      for (final entry in results) {
        if (entry == null) return null;
        inputs[entry.key] = entry.value;
      }
    }
    final document = <String, Object?>{
      'version': 2,
      'runtime': Platform.version,
      'os': Platform.operatingSystem,
      'osVersion': Platform.operatingSystemVersion,
      'tools': toolVersions,
      'environment': cacheEnvironment,
      'id': step.id,
      'uses': step.uses,
      'options': _sortedValue(step.options),
      'inputs': inputs,
      'outputs': step.outputs,
      'dependencies': _sortedValue(dependencyOutputs),
    };
    return sha256.convert(utf8.encode(jsonEncode(document))).toString();
  }

  Future<String?> _readToolVersion(String tool, Map<String, String> environment) async {
    try {
      final process = await Process.start(
        tool, ['--version'],
        workingDirectory: _projectDirectory,
        environment: environment,
      );
      final stdout = process.stdout.transform(utf8.decoder).join();
      final stderr = process.stderr.transform(utf8.decoder).join();
      int exit;
      try {
        exit = await process.exitCode.timeout(const Duration(seconds: 10));
      } on TimeoutException {
        process.kill(ProcessSignal.sigkill);
        await process.exitCode;
        await Future.wait([stdout, stderr]);
        return null;
      }
      final output = await Future.wait([stdout, stderr]);
      if (exit != 0 || output.every((text) => text.trim().isEmpty)) return null;
      return jsonEncode(output.map((text) => text.trim()).toList());
    } on ProcessException {
      return null;
    } on FileSystemException {
      return null;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<CachedStepResult?> restore(PipelineStepConfig step, String key) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) return null;
    final entry = Directory(p.join(_directory, key));
    final manifestFile = File(p.join(entry.path, 'manifest.json'));
    if (!manifestFile.existsSync()) return null;
    try {
      final manifest = jsonDecode(await manifestFile.readAsString());
      if (manifest is! Map || manifest['version'] != 1) return null;
      final declaredOutputs = manifest['declaredOutputs'];
      if (declaredOutputs is! List ||
          declaredOutputs.length != step.outputs.length ||
          !List.generate(
            step.outputs.length,
            (index) => index,
          ).every((index) => declaredOutputs[index] == step.outputs[index])) {
        return null;
      }
      final outputKinds = manifest['outputKinds'];
      if (outputKinds is! List ||
          outputKinds.length != step.outputs.length ||
          outputKinds.any((kind) => kind != 'file' && kind != 'directory')) {
        return null;
      }
      final rawOutputs = manifest['outputs'];
      if (rawOutputs is! Map) return null;
      final outputs = <String, Object?>{};
      for (final item in rawOutputs.entries) {
        if (item.key is! String) return null;
        outputs[item.key as String] = item.value;
      }
      final rawFiles = manifest['files'];
      if (rawFiles is! List) return null;
      final validated = <Map<String, String>>[];
      for (final record in rawFiles) {
        if (record is! Map ||
            record['output'] is! String ||
            record['file'] is! String ||
            record['relative'] is! String ||
            record['kind'] is! String ||
            record['sha256'] is! String ||
            !step.outputs.contains(record['output']) ||
            outputKinds[step.outputs.indexOf(record['output'])] !=
                record['kind']) {
          return null;
        }
        final destination = _resolveOutputPath(record['output'] as String);
        final relative = record['relative'] as String;
        final sourceDirectory = p.normalize(
          p.join(entry.path, record['file'] as String),
        );
        final sourcePath = p.normalize(p.join(sourceDirectory, relative));
        if (p.isAbsolute(relative) ||
            p.isAbsolute(record['file'] as String) ||
            !p.isWithin(entry.path, sourcePath) ||
            (record['kind'] == 'directory' &&
                !p.isWithin(
                  destination,
                  p.normalize(p.join(destination, relative)),
                ))) {
          return null;
        }
        final source = File(sourcePath);
        if (!source.existsSync()) return null;
        if (await _hashFileStream(source) != record['sha256']) {
          return null;
        }
        validated.add({
          'output': destination,
          'source': source.path,
          'relative': relative,
          'kind': record['kind'] as String,
          'sha256': record['sha256'] as String,
        });
      }
      for (final output in step.outputs) {
        final destination = _resolveOutputPath(output);
        final type = FileSystemEntity.typeSync(destination, followLinks: false);
        if (type != FileSystemEntityType.notFound) {
          if (type == FileSystemEntityType.directory) {
            Directory(destination).deleteSync(recursive: true);
          } else {
            File(destination).deleteSync();
          }
        }
      }
      for (final record in validated) {
        final destination = record['output']!;
        final targetPath = record['kind'] == 'file'
            ? destination
            : p.join(destination, record['relative']!);
        final target = File(targetPath);
        target.parent.createSync(recursive: true);
        await File(record['source']!).copy(target.path);
      }
      for (var index = 0; index < step.outputs.length; index++) {
        final output = step.outputs[index];
        final destination = _resolveOutputPath(output);
        final type = FileSystemEntity.typeSync(destination, followLinks: false);
        if (outputKinds[index] == 'file' && type != FileSystemEntityType.file) {
          return null;
        }
        if (outputKinds[index] == 'directory' &&
            type != FileSystemEntityType.directory) {
          return null;
        }
      }
      return CachedStepResult(Map.unmodifiable(outputs));
    } on Object {
      return null;
    }
  }

  @override
  Future<void> store(
    PipelineStepConfig step,
    String key,
    Map<String, Object?> outputs,
  ) async {
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(key)) {
      throw FormatException('Invalid pipeline cache key: $key');
    }
    final encodedOutputs = jsonEncode(outputs);
    _directoryExists();
    final temporary = Directory(_directory).createTempSync('.pending-$key-');
    final records = <Map<String, String>>[];
    final outputKinds = <String>[];
    try {
      for (var index = 0; index < step.outputs.length; index++) {
        final output = step.outputs[index];
        final source = _resolveOutputPath(output);
        final type = FileSystemEntity.typeSync(source, followLinks: false);
        if (type == FileSystemEntityType.notFound ||
            type == FileSystemEntityType.link) {
          return;
        }
        outputKinds.add(
          type == FileSystemEntityType.directory ? 'directory' : 'file',
        );
        final paths = type == FileSystemEntityType.directory
            ? _directoryFiles(source)
            : [source];
        for (final path in paths) {
          final relative = type == FileSystemEntityType.directory
              ? p.relative(path, from: source)
              : p.basename(path);
          final cachePath = p.join('files_$index', relative);
          final target = File(p.join(temporary.path, cachePath));
          target.parent.createSync(recursive: true);
          final digest = await _copyAndHash(File(path), target);
          records.add({
            'output': output,
            'file': 'files_$index',
            'relative': relative,
            'kind': type == FileSystemEntityType.directory
                ? 'directory'
                : 'file',
            'sha256': digest,
          });
        }
      }
      final manifest = jsonEncode({
        'version': 1,
        'declaredOutputs': step.outputs,
        'outputKinds': outputKinds,
        'outputs': jsonDecode(encodedOutputs),
        'files': records,
      });
      await File(
        p.join(temporary.path, 'manifest.json'),
      ).writeAsString(manifest);
      _directoryExists();
      final destination = Directory(p.join(_directory, key));
      // Published entries are immutable. Concurrent writers can race to
      // publish the same key without deleting an entry another reader uses.
      if (!destination.existsSync()) {
        try {
          await temporary.rename(destination.path);
        } on FileSystemException {
          if (!destination.existsSync()) rethrow;
        }
      }
    } finally {
      if (temporary.existsSync()) temporary.deleteSync(recursive: true);
    }
  }

  String _resolveProjectPath(String relative) {
    if (p.isAbsolute(relative)) {
      throw FormatException(
        'Pipeline paths must be project-relative: $relative',
      );
    }
    final resolved = p.normalize(p.join(_projectDirectory, relative));
    if (!p.isWithin(_projectDirectory, resolved) &&
        resolved != _projectDirectory) {
      throw FormatException('Pipeline path escapes the project: $relative');
    }
    return resolved;
  }

  String _resolveOutputPath(String relative) {
    final resolved = _resolveProjectPath(relative);
    if (resolved == _projectDirectory ||
        resolved == _directory ||
        p.isWithin(resolved, _directory) ||
        p.isWithin(_directory, resolved)) {
      throw FormatException(
        'Pipeline output cannot replace the project root or its build cache: $relative',
      );
    }
    return resolved;
  }

  void _directoryExists() => Directory(_directory).createSync(recursive: true);

  List<String> _directoryFiles(String path) {
    final entities = Directory(
      path,
    ).listSync(recursive: true, followLinks: false);
    if (entities.any((entity) => entity is Link)) {
      throw FormatException(
        'Cached outputs cannot contain symbolic links: $path',
      );
    }
    return entities.whereType<File>().map((file) => file.path).toList();
  }

  Future<String> _hashPath(String path, FileSystemEntityType type) async {
    if (type == FileSystemEntityType.file) {
      return _hashFileWithStatCache(File(path));
    }
    final files =
        Directory(path)
            .listSync(recursive: true, followLinks: false)
            .whereType<File>()
            .toList()
          ..sort(
            (a, b) => p
                .relative(a.path, from: path)
                .compareTo(p.relative(b.path, from: path)),
          );
    final chunks = <String>[];
    for (final file in files) {
      chunks.add(p.relative(file.path, from: path));
      chunks.add(await _hashFileWithStatCache(file));
    }
    return sha256.convert(utf8.encode(jsonEncode(chunks))).toString();
  }

  Future<String> _hashFileWithStatCache(File file) async {
    final stat = await file.stat();
    final modifiedMicros = stat.modified.microsecondsSinceEpoch;
    final cached = _statHashCache[file.path];
    if (cached != null &&
        cached.size == stat.size &&
        cached.modifiedMicros == modifiedMicros) {
      return cached.sha256;
    }
    final digest = await _hashFileStream(file);
    _statHashCache[file.path] = (
      size: stat.size,
      modifiedMicros: modifiedMicros,
      sha256: digest,
    );
    return digest;
  }

  Future<String> _hashFileStream(File file) async {
    final digest = await sha256.bind(file.openRead()).first;
    return digest.toString();
  }

  Future<String> _copyAndHash(File source, File destination) async {
    final output = destination.openWrite();
    final digestCompleter = Completer<Digest>();
    final hashSink = sha256.startChunkedConversion(
      ChunkedConversionSink<Digest>.withCallback(
        (digests) => digestCompleter.complete(digests.single),
      ),
    );
    try {
      await for (final chunk in source.openRead()) {
        hashSink.add(chunk);
        output.add(chunk);
      }
      hashSink.close();
      await output.flush();
    } finally {
      await output.close();
    }
    return (await digestCompleter.future).toString();
  }
}

Object? _sortedValue(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return {for (final key in keys) key: _sortedValue(value[key])};
  }
  if (value is Iterable) return value.map(_sortedValue).toList();
  return value;
}
