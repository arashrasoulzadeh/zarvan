import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'atomic_file.dart';

/// Stores recoverable editor buffers inside a project's ignored `.studio` data.
/// The original document is never changed until the user saves it.
class ProjectDocumentRecovery {
  ProjectDocumentRecovery({
    required String projectRoot,
    required String filePath,
  }) : _filePath = p.normalize(p.absolute(filePath)),
       _root = p.normalize(p.absolute(projectRoot));

  final String _root;
  final String _filePath;

  String? get _relativePath {
    try {
      final relative = p.relative(_filePath, from: _root);
      final parentPrefix = '..${p.separator}';
      if (relative == '..' ||
          relative.startsWith(parentPrefix) ||
          p.isAbsolute(relative)) {
        return null;
      }
      return relative;
    } on Object {
      return null;
    }
  }

  File? get _snapshotFile {
    final relative = _relativePath;
    if (relative == null) return null;
    final key = base64Url.encode(utf8.encode(relative)).replaceAll('=', '');
    final directory = p.join(_root, '.studio', 'autosave', 'documents');
    // Keep each path component below common filesystem filename limits.
    if (key.length <= 240) return File(p.join(directory, '$key.json'));
    final segments = <String>[];
    for (var start = 0; start < key.length; start += 120) {
      final end = (start + 120).clamp(0, key.length);
      segments.add(key.substring(start, end));
    }
    return File(
      p.joinAll([
        directory,
        ...segments.take(segments.length - 1),
        '${segments.last}.json',
      ]),
    );
  }

  File? get _legacyFile {
    final relative = _relativePath;
    if (relative == null) return null;
    final key = base64Url.encode(utf8.encode(relative)).replaceAll('=', '');
    if (key.length <= 240 || key.length > 250) return null;
    return File(p.join(_root, '.studio', 'autosave', 'documents', '$key.json'));
  }

  String? read() {
    var file = _snapshotFile;
    if (file == null) return null;
    if (!file.existsSync()) file = _legacyFile;
    if (file == null || !file.existsSync()) return null;
    try {
      final value = jsonDecode(file.readAsStringSync());
      if (value is! Map<String, dynamic> ||
          value['version'] != 1 ||
          value['path'] != _relativePath ||
          value['content'] is! String) {
        return null;
      }
      return value['content'] as String;
    } on Object {
      return null;
    }
  }

  bool write(String content) {
    final file = _snapshotFile;
    final relative = _relativePath;
    if (file == null || relative == null) return false;
    try {
      writeTextAtomically(
        file,
        jsonEncode({'version': 1, 'path': relative, 'content': content}),
      );
      return true;
    } on FileSystemException {
      return false;
    }
  }

  bool clear() {
    final file = _snapshotFile;
    if (file == null) return false;
    try {
      for (final candidate in [file, _legacyFile]) {
        if (candidate != null && candidate.existsSync()) candidate.deleteSync();
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }
}
