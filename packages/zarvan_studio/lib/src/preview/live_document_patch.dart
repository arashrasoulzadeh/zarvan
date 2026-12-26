import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart';

/// Builds a runtime patch for field-only edits to uniquely named entities.
/// Structural edits and variable-program changes require a preview restart.
Map<String, dynamic>? liveDocumentPatch(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
  Map<String, EntityId> named,
) {
  bool same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);
  if (!same(before['variableProgram'], after['variableProgram'])) {
    return null;
  }
  final oldEntities = before['entities'];
  final newEntities = after['entities'];
  if (oldEntities is! List ||
      newEntities is! List ||
      oldEntities.length != newEntities.length) {
    return null;
  }
  final counts = <String, int>{};
  for (final entity in oldEntities) {
    if (entity is Map && entity['name'] is String) {
      final name = entity['name'] as String;
      counts[name] = (counts[name] ?? 0) + 1;
    }
  }
  final patches = <Map<String, dynamic>>[];
  for (var i = 0; i < oldEntities.length; i++) {
    final old = oldEntities[i];
    final next = newEntities[i];
    if (same(old, next)) {
      continue;
    }
    if (old is! Map ||
        next is! Map ||
        old['name'] != next['name'] ||
        !same(old['variableBinding'], next['variableBinding'])) {
      return null;
    }
    final name = old['name'];
    if (name is! String || counts[name] != 1 || !named.containsKey(name)) {
      return null;
    }
    final a = old['components'];
    final b = next['components'];
    if (a is! Map ||
        b is! Map ||
        a.length != b.length ||
        !a.keys.every(b.containsKey)) {
      return null;
    }
    final components = <String, dynamic>{};
    for (final key in b.keys) {
      if (key is! String || b[key] is! Map) {
        return null;
      }
      if (!same(a[key], b[key])) {
        components[key] = b[key];
      }
    }
    if (components.isNotEmpty) {
      patches.add({'id': named[name], 'components': components});
    }
  }
  return {'entities': patches};
}
