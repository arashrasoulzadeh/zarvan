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
      throwsA(
        isA<TimeoutException>().having(
          (error) => error.message,
          'message',
          contains('threads'),
        ),
      ),
    );
    await session.close();
    await expectLater(session.request('threads', {}), throwsStateError);
    await input.close();
  });

  test('malformed adapter output closes the input and rejects all requests', () async {
    final cancelled = Completer<void>();
    final input = StreamController<List<int>>(
      onCancel: () => cancelled.complete(),
    );
    final session = DapSession(input: input.stream, send: (_) {});
    final first = expectLater(session.request('threads', {}), throwsFormatException);
    final second = expectLater(session.request('stackTrace', {}), throwsFormatException);
    final eventsClosed = session.events.isEmpty;
    input.add('Content-Length: nope\r\n\r\n'.codeUnits);
    await Future.wait([first, second]);
    await cancelled.future;
    expect(await eventsClosed, isTrue);
    await expectLater(session.request('threads', {}), throwsStateError);
    await session.close();
    await input.close();
  });

  test('a broken adapter output pipe rejects all outstanding requests', () async {
    final input = StreamController<List<int>>();
    var writes = 0;
    final session = DapSession(
      input: input.stream,
      send: (_) {
        if (++writes == 2) throw StateError('broken pipe');
      },
    );
    final first = expectLater(session.request('threads', {}), throwsStateError);
    final second = expectLater(session.request('stackTrace', {}), throwsStateError);
    await Future.wait([first, second]);
    expect(input.hasListener, isFalse);
    await session.close();
    await input.close();
  });

  test('late timed-out responses cannot satisfy a new debug request', () async {
    final input = StreamController<List<int>>();
    final session = DapSession(input: input.stream, send: (_) {});
    await expectLater(
      session.request('threads', {}, timeout: Duration.zero),
      throwsA(isA<TimeoutException>()),
    );
    final next = session.request('stackTrace', {});
    input.add([
      ...encodeDapMessage({
        'type': 'response',
        'request_seq': 1,
        'success': true,
        'body': 'late',
      }),
      ...encodeDapMessage({
        'type': 'response',
        'request_seq': 2,
        'success': true,
        'body': 'correct',
      }),
    ]);
    expect((await next)['body'], 'correct');
    await session.close();
    await input.close();
  });

  test('attach waits until an SDK reports its discovered threads', () async {
    final input = StreamController<List<int>>();
    var polls = 0;
    final session = DapSession(
      input: input.stream,
      send: (bytes) {
        final request = DapDecoder().add(bytes).single;
        expect(request['command'], 'threads');
        polls++;
        input.add(
          encodeDapMessage({
            'type': 'response',
            'request_seq': request['seq'],
            'success': true,
            'body': {
              'threads': [
                if (polls == 3) {'id': 42, 'name': 'main'},
              ],
            },
          }),
        );
      },
    );
    final threads = await session.waitForThreads(
      timeout: const Duration(seconds: 2),
      pollInterval: Duration.zero,
    );
    expect(threads, [
      {'id': 42, 'name': 'main'},
    ]);
    expect(polls, 3);
    await session.close();
    await input.close();
  });

  test('a VM without running threads does not block the editor forever', () async {
    final input = StreamController<List<int>>();
    final session = DapSession(
      input: input.stream,
      send: (bytes) {
        final request = DapDecoder().add(bytes).single;
        input.add(
          encodeDapMessage({
            'type': 'response',
            'request_seq': request['seq'],
            'success': true,
            'body': {'threads': []},
          }),
        );
      },
    );
    expect(
      await session.waitForThreads(
        timeout: const Duration(milliseconds: 500),
        pollInterval: const Duration(seconds: 1),
      ),
      isEmpty,
    );
    await session.close();
    await input.close();
  });
}
