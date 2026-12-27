import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/debug/dart_adapter.dart';
import 'package:zarvan_studio/src/lsp/sdk_locator.dart';

void main() {
  final dart = findDartBinary();
  test(
    'real SDK launches, stops at a breakpoint, inspects and continues',
    () async {
      final dir = Directory.systemTemp.createTempSync('studio_dap');
      addTearDown(() => dir.deleteSync(recursive: true));
      final program = File('${dir.path}/main.dart')
        ..writeAsStringSync(
          'void main() {\n  var number = 42;\n  print(number);\n}\n',
        );
      final adapter = await DartDebugAdapter.start(
        dartExecutable: dart!,
        workingDirectory: dir.path,
      );
      final session = adapter.session;
      final initialized = Completer<void>();
      final stopped = Completer<int>();
      final terminated = Completer<void>();
      final events = session.events.listen((event) {
        if (event['event'] == 'initialized' && !initialized.isCompleted) {
          initialized.complete();
        }
        final body = event['body'];
        if (event['event'] == 'stopped' &&
            body is Map &&
            body['reason'] == 'breakpoint' &&
            !stopped.isCompleted) {
          stopped.complete(body['threadId'] as int);
        }
        if (event['event'] == 'terminated' && !terminated.isCompleted) {
          terminated.complete();
        }
      });
      try {
        await session.request('initialize', {
          'adapterID': 'dart',
          'linesStartAt1': true,
          'columnsStartAt1': true,
        });
        final launch = adapter.launch(program.path, cwd: dir.path);
        await initialized.future.timeout(const Duration(seconds: 15));
        await session.request('setBreakpoints', {
          'source': {'path': program.path},
          'breakpoints': [
            {'line': 3},
          ],
        });
        await session.request('configurationDone', {});
        await launch;
        final thread = await stopped.future.timeout(
          const Duration(seconds: 20),
        );
        final stack = await session.request('stackTrace', {'threadId': thread});
        final frame = stack['body']['stackFrames'].first as Map;
        expect(frame['line'], 3);
        final scopes = await session.request('scopes', {
          'frameId': frame['id'],
        });
        final scope = scopes['body']['scopes'].first as Map;
        final variables = await session.request('variables', {
          'variablesReference': scope['variablesReference'],
        });
        expect(
          variables['body']['variables'].any(
            (v) => v['name'] == 'number' && v['value'] == '42',
          ),
          isTrue,
        );
        await session.request('continue', {'threadId': thread});
        await terminated.future.timeout(const Duration(seconds: 15));
      } finally {
        await events.cancel();
        await adapter.close(terminateDebuggee: true);
      }
    },
    skip: dart == null ? 'Dart SDK executable unavailable' : false,
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test(
    'real SDK attaches to a running VM and leaves it running on disconnect',
    () async {
      final dir = Directory.systemTemp.createTempSync('studio_attach');
      final gate = File('${dir.path}/go');
      final program = File('${dir.path}/main.dart')
        ..writeAsStringSync("""
import 'dart:io';
Future<void> main() async {
  while (!File(${jsonEncode(gate.path)}).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  var number = 42;
  print(number);
  await Future<void>.delayed(const Duration(seconds: 30));
}
""");
      final target = await Process.start(dart!, [
        '--enable-vm-service=0',
        program.path,
      ]);
      final uri = Completer<Uri>();
      void readLine(String line) {
        final match = RegExp(r'https?://\S+').firstMatch(line);
        if (match != null && !uri.isCompleted) {
          uri.complete(Uri.parse(match.group(0)!));
        }
      }

      final stdout = target.stdout
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(readLine);
      final stderr = target.stderr
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .listen(readLine);
      DartDebugAdapter? adapter;
      StreamSubscription<Map<String, dynamic>>? events;
      try {
        final address = await uri.future.timeout(const Duration(seconds: 15));
        adapter = await DartDebugAdapter.start(
          dartExecutable: dart,
          workingDirectory: dir.path,
        );
        final session = adapter.session;
        final initialized = Completer<void>();
        final stopped = Completer<int>();
        events = session.events.listen((event) {
          if (event['event'] == 'initialized' && !initialized.isCompleted) {
            initialized.complete();
          }
          final body = event['body'];
          if (event['event'] == 'stopped' &&
              body is Map &&
              body['reason'] == 'breakpoint' &&
              !stopped.isCompleted) {
            stopped.complete(body['threadId'] as int);
          }
        });
        await session.request('initialize', {'adapterID': 'dart'});
        final attach = adapter.attach(address);
        await initialized.future.timeout(const Duration(seconds: 15));
        await session.request('setBreakpoints', {
          'source': {'path': program.path},
          'breakpoints': [
            {'line': 7},
          ],
        });
        await session.request('configurationDone', {});
        await attach;
        gate.createSync();
        final thread = await stopped.future.timeout(
          const Duration(seconds: 15),
        );
        await session.request('continue', {'threadId': thread});
        await adapter.close(terminateDebuggee: false);
        await expectLater(
          target.exitCode.timeout(const Duration(milliseconds: 150)),
          throwsA(isA<TimeoutException>()),
        );
      } finally {
        await events?.cancel();
        await adapter?.close();
        target.kill();
        await target.exitCode.timeout(const Duration(seconds: 5));
        await stdout.cancel();
        await stderr.cancel();
        dir.deleteSync(recursive: true);
      }
    },
    skip: dart == null ? 'Dart SDK executable unavailable' : false,
    timeout: const Timeout(Duration(seconds: 60)),
  );

  test('reports an unavailable Dart executable', () async {
    await expectLater(
      DartDebugAdapter.start(
        dartExecutable: 'zarvan-nonexistent-dart-executable',
        workingDirectory: '.',
      ),
      throwsA(isA<Exception>()),
    );
  });
}
