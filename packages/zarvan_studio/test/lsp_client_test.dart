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
}
