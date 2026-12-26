import 'dap_session.dart';

/// A source breakpoint uses one-based line numbers as required by DAP.
class SourceBreakpoint {
  final String path;
  final int line;
  final bool verified;
  final String? message;

  const SourceBreakpoint(
    this.path,
    this.line, {
    this.verified = false,
    this.message,
  });
}

/// Keeps requested breakpoints per source and synchronizes them with an adapter.
class BreakpointStore {
  final _sources = <String, Map<int, SourceBreakpoint>>{};

  List<SourceBreakpoint> forSource(String path) =>
      List.unmodifiable(_sources[path]?.values ?? const <SourceBreakpoint>[]);

  void toggle(String path, int line) {
    if (line < 1) throw ArgumentError.value(line, 'line');
    final lines = _sources.putIfAbsent(path, () => {});
    if (lines.remove(line) == null) {
      lines[line] = SourceBreakpoint(path, line);
    }
    if (lines.isEmpty) _sources.remove(path);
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
      // Ignore a response if the user changed this breakpoint while waiting.
      if (result is Map && identical(current[original.line], original)) {
        current[original.line] = SourceBreakpoint(
          path,
          original.line,
          verified: result['verified'] == true,
          message: result['message'] as String?,
        );
      }
    }
  }
}
