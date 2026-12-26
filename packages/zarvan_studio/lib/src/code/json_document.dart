import 'dart:convert';

/// The lexical roles used to display a JSON document while it is being edited.
enum JsonTokenKind { key, string, number, literal, punctuation, plain }

/// A token's UTF-16 offsets and location in the original document.
class JsonToken {
  const JsonToken(
    this.kind,
    this.start,
    this.end,
    this.line,
    this.column,
    this.depth,
  );

  final JsonTokenKind kind;
  final int start;
  final int end;
  final int line;
  final int column;

  /// Container depth for a property, with the root object's properties at zero.
  final int depth;
}

final _jsonTokens = RegExp(
  r'"(?:\\[^\r\n]|[^"\\\r\n])*"?|-?(?:0|[1-9]\d*)(?:\.\d+)?(?:[eE][+-]?\d+)?|true\b|false\b|null\b|[{}\[\],:]|\s+|.',
);

/// Scans even incomplete JSON, preserving every character and its location.
/// Syntax validation remains the responsibility of [jsonDecode].
Iterable<JsonToken> scanJsonTokens(String source) sync* {
  var line = 0;
  var column = 0;
  var depth = 0;
  for (final match in _jsonTokens.allMatches(source)) {
    final text = match.group(0)!;
    final first = text.codeUnitAt(0);
    var kind = JsonTokenKind.plain;
    if (first == 34) {
      var next = match.end;
      while (next < source.length && source.codeUnitAt(next) <= 32) {
        next++;
      }
      kind = next < source.length && source.codeUnitAt(next) == 58
          ? JsonTokenKind.key
          : JsonTokenKind.string;
    } else if (first == 45 || (first >= 48 && first <= 57)) {
      kind = JsonTokenKind.number;
    } else if (text == 'true' || text == 'false' || text == 'null') {
      kind = JsonTokenKind.literal;
    } else if ('{}[],:'.contains(text) && text.length == 1) {
      kind = JsonTokenKind.punctuation;
      if (text == '}' || text == ']') depth = depth > 0 ? depth - 1 : 0;
    }
    yield JsonToken(
      kind,
      match.start,
      match.end,
      line,
      column,
      depth > 0 ? depth - 1 : 0,
    );
    if (text == '{' || text == '[') depth++;
    for (final unit in text.codeUnits) {
      if (unit == 10) {
        line++;
        column = 0;
      } else {
        column++;
      }
    }
  }
}

/// One navigable JSON property, including properties in nested objects.
class JsonOutlineEntry {
  const JsonOutlineEntry(this.name, this.line, this.column, this.depth);
  final String name;
  final int line;
  final int column;
  final int depth;
}

/// Returns property locations from the current buffer, including partial JSON.
List<JsonOutlineEntry> jsonOutline(String source, {int limit = 2000}) {
  final entries = <JsonOutlineEntry>[];
  if (limit <= 0) return entries;
  for (final token in scanJsonTokens(source)) {
    if (token.kind != JsonTokenKind.key) continue;
    final raw = source.substring(token.start, token.end);
    String name = raw;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is String) name = decoded;
    } on FormatException {
      // Keep the partial key visible while the user is typing.
    }
    entries.add(JsonOutlineEntry(name, token.line, token.column, token.depth));
    if (entries.length >= limit) break;
  }
  return entries;
}

/// A JSON syntax error, with a zero-based UTF-16 location.
class JsonSyntaxIssue {
  const JsonSyntaxIssue(this.message, this.offset, this.line, this.column);
  final String message;
  final int offset;
  final int line;
  final int column;
}

/// Validates the current buffer using Dart's JSON decoder.
JsonSyntaxIssue? validateJson(String source) {
  try {
    jsonDecode(source);
    return null;
  } on FormatException catch (error) {
    final offset = (error.offset ?? 0).clamp(0, source.length);
    final before = source.substring(0, offset);
    final line = '\n'.allMatches(before).length;
    final column = offset - (before.lastIndexOf('\n') + 1);
    return JsonSyntaxIssue(error.message, offset, line, column);
  }
}

