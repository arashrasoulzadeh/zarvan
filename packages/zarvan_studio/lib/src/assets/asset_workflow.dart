import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../project/atomic_file.dart';

/// A missing project asset path referenced by JSON files.
class MissingAsset {
  const MissingAsset(this.path, this.documents);
  final String path;
  final List<String> documents;
}

/// File-based asset import and reference repair for a project.
class AssetWorkflow {
  AssetWorkflow(this.root);
  final String root;

  /// Resolves an asset-relative path, rejecting traversal and symlinks.
  String assetPath(String relative) {
    final base = p.normalize(p.absolute(root, 'assets'));
    final full = p.normalize(p.absolute(root, relative));
    if (!p.isWithin(base, full)) throw const FormatException('Path must be inside assets.');
    var current = full;
    while (current != base) {
      if (FileSystemEntity.typeSync(current, followLinks: false) == FileSystemEntityType.link) {
        throw const FormatException('Asset symlinks are not supported.');
      }
      final parent = p.dirname(current);
      if (parent == current) throw const FormatException('Invalid asset path.');
      current = parent;
    }
    if (FileSystemEntity.typeSync(base, followLinks: false) == FileSystemEntityType.link) {
      throw const FormatException('Asset symlinks are not supported.');
    }
    return full;
  }

  File _document(String path) {
    final base = p.normalize(p.absolute(root));
    final full = p.normalize(p.absolute(root, path));
    if (!p.isWithin(base, full)) throw const FormatException('Document is outside the project.');
    var current = full;
    while (current != base) {
      if (FileSystemEntity.typeSync(current, followLinks: false) == FileSystemEntityType.link) {
        throw const FormatException('Document symlinks are not supported.');
      }
      final parent = p.dirname(current);
      if (parent == current) throw const FormatException('Invalid document path.');
      current = parent;
    }
    if (FileSystemEntity.typeSync(base, followLinks: false) == FileSystemEntityType.link) {
      throw const FormatException('Document symlinks are not supported.');
    }
    return File(full);
  }

  /// Copies a selected file into assets without overwriting an existing file.
  Future<String> importFile(File source, String directory) async {
    final relative = p.join('assets', directory, p.basename(source.path));
    final target = assetPath(relative);
    final file = File(target);
    if (await file.exists()) throw StateError('Destination already exists.');
    final bytes = await source.readAsBytes();
    await file.parent.create(recursive: true);
    // Exclusive creation avoids replacing a file created after the check.
    await file.create(exclusive: true);
    try {
      await file.writeAsBytes(bytes, flush: true);
    } on Object {
      await file.delete();
      rethrow;
    }
    return p.relative(target, from: root);
  }

  /// Finds string values beginning with assets/ that do not resolve on disk.
  Future<List<MissingAsset>> findMissing(Iterable<String> documents) async {
    final missing = <String, Set<String>>{};
    for (final document in documents) {
      try {
        final data = jsonDecode(await _document(document).readAsString());
        void visit(dynamic value) {
          if (value is Map) {
            for (final child in value.values) { visit(child); }
          } else if (value is List) {
            for (final child in value) { visit(child); }
          } else if (value is String && (value.startsWith('assets/') || value.startsWith('assets\\'))) {
            try {
              if (!File(assetPath(value)).existsSync()) {
                (missing[value] ??= <String>{}).add(document);
              }
            } on FormatException {
              // Invalid paths cannot be repaired automatically.
            }
          }
        }
        visit(data);
      } on Object {
        // Malformed or unreadable JSON is handled by the document editor.
      }
    }
    return [for (final entry in missing.entries) MissingAsset(entry.key, entry.value.toList())];
  }

  /// Replaces exact string values in the listed documents after checking for
  /// concurrent changes. Returns the number of replacements.
  Future<int> repair(MissingAsset missing, String replacement) async {
    if (!await File(assetPath(replacement)).exists()) {
      throw const FormatException('Replacement asset does not exist.');
    }
    assetPath(missing.path);
    final pending = <(File, String, String)>[];
    var count = 0;
    for (final path in missing.documents) {
      final file = _document(path);
      final original = await file.readAsString();
      final data = jsonDecode(original);
      var changed = false;
      dynamic visit(dynamic value) {
        if (value is Map) return {for (final key in value.keys) key: visit(value[key])};
        if (value is List) return [for (final child in value) visit(child)];
        if (value == missing.path) {
          changed = true;
          count++;
          return replacement;
        }
        return value;
      }
      final updated = visit(data);
      if (changed) pending.add((file, original, '${const JsonEncoder.withIndent('  ').convert(updated)}\n'));
    }
    for (final (file, original, _) in pending) {
      if (await file.readAsString() != original) throw StateError('A document changed during repair.');
    }
    for (final (file, _, updated) in pending) {
      writeTextAtomically(file, updated);
    }
    return count;
  }
}
