import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart' show Level;

typedef _FileStamp = (DateTime, DateTime, int);

/// Avoids decoding large level JSON files on every workspace rebuild, while
/// checking disk metadata so external edits can change the classification.
class LevelFileClassifier {
  final String Function(File) _read;
  final _cache = <String, (_FileStamp, bool)>{};

  /// The optional reader allows tests to count actual file reads.
  LevelFileClassifier({String Function(File)? read})
    : _read = read ?? ((file) => file.readAsStringSync());

  /// Whether this path contains an engine level rather than a game sidecar.
  bool isLevel(String path) {
    final file = File(path);
    try {
      final stat = file.statSync();
      if (stat.type != FileSystemEntityType.file) {
        _cache.remove(path);
        return false;
      }
      final stamp = (stat.modified, stat.changed, stat.size);
      final cached = _cache[path];
      if (cached != null && cached.$1 == stamp) return cached.$2;
      final result = Level.looksLikeDocument(jsonDecode(_read(file)));
      _cache[path] = (stamp, result);
      return result;
    } on Object {
      // Do not cache failures: another tool may still be writing the file.
      _cache.remove(path);
      return false;
    }
  }

  /// Drops classifications when the project root changes.
  void clear() => _cache.clear();
}