class _PointerFrame {
  _PointerFrame(this.pointer, this.isObject);
  final String pointer;
  final bool isObject;
  String? key;
  int index = 0;
}

typedef _PointerToken = ({JsonToken token, String pointer, bool valueStart});

Iterable<_PointerToken> _pointerTokens(String source) sync* {
  final stack = <_PointerFrame>[];
  var current = '';
  String escape(String value) =>
      value.replaceAll('~', '~0').replaceAll('/', '~1');
  String consumeValue() {
    if (stack.isEmpty) return '';
    final parent = stack.last;
    if (parent.isObject) {
      final key = parent.key!;
      parent.key = null;
      return '${parent.pointer}/${escape(key)}';
    }
    return '${parent.pointer}/${parent.index++}';
  }

  for (final token in scanJsonTokens(source)) {
    final text = source.substring(token.start, token.end);
    var valueStart = false;
    if (token.kind == JsonTokenKind.plain) {
      // Whitespace inherits the preceding pointer.
    } else if (token.kind == JsonTokenKind.key) {
      final parent = stack.last;
      parent.key = jsonDecode(text) as String;
      current = '${parent.pointer}/${escape(parent.key!)}';
    } else if (text == '{' || text == '[') {
      current = consumeValue();
      valueStart = true;
      stack.add(_PointerFrame(current, text == '{'));
    } else if (text == '}' || text == ']') {
      current = stack.removeLast().pointer;
    } else if (text == ',') {
      current = stack.last.pointer;
    } else if (text == ':') {
      // The key's pointer also identifies its value.
    } else {
      current = consumeValue();
      valueStart = true;
    }
    yield (token: token, pointer: current, valueStart: valueStart);
  }
}

/// Returns the RFC 6901 pointer at a UTF-16 cursor offset.
/// The root pointer is an empty string. Invalid JSON returns null.
String? jsonPointerAtOffset(String source, int offset) {
  if (validateJson(source) != null) return null;
  final cursor = offset.clamp(0, source.length);
  var current = '';
  for (final location in _pointerTokens(source)) {
    final token = location.token;
    current = location.pointer;
    if (cursor < token.end ||
        (cursor == token.end &&
            (token.kind == JsonTokenKind.key ||
                token.kind == JsonTokenKind.string ||
                token.kind == JsonTokenKind.number ||
                token.kind == JsonTokenKind.literal))) {
      return current;
    }
  }
  return current;
}

/// Finds the start of the value addressed by an RFC 6901 pointer.
/// Returns null for invalid JSON, malformed pointers, and missing values.
int? jsonOffsetForPointer(String source, String pointer) {
  if (pointer.isNotEmpty &&
      (!pointer.startsWith('/') || RegExp(r'~(?![01])').hasMatch(pointer))) {
    return null;
  }
  if (validateJson(source) != null) return null;
  for (final location in _pointerTokens(source)) {
    if (location.valueStart && location.pointer == pointer) {
      return location.token.start;
    }
  }
  return null;
}

/// One ancestor of a JSON Pointer, with its decoded property or index label.
class JsonPointerCrumb {
  const JsonPointerCrumb(this.label, this.pointer);
  final String label;
  final String pointer;
}

/// Returns root-to-leaf ancestors of a valid RFC 6901 pointer.
List<JsonPointerCrumb> jsonPointerCrumbs(String pointer) {
  if (pointer.isEmpty) return const [JsonPointerCrumb('', '')];
  if (!pointer.startsWith('/') || RegExp(r'~(?![01])').hasMatch(pointer)) {
    return const [];
  }
  final crumbs = <JsonPointerCrumb>[const JsonPointerCrumb('', '')];
  var path = '';
  for (final segment in pointer.substring(1).split('/')) {
    path = '$path/$segment';
    crumbs.add(
      JsonPointerCrumb(
        segment.replaceAll('~1', '/').replaceAll('~0', '~'),
        path,
      ),
    );
  }
  return crumbs;
}
