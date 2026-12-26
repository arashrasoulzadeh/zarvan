// ignore_for_file: prefer_initializing_formals

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// A client for the Dart language server (`dart language-server`), the same server
/// other editors use. It gives real completions, including members and engine
/// classes, from the analyzer. If the server exits, in-flight requests complete
/// with an error instead of remaining pending forever.
///
/// Messages use the Language Server Protocol's framing: a `Content-Length` header,
/// a blank line, then a JSON body. Requests get their response by `id`.
class LspClient {
  final Stream<List<int>> _input;
  final void Function(List<int>) _output;
  final _pending = <int, Completer<Map<String, dynamic>>>{};
  final _requestHandlers =
      <String, Future<Map<String, dynamic>> Function(Map<String, dynamic>)>{};
  final _notifications = StreamController<Map<String, dynamic>>.broadcast();
  final _buffer = BytesBuilder(copy: false);
  int _nextId = 1;
  Process? _process;
  bool _disposed = false;
  bool _connectionEnded = false;

  bool get isRunning => !_disposed && !_connectionEnded;

  LspClient({
    required Stream<List<int>> input,
    required void Function(List<int>) output,
  }) : _input = input,
       _output = output {
    _input.listen(
      _onBytes,
      onError: (Object error) => _endConnection(error),
      onDone: () => _endConnection(
        StateError('The Dart language server closed its output.'),
      ),
      cancelOnError: true,
    );
  }

  /// Starts the language server for [projectRoot] and wraps its pipes.
  static Future<LspClient> start({
    String dart = 'dart',
    required String projectRoot,
  }) async {
    final process = await Process.start(dart, [
      'language-server',
      '--protocol=lsp',
    ], workingDirectory: projectRoot);
    process.stderr.listen((_) {});
    return LspClient(input: process.stdout, output: process.stdin.add)
      .._process = process;
  }

  /// Sends a request and completes with its `result`. An error response completes
  /// with a [StateError] carrying the server's message.
  Future<dynamic> request(String method, Map<String, dynamic> params) {
    if (_disposed || _connectionEnded) {
      return Future.error(
        StateError('The Dart language server is not running.'),
      );
    }
    final id = _nextId++;
    final completer = Completer<Map<String, dynamic>>();
    _pending[id] = completer;
    try {
      _send({'jsonrpc': '2.0', 'id': id, 'method': method, 'params': params});
    } on Object catch (error) {
      _pending.remove(id);
      completer.complete({
        'error': {'message': '$error'},
      });
    }
    return completer.future.then((message) {
      final error = message['error'];
      if (error != null) {
        throw StateError('${(error as Map)['message']}');
      }
      return message['result'];
    });
  }

  /// Messages the server sends without being asked, such as diagnostics.
  Stream<Map<String, dynamic>> get notifications => _notifications.stream;

  /// Sends a notification, which expects no response.
  void notify(String method, Map<String, dynamic> params) {
    if (_disposed || _connectionEnded) return;
    try {
      _send({'jsonrpc': '2.0', 'method': method, 'params': params});
    } on Object catch (error) {
      _endConnection(error);
    }
  }

  /// Handles a request the server sends to the client, such as
  /// `workspace/applyEdit` (the server asking the client to write an edit). The
  /// handler's return value is sent back as the response's `result`.
  void onRequest(
    String method,
    Future<Map<String, dynamic>> Function(Map<String, dynamic> params) handler,
  ) {
    _requestHandlers[method] = handler;
  }

  void _send(Map<String, dynamic> message) {
    final body = utf8.encode(jsonEncode(message));
    _output([
      ...ascii.encode('Content-Length: ${body.length}\r\n\r\n'),
      ...body,
    ]);
  }

  void _onBytes(List<int> chunk) {
    if (_disposed || _connectionEnded) return;
    _buffer.add(chunk);
    while (true) {
      final bytes = _buffer.toBytes();
      final headerEnd = _indexOfHeaderEnd(bytes);
      if (headerEnd < 0) return;
      final header = ascii.decode(bytes.sublist(0, headerEnd));
      final match = RegExp(
        r'Content-Length: (\d+)',
        caseSensitive: false,
      ).firstMatch(header);
      if (match == null) return;
      final length = int.parse(match.group(1)!);
      final bodyStart = headerEnd + 4;
      if (bytes.length < bodyStart + length) return;
      final body = bytes.sublist(bodyStart, bodyStart + length);
      _buffer.clear();
      _buffer.add(bytes.sublist(bodyStart + length));
      _dispatch(jsonDecode(utf8.decode(body)) as Map<String, dynamic>);
    }
  }

  void _dispatch(Map<String, dynamic> message) {
    if (_disposed || _connectionEnded) return;
    final id = message['id'];
    final method = message['method'];
    if (id != null && method is String) {
      // Request IDs belong to each sender independently and may overlap.
      _handleServerRequest(
        id,
        method,
        (message['params'] as Map?)?.cast<String, dynamic>() ?? const {},
      );
    } else if (id is int && _pending.containsKey(id)) {
      _pending.remove(id)!.complete(message);
    } else if (method is String && !_notifications.isClosed) {
      _notifications.add(message);
    }
  }

  void _endConnection(Object error) {
    if (_disposed || _connectionEnded) return;
    _connectionEnded = true;
    final message = '$error';
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete({
          'error': {'message': message},
        });
      }
    }
    _pending.clear();
    unawaited(_notifications.close());
  }

  Future<void> _handleServerRequest(
    Object id,
    String method,
    Map<String, dynamic> params,
  ) async {
    final handler = _requestHandlers[method];
    if (handler == null) {
      _send({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32601, 'message': 'Method not found: $method'},
      });
      return;
    }
    try {
      final result = await handler(params);
      _send({'jsonrpc': '2.0', 'id': id, 'result': result});
    } on Object catch (e) {
      _send({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'code': -32603, 'message': '$e'},
      });
    }
  }

  static int _indexOfHeaderEnd(Uint8List bytes) {
    for (var i = 0; i + 3 < bytes.length; i++) {
      if (bytes[i] == 13 &&
          bytes[i + 1] == 10 &&
          bytes[i + 2] == 13 &&
          bytes[i + 3] == 10) {
        return i;
      }
    }
    return -1;
  }

  /// Stops accepting requests, completes any outstanding ones, and closes
  /// notification listeners. The session sends the server's exit notification.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final completer in _pending.values) {
      if (!completer.isCompleted) {
        completer.complete({
          'error': {'message': 'The Dart language server was closed.'},
        });
      }
    }
    _pending.clear();
    _process?.kill();
    _process = null;
    await _notifications.close();
  }
}
