import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';
import 'package:path/path.dart' as p;

/// Writes a level to disk. Both writes go through a temporary file and a rename,
/// so a crash mid-save leaves the previous file intact rather than a half-written
/// one.
class LevelSaver {
  const LevelSaver._();

  /// Saves [document] over the level file at [path]. Saves work in progress even
  /// when the level has validation errors: the errors are for the validation
  /// panel to show, not a reason to lose the designer's work.
  static void save(String path, LevelDocument document) {
    _writeAtomically(path, encodeLevelJson(document.toJson()));
  }

  /// Writes a backup of [document] under the project's `.studio/autosave` folder,
  /// leaving the level file itself untouched. Returns the backup's path.
  static String autosave({
    required String projectRoot,
    required String levelPath,
    required LevelDocument document,
  }) {
    final backup = autosavePath(projectRoot: projectRoot, levelPath: levelPath);
    _writeAtomically(backup, encodeLevelJson(document.toJson()));
    return backup;
  }

  /// Location used for a level's recovery snapshot.
  static String autosavePath({
    required String projectRoot,
    required String levelPath,
  }) {
    final root = p.normalize(p.absolute(projectRoot));
    final levelsRoot = p.normalize(p.join(root, 'assets', 'levels'));
    final normalizedLevel = p.normalize(
      p.isAbsolute(levelPath) ? levelPath : p.join(root, levelPath),
    );
    final String relative;
    try {
      relative = p.relative(normalizedLevel, from: levelsRoot);
    } on Object {
      throw ArgumentError.value(
        levelPath,
        'levelPath',
        'must be inside the project assets/levels directory',
      );
    }
    if (p.isAbsolute(relative) ||
        relative == '..' ||
        relative.startsWith('..${p.separator}')) {
      throw ArgumentError.value(
        levelPath,
        'levelPath',
        'must be inside the project assets/levels directory',
      );
    }

    // Preserve the original path for root-level files, while keeping nested
    // levels in matching subdirectories so equal basenames cannot collide.
    final location = p.dirname(relative) == '.'
        ? p.basename(relative)
        : p.join('levels', relative);
    return p.join(root, '.studio', 'autosave', location);
  }

  /// Returns the old basename-only snapshot path when it belongs to exactly one
  /// level. Older Studio versions used this path for nested levels too, where it
  /// could collide with another level of the same name.
  static String? legacyAutosavePathIfUnambiguous({
    required String projectRoot,
    required String levelPath,
  }) {
    final candidate = _legacyAutosavePath(projectRoot, levelPath);
    if (!File(candidate).existsSync()) return null;
    return _levelBasenameMatchCount(projectRoot, levelPath) == 1
        ? candidate
        : null;
  }

  /// Whether an old basename-only snapshot exists but matches multiple levels.
  /// Such a draft is preserved on disk and never offered to the wrong level.
  static bool hasAmbiguousLegacyAutosave({
    required String projectRoot,
    required String levelPath,
  }) =>
      File(_legacyAutosavePath(projectRoot, levelPath)).existsSync() &&
      _levelBasenameMatchCount(projectRoot, levelPath) > 1;

  static String _legacyAutosavePath(String projectRoot, String levelPath) =>
      p.join(
        p.normalize(p.absolute(projectRoot)),
        '.studio',
        'autosave',
        p.basename(levelPath),
      );

  static int _levelBasenameMatchCount(String projectRoot, String levelPath) {
    final levels = Directory(
      p.join(p.normalize(p.absolute(projectRoot)), 'assets', 'levels'),
    );
    if (!levels.existsSync()) return 0;
    var matches = 0;
    try {
      for (final entry in levels.listSync(recursive: true, followLinks: false)) {
        if (entry is File && p.basename(entry.path) == p.basename(levelPath)) {
          matches++;
          if (matches > 1) return matches;
        }
      }
    } on Object {
      return 0;
    }
    return matches;
  }

  /// Removes a recovered draft after the level has been saved or discarded.
  static void clearAutosave({
    required String projectRoot,
    required String levelPath,
  }) {
    final paths = <String>{
      autosavePath(projectRoot: projectRoot, levelPath: levelPath),
    };
    final legacy = legacyAutosavePathIfUnambiguous(
      projectRoot: projectRoot,
      levelPath: levelPath,
    );
    if (legacy != null) paths.add(legacy);
    for (final path in paths) {
      final backup = File(path);
      if (backup.existsSync()) backup.deleteSync();
    }
  }

  static void _writeAtomically(String path, String contents) {
    final target = File(path)..createSync(recursive: true);
    final temp = File('$path.tmp')..writeAsStringSync(contents, flush: true);
    temp.renameSync(target.path);
  }
}
