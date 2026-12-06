import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:yaml/yaml.dart';

/// Project map assigning source assets to shared, scene, or lazy group packs.
class ZarvanAssetManifest {
  ZarvanAssetManifest({
    required List<String> shared,
    required Map<String, List<String>> scenes,
    Map<String, List<String>> groups = const {},
  }) : shared = List.unmodifiable(shared),
       scenes = Map.unmodifiable({
         for (final entry in scenes.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       }),
       groups = Map.unmodifiable({
         for (final entry in groups.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       }) {
    _validate();
  }

  final List<String> shared;
  final Map<String, List<String>> scenes;
  final Map<String, List<String>> groups;

  factory ZarvanAssetManifest.fromYaml(String source) {
    final decoded = loadYaml(source);
    if (decoded is! YamlMap || decoded['version'] != 1) {
      throw const FormatException(
        'Asset manifest must be a mapping with version: 1.',
      );
    }
    final shared = _stringList(decoded['shared'] ?? const [], 'shared');
    final rawScenes = decoded['scenes'] ?? const <String, Object?>{};
    if (rawScenes is! YamlMap && rawScenes is! Map)
      throw const FormatException('scenes must be a mapping.');
    final scenes = <String, List<String>>{};
    for (final entry in (rawScenes as Map).entries) {
      if (entry.key is! String)
        throw const FormatException('Scene IDs must be strings.');
      scenes[entry.key as String] = _stringList(
        entry.value,
        'scenes.${entry.key}',
      );
    }
    final rawGroups = decoded['groups'] ?? const <String, Object?>{};
    if (rawGroups is! YamlMap && rawGroups is! Map)
      throw const FormatException('groups must be a mapping.');
    final groups = <String, List<String>>{};
    for (final entry in (rawGroups as Map).entries) {
      if (entry.key is! String)
        throw const FormatException('Group IDs must be strings.');
      groups[entry.key as String] = _stringList(
        entry.value,
        'groups.${entry.key}',
      );
    }
    return ZarvanAssetManifest(shared: shared, scenes: scenes, groups: groups);
  }

  factory ZarvanAssetManifest.fromJson(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map ||
        decoded['version'] != 1 ||
        decoded['shared'] is! List ||
        decoded['scenes'] is! Map ||
        (decoded['groups'] != null && decoded['groups'] is! Map)) {
      throw const FormatException('Invalid asset manifest JSON.');
    }
    return ZarvanAssetManifest(
      shared: _stringList(decoded['shared'], 'shared'),
      scenes: {
        for (final entry in (decoded['scenes'] as Map).entries)
          entry.key as String: _stringList(entry.value, 'scenes.${entry.key}'),
      },
      groups: {
        for (final entry in (decoded['groups'] as Map? ?? const {}).entries)
          entry.key as String: _stringList(entry.value, 'groups.${entry.key}'),
      },
    );
  }

  String toJson() => const JsonEncoder.withIndent('  ').convert({
    'version': 1,
    'shared': [...shared]..sort(),
    'scenes': {
      for (final id in scenes.keys.toList()..sort())
        id: [...scenes[id]!]..sort(),
    },
    'groups': {
      for (final id in groups.keys.toList()..sort())
        id: [...groups[id]!]..sort(),
    },
  });

  /// Resolve declared paths and fail for absent sources or duplicate owners.
  Map<String, File> resolveFiles(String projectRoot) {
    final declarations = <String, List<String>>{
      'shared': shared,
      ...scenes,
      for (final entry in groups.entries) 'group:${entry.key}': entry.value,
    };
    final result = <String, File>{};
    final owners = <String, String>{};
    for (final entry in declarations.entries) {
      for (final asset in entry.value) {
        final normalized = p.posix.normalize(asset);
        if (normalized.startsWith('../') ||
            normalized == '.' ||
            normalized == 'assets/packs' ||
            normalized.startsWith('assets/packs/')) {
          throw FormatException('Invalid or generated asset path "$asset".');
        }
        final previous = owners[normalized];
        if (previous != null)
          throw FormatException(
            'Asset "$normalized" is assigned to both "$previous" and "${entry.key}".',
          );
        owners[normalized] = entry.key;
        final file = File(p.join(projectRoot, normalized));
        if (!file.existsSync())
          throw FormatException('Declared asset "$normalized" does not exist.');
        result[normalized] = file;
      }
    }
    return result;
  }

  void _validate() {
    final owners = <String, String>{};
    for (final id in scenes.keys) {
      if (id == 'shared' || !_validId.hasMatch(id)) {
        throw FormatException('Invalid scene ID "$id".');
      }
    }
    for (final id in groups.keys) {
      if (!_validId.hasMatch(id)) {
        throw FormatException('Invalid asset group ID "$id".');
      }
    }
    for (final entry in <String, List<String>>{
      'shared': shared,
      ...scenes,
    }.entries) {
      for (final value in entry.value) {
        if (value.trim().isEmpty ||
            p.posix.isAbsolute(value) ||
            value.contains('\\') ||
            value.split('/').contains('..') ||
            p.posix.normalize(value) != value) {
          throw FormatException('Invalid asset path "$value".');
        }
        if (value == 'assets/packs' || value.startsWith('assets/packs/'))
          throw FormatException(
            'Generated pack files cannot be source assets: "$value".',
          );
        if (owners.containsKey(value))
          throw FormatException('Asset "$value" is declared more than once.');
        owners[value] = entry.key;
      }
    }
  }

  static final RegExp _validId = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._-]*$');
}

List<String> _stringList(Object? value, String label) {
  if (value is! List || value.any((item) => item is! String))
    throw FormatException('$label must be a list of paths.');
  return value.cast<String>();
}
