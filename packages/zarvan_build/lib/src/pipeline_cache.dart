import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pipeline_config.dart';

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

  @override
  Future<String?> keyFor(
    PipelineStepConfig step,
    Map<String, Map<String, Object?>> dependencyOutputs,
  ) async {
    if (step.inputs.isEmpty || step.outputs.isEmpty) return null;
    final inputs = <String, Object?>{};
    final orderedInputs = [...step.inputs]..sort();
    for (final input in orderedInputs) {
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
      inputs[input] = await _hashPath(path, type);
    }
    final document = <String, Object?>{
      'version': 1,
      'id': step.id,
      'uses': step.uses,
      'options': _sortedValue(step.options),
      'inputs': inputs,
      'outputs': step.outputs,
      'dependencies': _sortedValue(dependencyOutputs),
    };
    return sha256.convert(utf8.encode(jsonEncode(document))).toString();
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
        if (sha256.convert(await source.readAsBytes()).toString() !=
            record['sha256']) {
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
    final temporary = Directory(
      p.join(_directory, '.$key-${DateTime.now().microsecondsSinceEpoch}.tmp'),
    );
    temporary.createSync(recursive: true);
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
          await File(path).copy(target.path);
          records.add({
            'output': output,
            'file': 'files_$index',
            'relative': relative,
            'kind': type == FileSystemEntityType.directory
                ? 'directory'
                : 'file',
            'sha256': sha256.convert(await File(path).readAsBytes()).toString(),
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
      if (destination.existsSync()) destination.deleteSync(recursive: true);
      await temporary.rename(destination.path);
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
      return sha256.convert(await File(path).readAsBytes()).toString();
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
      chunks.add(sha256.convert(await file.readAsBytes()).toString());
    }
    return sha256.convert(utf8.encode(jsonEncode(chunks))).toString();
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
