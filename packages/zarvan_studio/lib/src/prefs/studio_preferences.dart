import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

/// Shared Studio preferences that apply outside any individual game project.
class StudioPreferences {
  StudioPreferences._();

  static final themeMode = ValueNotifier(ThemeMode.system);

  static Map<String, dynamic> read(File file) {
    try {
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
    file.writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(preferences),
    );
  }

  static void set(File file, String key, Object? value) {
    final preferences = read(file)..[key] = value;
    write(file, preferences);
  }
}
