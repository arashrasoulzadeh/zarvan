import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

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
    return File(p.join(_root, '.studio', 'autosave', 'documents', '$key.json'));
  }

  String? read() {
    final file = _snapshotFile;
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
    final temp = File('${file.path}.tmp');
    try {
      file.parent.createSync(recursive: true);
      temp.writeAsStringSync(
        jsonEncode({'version': 1, 'path': relative, 'content': content}),
        flush: true,
      );
      temp.renameSync(file.path);
      return true;
    } on FileSystemException {
      try {
        if (temp.existsSync()) temp.deleteSync();
      } on FileSystemException {
        // The next recovery write replaces this temporary file.
      }
      return false;
    }
  }

  bool clear() {
    final file = _snapshotFile;
    if (file == null) return false;
    try {
      if (file.existsSync()) file.deleteSync();
      return true;
    } on FileSystemException {
      return false;
    }
  }
}
