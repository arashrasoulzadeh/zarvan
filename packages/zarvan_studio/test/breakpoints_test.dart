import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/breakpoints.dart';
import 'package:zarvan_studio/src/debug/dap_codec.dart';
import 'package:zarvan_studio/src/debug/dap_session.dart';

void main() {
  test('toggles source breakpoints and rejects invalid lines', () {
    final store = BreakpointStore()..toggle('game.dart', 3);
    expect(store.forSource('game.dart').single.line, 3);
    store.toggle('game.dart', 3);
    expect(store.forSource('game.dart'), isEmpty);
    expect(() => store.toggle('game.dart', 0), throwsArgumentError);
  });

  test('sends source breakpoints and records adapter verification', () async {
    final input = StreamController<List<int>>();
    final sent = <int>[];
    final session = DapSession(input: input.stream, send: sent.addAll);
    final store = BreakpointStore()..toggle('game.dart', 4);
    final sync = store.synchronize(session, 'game.dart');
    final request = DapDecoder().add(sent).single;
    expect(request['command'], 'setBreakpoints');
    input.add(
      encodeDapMessage({
        'type': 'response',
        'request_seq': request['seq'],
        'success': true,
        'body': {
          'breakpoints': [
            {'verified': true},
          ],
        },
      }),
    );
    await sync;
    expect(store.forSource('game.dart').single.verified, isTrue);
    await session.close();
    await input.close();
  });

  test('ignores verification for a breakpoint removed during sync', () async {
    final input = StreamController<List<int>>();
    final sent = <int>[];
    final session = DapSession(input: input.stream, send: sent.addAll);
    final store = BreakpointStore()..toggle('game.dart', 4);
    final sync = store.synchronize(session, 'game.dart');
    final request = DapDecoder().add(sent).single;
    store.toggle('game.dart', 4);
    input.add(encodeDapMessage({
      'type': 'response',
      'request_seq': request['seq'],
      'success': true,
      'body': {'breakpoints': [{'verified': true}]},
    }));
    await sync;
    expect(store.forSource('game.dart'), isEmpty);
    await session.close();
    await input.close();
  });
}
