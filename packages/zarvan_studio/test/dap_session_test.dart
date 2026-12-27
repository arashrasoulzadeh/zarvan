import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/dap_codec.dart';
import 'package:zarvan_studio/src/debug/dap_session.dart';

void main() {
  test('matches responses and emits events', () async {
    final input = StreamController<List<int>>();
    final sent = <int>[];
    final session = DapSession(input: input.stream, send: sent.addAll);
    final response = session.request('threads', {});
    final request = DapDecoder().add(sent).single;
    final event = session.events.first;
    input.add(encodeDapMessage({'type': 'event', 'event': 'initialized'}));
    input.add(
      encodeDapMessage({
        'type': 'response',
        'request_seq': request['seq'],
        'success': true,
        'body': {'threads': []},
      }),
    );
    expect((await event)['event'], 'initialized');
    expect((await response)['success'], true);
    await session.close();
    await input.close();
  });

  test('disconnect rejects pending requests', () async {
    final input = StreamController<List<int>>();
    final session = DapSession(input: input.stream, send: (_) {});
    final response = session.request('threads', {});
    final assertion = expectLater(response, throwsStateError);
    await input.close();
    await assertion;
    await session.close();
  });

  test('stream errors reject pending requests and cancel input', () async {
    final cancelled = Completer<void>();
    final input = StreamController<List<int>>(
      onCancel: () => cancelled.complete(),
    );
    final session = DapSession(input: input.stream, send: (_) {});
    final response = session.request('threads', {});
    final assertion = expectLater(response, throwsStateError);
    input.addError(StateError('Adapter failed'));
    await assertion;
    await cancelled.future;
    await expectLater(session.request('threads', {}), throwsStateError);
    await session.close();
    await input.close();
  });

  test('failed responses surface adapter errors', () async {
    final input = StreamController<List<int>>();
    final sent = <int>[];
    final session = DapSession(input: input.stream, send: sent.addAll);
    final response = session.request('unknown', {});
    final assertion = expectLater(response, throwsStateError);
    final request = DapDecoder().add(sent).single;
    input.add(
      encodeDapMessage({
        'type': 'response',
        'request_seq': request['seq'],
        'success': false,
        'message': 'Unsupported command',
      }),
    );
    await assertion;
    await session.close();
    await input.close();
  });

  test('requests time out and closed sessions reject new requests', () async {
    final input = StreamController<List<int>>();
    final session = DapSession(input: input.stream, send: (_) {});
    await expectLater(
      session.request('threads', {}, timeout: Duration.zero),
      throwsA(isA<TimeoutException>()),
    );
    await session.close();
    await expectLater(session.request('threads', {}), throwsStateError);
    await input.close();
  });
}
