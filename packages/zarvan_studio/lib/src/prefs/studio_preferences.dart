import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

/// Shared Studio preferences that apply outside any individual game project.
class StudioPreferences {
  StudioPreferences._();

  static final themeMode = ValueNotifier(ThemeMode.system);

  static Map<String, dynamic> read(File file) {
    try {
      final backup = File('${file.path}.bak');
      if (!file.existsSync() && backup.existsSync()) {
        backup.renameSync(file.path);
      }
      final decoded = jsonDecode(file.readAsStringSync());
      return decoded is Map ? Map<String, dynamic>.from(decoded) : {};
    } on Object {
      return {};
    }
  }

  static ThemeMode readThemeMode(File file) {
    final name = read(file)['themeMode'];
    return ThemeMode.values.firstWhere(
      (mode) => mode.name == name,
      orElse: () => ThemeMode.system,
    );
  }

  static void write(File file, Map<String, dynamic> preferences) {
    file.parent.createSync(recursive: true);
    final temporary = File(
      '${file.path}.$pid.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    final backup = File('${file.path}.bak');
    try {
      temporary.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(preferences),
        flush: true,
      );
      if (file.existsSync()) {
        if (backup.existsSync()) backup.deleteSync();
        file.renameSync(backup.path);
      }
      try {
        temporary.renameSync(file.path);
      } on Object {
        if (!file.existsSync() && backup.existsSync()) {
          backup.renameSync(file.path);
        }
        rethrow;
      }
      if (backup.existsSync()) {
        try {
          backup.deleteSync();
        } on Object {
          // A valid new file is already in place; a stale backup is harmless.
        }
      }
    } on Object {
      if (temporary.existsSync()) {
        try {
          temporary.deleteSync();
        } on Object {
          // Preserve the original write error.
        }
      }
      rethrow;
    }
  }

  static void set(File file, String key, Object? value) {
    final preferences = read(file)..[key] = value;
    write(file, preferences);
  }
}
