import 'dart:async';
import 'dart:convert';

import 'package:zarvan_studio/src/lsp/lsp_client.dart';
import 'package:flutter_test/flutter_test.dart';

/// Frames a message the way the server does, for feeding the client a response.
List<int> _frame(Map<String, dynamic> message) {
  final body = utf8.encode(jsonEncode(message));
  return [...utf8.encode('Content-Length: ${body.length}\r\n\r\n'), ...body];
}

void main() {
  test(
    'a request is framed with Content-Length and completes from its response',
    () async {
      final sent = <int>[];
      final incoming = StreamController<List<int>>();
      final client = LspClient(input: incoming.stream, output: sent.addAll);

      final result = client.request('textDocument/completion', {'line': 1});
      final text = utf8.decode(sent);
      expect(text, startsWith('Content-Length: '));
      final body = text.substring(text.indexOf('\r\n\r\n') + 4);
      final request = jsonDecode(body) as Map<String, dynamic>;
      expect(request['method'], 'textDocument/completion');

      incoming.add(
        _frame({
          'jsonrpc': '2.0',
          'id': request['id'],
          'result': ['ok'],
        }),
      );
      expect(await result, ['ok']);
      await incoming.close();
    },
  );

  test(
    'a response split across chunks is reassembled before it is read',
    () async {
      final sent = <int>[];
      final incoming = StreamController<List<int>>();
      final client = LspClient(input: incoming.stream, output: sent.addAll);
      final result = client.request('m', {});
      final id = jsonDecode(utf8.decode(sent).split('\r\n\r\n').last)['id'];

      final bytes = _frame({'jsonrpc': '2.0', 'id': id, 'result': 42});
      incoming.add(bytes.sublist(0, 10));
      incoming.add(bytes.sublist(10));
      expect(await result, 42);
      await incoming.close();
    },
  );

  test('an error response becomes an error for the caller', () async {
    final sent = <int>[];
    final incoming = StreamController<List<int>>();
    final client = LspClient(input: incoming.stream, output: sent.addAll);
    final result = client.request('m', {});
    final id = jsonDecode(utf8.decode(sent).split('\r\n\r\n').last)['id'];
    incoming.add(
      _frame({
        'jsonrpc': '2.0',
        'id': id,
        'error': {'message': 'boom'},
      }),
    );
    await expectLater(result, throwsA(isA<StateError>()));
    await incoming.close();
  });

  test('disposing completes pending requests and rejects new ones', () async {
    final incoming = StreamController<List<int>>();
    final client = LspClient(input: incoming.stream, output: (_) {});
    final pending = client.request('initialize', {});
    final failure = expectLater(pending, throwsA(isA<StateError>()));
    await client.dispose();
    await failure;
    expect(client.isRunning, isFalse);
    await expectLater(client.request('other', {}), throwsA(isA<StateError>()));
    await incoming.close();
    await client.dispose();
  });

  test('server requests may reuse an outstanding client request ID', () async {
    final sent = <int>[];
    final incoming = StreamController<List<int>>();
    final client = LspClient(input: incoming.stream, output: sent.addAll);
    client.onRequest('workspace/test', (_) async => {'ok': true});
    final result = client.request('client/test', {});
    final id = jsonDecode(utf8.decode(sent).split('\r\n\r\n').last)['id'];
    incoming.add(
      _frame({'jsonrpc': '2.0', 'id': id, 'method': 'workspace/test'}),
    );
    await Future<void>.delayed(Duration.zero);
    final frames = utf8.decode(sent).split('Content-Length: ');
    expect(frames.length, 3);
    final reply = jsonDecode(frames.last.split('\r\n\r\n').last);
    expect(reply['result'], {'ok': true});
    incoming.add(_frame({'jsonrpc': '2.0', 'id': id, 'result': 'done'}));
    expect(await result, 'done');
    await client.dispose();
    await incoming.close();
  });

  test('matches multiple outstanding replies in reverse order', () async {
    final incoming = StreamController<List<int>>();
    final client = LspClient(input: incoming.stream, output: (_) {});
    final first = client.request('first', {});
    final second = client.request('second', {});
    final notice = client.notifications.first;
    final bytes = [
      ..._frame({'jsonrpc': '2.0', 'id': 2, 'result': 'سلام'}),
      ..._frame({'jsonrpc': '2.0', 'method': 'diagnostics'}),
      ..._frame({'jsonrpc': '2.0', 'id': 1, 'result': 'first'}),
    ];
    for (final byte in bytes) {
      incoming.add([byte]);
    }
    expect(await first, 'first');
    expect(await second, 'سلام');
    expect((await notice)['method'], 'diagnostics');
    await client.dispose();
    await incoming.close();
  });

  final malformed = <String, List<int>>{
    'missing length': ascii.encode('Content-Type: json\r\n\r\n{}'),
    'duplicate length': ascii.encode(
      'Content-Length: 2\r\nContent-Length: 2\r\n\r\n{}',
    ),
    'invalid length': ascii.encode('Content-Length: -1\r\n\r\n'),
    'oversized body': ascii.encode('Content-Length: 67108865\r\n\r\n'),
    'oversized header': List<int>.filled(8196, 65),
    'invalid JSON': ascii.encode('Content-Length: 1\r\n\r\n{'),
    'non-object JSON': ascii.encode('Content-Length: 2\r\n\r\n[]'),
    'invalid UTF-8': [...ascii.encode('Content-Length: 1\r\n\r\n'), 255],
  };
  for (final entry in malformed.entries) {
    test('rejects ${entry.key} and releases all pending requests', () async {
      final cancelled = Completer<void>();
      final incoming = StreamController<List<int>>(
        onCancel: () => cancelled.complete(),
      );
      final client = LspClient(input: incoming.stream, output: (_) {});
      final first = expectLater(client.request('a', {}), throwsStateError);
      final second = expectLater(client.request('b', {}), throwsStateError);
      final notificationsClosed = client.notifications.isEmpty;
      incoming.add(entry.value);
      await Future.wait([first, second]);
      await cancelled.future;
      expect(await notificationsClosed, isTrue);
      expect(client.isRunning, isFalse);
      await expectLater(client.request('c', {}), throwsStateError);
      await client.dispose();
      await incoming.close();
    });
  }

  test('input errors and EOF reject outstanding requests', () async {
    for (final disconnectWithError in [false, true]) {
      final incoming = StreamController<List<int>>();
      final client = LspClient(input: incoming.stream, output: (_) {});
      final pending = expectLater(client.request('m', {}), throwsStateError);
      if (disconnectWithError) {
        incoming.addError(StateError('pipe broken'));
      } else {
        await incoming.close();
      }
      await pending;
      expect(client.isRunning, isFalse);
      await client.dispose();
      if (disconnectWithError) await incoming.close();
    }
  });

  test('timed out requests do not consume later responses', () async {
    final incoming = StreamController<List<int>>();
    final client = LspClient(input: incoming.stream, output: (_) {});
    await expectLater(
      client.request('slow', {}, timeout: Duration.zero),
      throwsA(isA<TimeoutException>()),
    );
    final next = client.request('next', {});
    incoming.add([
      ..._frame({'jsonrpc': '2.0', 'id': 1, 'result': 'late'}),
      ..._frame({'jsonrpc': '2.0', 'id': 2, 'result': 'correct'}),
    ]);
    expect(await next, 'correct');
    expect(client.isRunning, isTrue);
    await client.dispose();
    await incoming.close();
  });

  test('a failed write rejects every request and closes the client', () async {
    final incoming = StreamController<List<int>>();
    var writes = 0;
    final client = LspClient(
      input: incoming.stream,
      output: (_) {
        if (++writes == 2) throw StateError('pipe closed');
      },
    );
    final first = expectLater(client.request('a', {}), throwsStateError);
    final second = expectLater(client.request('b', {}), throwsStateError);
    await Future.wait([first, second]);
    expect(client.isRunning, isFalse);
    await client.dispose();
    await incoming.close();
  });

  test('server handlers never write after disposal', () async {
    final incoming = StreamController<List<int>>();
    final started = Completer<void>();
    final handler = Completer<Map<String, dynamic>>();
    final writes = <List<int>>[];
    final client = LspClient(input: incoming.stream, output: writes.add);
    client.onRequest('workspace/test', (_) {
      started.complete();
      return handler.future;
    });
    incoming.add(
      _frame({'jsonrpc': '2.0', 'id': 7, 'method': 'workspace/test'}),
    );
    await started.future;
    await client.dispose();
    handler.complete({'ok': true});
    await Future<void>.delayed(Duration.zero);
    expect(writes, isEmpty);
    expect(incoming.hasListener, isFalse);
    await incoming.close();
  });

  test('a failed server reply does not escape as an uncaught error', () async {
    final incoming = StreamController<List<int>>();
    final client = LspClient(
      input: incoming.stream,
      output: (_) => throw StateError('pipe closed'),
    );
    final closed = client.notifications.isEmpty;
    incoming.add(
      _frame({'jsonrpc': '2.0', 'id': 7, 'method': 'unknown'}),
    );
    expect(await closed, isTrue);
    expect(client.isRunning, isFalse);
    await client.dispose();
    await incoming.close();
  });
}
