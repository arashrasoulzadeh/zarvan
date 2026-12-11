import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'pipeline_event.dart';

/// Retains copies of declared outputs in a trusted local filesystem store.
/// References are not authorization tokens. The host must authorize access
/// and isolate build workspaces before exposing this API to remote users.
///
/// Storage is opt-in and has no automatic eviction. The project, store and
/// destination must not be modified concurrently by untrusted processes.
class FilePipelineArtifactStore {
  /// Creates a store without touching the filesystem.
  FilePipelineArtifactStore({
    required String projectDirectory,
    String directory = '.zarvan/build/artifacts',
  }) : _project = p.normalize(p.absolute(projectDirectory)),
       _root = p.normalize(p.isAbsolute(directory)
           ? directory
           : p.join(p.absolute(projectDirectory), directory));

  final String _project;
  final String _root;

  /// Copies an output and derives its reference from the retained bytes.
  /// Rejects links, escaping paths and outputs overlapping the store.
  Future<PipelineArtifactReference> retain({
    required String runId,
    required String stepId,
    required String output,
  }) async {
    final source = p.normalize(p.join(_project, output));
    if (p.isAbsolute(output) || !p.isWithin(_project, source) ||
        _overlaps(source, _root)) {
      throw FormatException('Invalid retained artifact path: $output');
    }
    _rejectLinks(source);
    _rejectLinks(_root);
    final kind = _kind(source);
    final root = Directory(_root);
    await root.create(recursive: true);
    final staging = await root.createTemp('.pending-');
    try {
      final payload = p.join(staging.path, 'payload');
      await _copy(source, payload, kind);
      final (size, digest) = await _measure(payload, kind);
      final reference = PipelineArtifactReference(
        runId: runId, stepId: stepId, path: output,
        size: size, sha256: digest, kind: kind,
      );
      final destination = _location(reference);
      if (FileSystemEntity.typeSync(destination, followLinks: false) ==
          FileSystemEntityType.notFound) {
        try {
          await staging.rename(destination);
        } on FileSystemException {
          // A concurrent identical publication may already exist.
          if (!Directory(destination).existsSync()) rethrow;
        }
      }
      await _verify(reference);
      return reference;
    } finally {
      if (staging.existsSync()) await staging.delete(recursive: true);
    }
  }

  /// Copies a retained artifact to a new caller-selected path.
  /// Verifies the staged copy before publication; never intentionally
  /// overwrites an existing destination or exposes a corrupt staged copy.
  Future<void> export(
    PipelineArtifactReference reference,
    String destination,
  ) async {
    final source = await _verify(reference);
    final target = p.normalize(p.absolute(destination));
    if (_overlaps(target, _root)) {
      throw const FormatException('Export destination overlaps artifact store.');
    }
    _rejectLinks(target);
    if (FileSystemEntity.typeSync(target, followLinks: false) !=
        FileSystemEntityType.notFound) {
      throw FileSystemException('Export destination already exists.', target);
    }
    final parent = Directory(p.dirname(target));
    if (!parent.existsSync()) {
      throw FileSystemException('Export parent must exist.', parent.path);
    }
    final staging = await parent.createTemp('.zarvan-export-');
    try {
      final payload = p.join(staging.path, 'payload');
      final kind = reference.kind!;
      await _copy(source, payload, kind);
      final (size, hash) = await _measure(payload, kind);
      if (size != reference.size || hash != reference.sha256) {
        throw const FormatException('Retained artifact integrity mismatch.');
      }
      if (FileSystemEntity.typeSync(target, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw FileSystemException('Export destination already exists.', target);
      }
      if (kind == PipelineArtifactKind.file) {
        await File(payload).rename(target);
      } else {
        await Directory(payload).rename(target);
      }
    } finally {
      await staging.delete(recursive: true);
    }
  }

  String _location(PipelineArtifactReference reference) {
    if (reference.kind == null || reference.size < 0 ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(reference.sha256)) {
      throw const FormatException('Invalid retained artifact reference.');
    }
    final key = sha256.convert(utf8.encode(jsonEncode(reference.toJson())));
    return p.join(_root, key.toString());
  }

  Future<String> _verify(PipelineArtifactReference reference) async {
    final payload = p.join(_location(reference), 'payload');
    _rejectLinks(payload);
    final kind = _kind(payload);
    if (kind != reference.kind) {
      throw const FormatException('Retained artifact type mismatch.');
    }
    final (size, hash) = await _measure(payload, kind);
    if (size != reference.size || hash != reference.sha256) {
      throw const FormatException('Retained artifact integrity mismatch.');
    }
    return payload;
  }

  static bool _overlaps(String a, String b) =>
      a == b || p.isWithin(a, b) || p.isWithin(b, a);

  static void _rejectLinks(String path) {
    var current = path;
    while (true) {
      if (FileSystemEntity.typeSync(current, followLinks: false) ==
          FileSystemEntityType.link) {
        throw FormatException('Symbolic links are not supported: $current');
      }
      final parent = p.dirname(current);
      if (parent == current) break;
      current = parent;
    }
  }

  static PipelineArtifactKind _kind(String path) =>
      switch (FileSystemEntity.typeSync(path, followLinks: false)) {
        FileSystemEntityType.file => PipelineArtifactKind.file,
        FileSystemEntityType.directory => PipelineArtifactKind.directory,
        _ => throw FileSystemException('Artifact is missing or unsupported.', path),
      };

  static Future<List<FileSystemEntity>> _entries(String path) async {
    final entries = await Directory(path)
        .list(recursive: true, followLinks: false).toList();
    if (entries.any((entry) => entry is! File && entry is! Directory)) {
      throw const FormatException('Artifact contains unsupported links or entries.');
    }
    entries.sort((a, b) => a.path.compareTo(b.path));
    return entries;
  }

  static Future<void> _copy(
    String source, String target, PipelineArtifactKind kind,
  ) async {
    _rejectLinks(source);
    if (kind == PipelineArtifactKind.file) {
      await File(source).copy(target);
      return;
    }
    await Directory(target).create();
    for (final entity in await _entries(source)) {
      final path = p.join(target, p.relative(entity.path, from: source));
      if (entity is Directory) {
        await Directory(path).create(recursive: true);
      } else {
        await File(path).parent.create(recursive: true);
        await File(entity.path).copy(path);
      }
    }
  }

  static Future<(int, String)> _measure(
    String path, PipelineArtifactKind kind,
  ) async {
    if (kind == PipelineArtifactKind.file) {
      final file = File(path);
      return (await file.length(), (await sha256.bind(file.openRead()).first).toString());
    }
    final digests = <String>[];
    var size = 0;
    for (final file in (await _entries(path)).whereType<File>()) {
      size += await file.length();
      digests.add(p.relative(file.path, from: path));
      digests.add((await sha256.bind(file.openRead()).first).toString());
    }
    return (size, sha256.convert(utf8.encode(jsonEncode(digests))).toString());
  }
}
