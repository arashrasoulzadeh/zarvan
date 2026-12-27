import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'dap_session.dart';

/// A source breakpoint uses one-based line numbers as required by DAP.
class SourceBreakpoint {
  final String path;
  final int line;
  final bool verified;
  final String? message;
  final int? adapterId;

  const SourceBreakpoint(
    this.path,
    this.line, {
    this.verified = false,
    this.message,
    this.adapterId,
  });
}

/// Project-scoped source breakpoints, persisted independently of game files.
class BreakpointStore extends ChangeNotifier {
  final String? projectRoot;
  final _sources = <String, Map<int, SourceBreakpoint>>{};
  final _edits = StreamController<String>.broadcast();
  String? lastError;
  bool _disposed = false;
  Object? _debugOwner;

  BreakpointStore({this.projectRoot}) {
    _load();
  }

  File? get _file => projectRoot == null
      ? null
      : File(p.join(projectRoot!, '.studio', 'breakpoints.json'));

  /// Sources with requested breakpoints.
  Iterable<String> get sources => _sources.keys;

  /// User edits, excluding adapter verification notifications.
  Stream<String> get edits => _edits.stream;

  List<SourceBreakpoint> forSource(String path) =>
      List.unmodifiable(_sources[path]?.values ?? const <SourceBreakpoint>[]);

  void _load() {
    final file = _file;
    if (file == null || !file.existsSync()) return;
    try {
      final data = jsonDecode(file.readAsStringSync());
      if (data is! Map) return;
      for (final entry in data.entries) {
        if (entry.key is! String || entry.value is! List) continue;
        final relative = entry.key as String;
        if (p.isAbsolute(relative) || p.split(relative).contains('..')) {
          continue;
        }
        final path = p.normalize(p.join(projectRoot!, relative));
        for (final line in entry.value as List) {
          if (line is int && line > 0) {
            (_sources[path] ??= {})[line] = SourceBreakpoint(path, line);
          }
        }
      }
    } on Object catch (error) {
      lastError = 'Could not read breakpoints: $error';
    }
  }

  void _save() {
    final file = _file;
    if (file == null) return;
    try {
      file.parent.createSync(recursive: true);
      final data = {
        for (final entry in _sources.entries)
          p.relative(entry.key, from: projectRoot): entry.value.keys.toList()
            ..sort(),
      };
      final temporary = File('${file.path}.tmp');
      temporary.writeAsStringSync(jsonEncode(data), flush: true);
      temporary.renameSync(file.path);
      lastError = null;
    } on Object catch (error) {
      lastError = 'Could not save breakpoints: $error';
    }
  }

  void toggle(String path, int line) {
    if (line < 1) throw ArgumentError.value(line, 'line');
    final lines = _sources.putIfAbsent(path, () => {});
    if (lines.remove(line) == null) {
      lines[line] = SourceBreakpoint(path, line);
    }
    if (lines.isEmpty) _sources.remove(path);
    _save();
    _edits.add(path);
    notifyListeners();
  }

  /// Applies a later breakpoint event, including initially pending breakpoints.
  void applyEvent(Map<dynamic, dynamic> event) {
    final body = event['body'];
    final point = body is Map ? body['breakpoint'] : null;
    if (point is! Map || point['id'] is! int) return;
    for (final lines in _sources.values) {
      for (final entry in lines.entries.toList()) {
        final old = entry.value;
        if (old.adapterId == point['id']) {
          lines[entry.key] = SourceBreakpoint(
            old.path,
            old.line,
            adapterId: old.adapterId,
            verified: point['verified'] == true,
            message: point['message'] as String?,
          );
          notifyListeners();
          return;
        }
      }
    }
  }

  /// Only one adapter may own the project's breakpoint IDs at a time.
  bool claimSession(Object owner) {
    if (_disposed || (_debugOwner != null && !identical(_debugOwner, owner))) {
      return false;
    }
    _debugOwner = owner;
    return true;
  }

  /// Releases the project after the owning adapter has closed.
  void releaseSession(Object owner) {
    if (identical(_debugOwner, owner)) _debugOwner = null;
  }

  /// Clears adapter-specific state before starting another session.
  void resetVerification() {
    for (final lines in _sources.values) {
      for (final entry in lines.entries.toList()) {
        lines[entry.key] = SourceBreakpoint(entry.value.path, entry.key);
      }
    }
    if (!_disposed) notifyListeners();
  }

  /// Replaces all adapter breakpoints for this source, including an empty set.
  Future<void> synchronize(DapSession session, String path) async {
    final requested = forSource(path);
    final response = await session.request('setBreakpoints', {
      'source': {'path': path},
      'breakpoints': [
        for (final breakpoint in requested) {'line': breakpoint.line},
      ],
    });
    final body = response['body'];
    final results = body is Map ? body['breakpoints'] : null;
    if (results is! List) return;
    final current = _sources[path];
    if (current == null) return;
    for (var i = 0; i < requested.length && i < results.length; i++) {
      final result = results[i];
      final original = requested[i];
      if (result is Map && identical(current[original.line], original)) {
        current[original.line] = SourceBreakpoint(
          path,
          original.line,
          verified: result['verified'] == true,
          message: result['message'] as String?,
          adapterId: result['id'] as int?,
        );
      }
    }
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_edits.close());
    super.dispose();
  }
}
