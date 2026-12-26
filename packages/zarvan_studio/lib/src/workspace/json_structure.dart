import 'dart:convert';

/// Escapes a key for use in a JSON Pointer.
String pointerSegment(String key) => key.replaceAll('~', '~0').replaceAll('/', '~1');

/// Reads a value at an RFC 6901 pointer. Invalid pointers throw.
dynamic jsonAt(dynamic root, String pointer) {
  if (pointer.isEmpty) return root;
  if (!pointer.startsWith('/')) throw const FormatException('Invalid JSON pointer');
  dynamic current = root;
  for (final raw in pointer.substring(1).split('/')) {
    if (RegExp(r'~(?![01])').hasMatch(raw)) throw const FormatException('Invalid escape');
    final key = raw.replaceAll('~1', '/').replaceAll('~0', '~');
    if (current is Map && current.containsKey(key)) {
      current = current[key];
    } else if (current is List && RegExp(r'^(0|[1-9][0-9]*)$').hasMatch(key)) {
      final index = int.parse(key);
      if (index >= current.length) throw const FormatException('Index out of range');
      current = current[index];
    } else {
      throw const FormatException('Path not found');
    }
  }
  return current;
}

/// Replaces a value in a decoded JSON tree, returning the possibly replaced root.
dynamic replaceJsonAt(dynamic root, String pointer, dynamic value) {
  if (pointer.isEmpty) return value;
  final split = pointer.lastIndexOf('/');
  if (split < 0) throw const FormatException('Invalid JSON pointer');
  jsonAt(root, pointer);
  final parent = jsonAt(root, pointer.substring(0, split));
  final key = pointer.substring(split + 1).replaceAll('~1', '/').replaceAll('~0', '~');
  if (parent is Map) {
    parent[key] = value;
  } else if (parent is List) {
    parent[int.parse(key)] = value;
  } else {
    throw const FormatException('Parent is not a container');
  }
  return root;
}

/// A validation finding for the supported JSON Schema keywords.
class JsonFieldIssue {
  const JsonFieldIssue(this.pointer, this.message);
  final String pointer;
  final String message;
}

/// Checks type, required properties, enum, numeric bounds and array items.
/// Other JSON Schema keywords are deliberately left to the game's validator.
List<JsonFieldIssue> validateStructure(dynamic value, Map<String, dynamic> schema) {
  final issues = <JsonFieldIssue>[];
  void visit(dynamic data, Map rule, String path) {
    final type = rule['type'];
    final matches = switch (type) {
      'object' => data is Map,
      'array' => data is List,
      'string' => data is String,
      'number' => data is num,
      'integer' => data is int,
      'boolean' => data is bool,
      'null' => data == null,
      _ => true,
    };
    if (!matches) {
      issues.add(JsonFieldIssue(path, 'Expected $type'));
      return;
    }
    final options = rule['enum'];
    if (options is List && !options.any((option) => jsonEncode(option) == jsonEncode(data))) {
      issues.add(JsonFieldIssue(path, 'Value is outside the allowed options'));
    }
    if (data is num) {
      if (rule['minimum'] is num && data < (rule['minimum'] as num)) issues.add(JsonFieldIssue(path, 'Below minimum'));
      if (rule['maximum'] is num && data > (rule['maximum'] as num)) issues.add(JsonFieldIssue(path, 'Above maximum'));
    }
    if (data is Map) {
      final required = rule['required'];
      if (required is List) {
        for (final key in required.whereType<String>()) {
          if (!data.containsKey(key)) issues.add(JsonFieldIssue('$path/${pointerSegment(key)}', 'Required property'));
        }
      }
      final properties = rule['properties'];
      if (properties is Map) {
        for (final key in data.keys.whereType<String>()) {
          final child = properties[key];
          if (child is Map) visit(data[key], child, '$path/${pointerSegment(key)}');
        }
      }
    }
    if (data is List && rule['items'] is Map) {
      for (var i = 0; i < data.length; i++) {
        visit(data[i], rule['items'] as Map, '$path/$i');
      }
    }
  }
  visit(value, schema, '');
  return issues;
}
