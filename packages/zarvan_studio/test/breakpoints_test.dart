import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:zarvan_studio/src/debug/breakpoints.dart';
import 'package:zarvan_studio/src/debug/dap_codec.dart';
import 'package:zarvan_studio/src/debug/dap_session.dart';

void main() {
  test('only one debugger owns a project at a time', () {
    final store = BreakpointStore();
    final first = Object();
    final second = Object();
    expect(store.claimSession(first), isTrue);
    expect(store.claimSession(second), isFalse);
    store.releaseSession(second);
    expect(store.claimSession(second), isFalse);
    store.releaseSession(first);
    expect(store.claimSession(second), isTrue);
    store.dispose();
    expect(store.claimSession(first), isFalse);
  });

  test('breakpoints persist per project and reject unsafe stored paths', () {
    final root = Directory.systemTemp.createTempSync('breakpoints');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File(p.join(root.path, '.studio', 'breakpoints.json'))
      ..createSync(recursive: true)
      ..writeAsStringSync('{"lib/main.dart":[2,0,4],"../outside.dart":[1]}');
    final path = p.join(root.path, 'lib', 'main.dart');
    final store = BreakpointStore(projectRoot: root.path);
    expect(store.sources, [path]);
    expect(store.forSource(path).map((point) => point.line), [2, 4]);
    store.toggle(path, 2);
    store.toggle(path, 7);
    store.dispose();
    final restored = BreakpointStore(projectRoot: root.path);
    expect(restored.forSource(path).map((point) => point.line), [4, 7]);
    expect(file.readAsStringSync(), isNot(contains('outside')));
    restored.dispose();
  });

  test('synchronizes removals and applies later verification events', () async {
    final input = StreamController<List<int>>();
    final sent = <int>[];
    final session = DapSession(input: input.stream, send: sent.addAll);
    final store = BreakpointStore();
    const path = '/game/main.dart';
    store.toggle(path, 3);
    final sync = store.synchronize(session, path);
    final request = DapDecoder().add(sent).single;
    input.add(
      encodeDapMessage({
        'type': 'response',
        'request_seq': request['seq'],
        'success': true,
        'body': {
          'breakpoints': [
            {'id': 42, 'verified': false},
          ],
        },
      }),
    );
    await sync;
    store.applyEvent({
      'body': {
        'breakpoint': {'id': 42, 'verified': true},
      },
    });
    expect(store.forSource(path).single.verified, isTrue);
    store.toggle(path, 3);
    sent.clear();
    final clear = store.synchronize(session, path);
    final clearRequest = DapDecoder().add(sent).single;
    expect(clearRequest['arguments']['breakpoints'], isEmpty);
    input.add(
      encodeDapMessage({
        'type': 'response',
        'request_seq': clearRequest['seq'],
        'success': true,
      }),
    );
    await clear;
    store.dispose();
    await session.close();
    await input.close();
  });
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
    expect(store.forSource('game.dart'), isEmpty);
    await session.close();
    await input.close();
  });
}
