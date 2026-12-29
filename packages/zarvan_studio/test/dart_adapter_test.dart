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
      final temp = Directory.systemTemp.createTempSync('studio_attach');
      // macOS may expose the temporary directory through a symlink.
      final dir = Directory(temp.resolveSymbolicLinksSync());
      final ready = File('${dir.path}/ready');
      final gate = File('${dir.path}/go');
      final finish = File('${dir.path}/finish');
      final completed = File('${dir.path}/completed');
      final info = File('${dir.path}/vm-service.json');
      final source = """
import 'dart:io';
void checkpoint() {
  final number = 42;
  print(number);
}
Future<void> main() async {
  File(${jsonEncode(ready.path)}).createSync();
  while (!File(${jsonEncode(gate.path)}).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  checkpoint();
  while (!File(${jsonEncode(finish.path)}).existsSync()) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  File(${jsonEncode(completed.path)}).createSync();
}
""";
      final program = File('${dir.path}/main.dart')
        ..writeAsStringSync(source);
      final line =
          source.split('\n').indexWhere((line) => line.contains('print(number)')) +
          1;
      final target = await Process.start(
        dart!,
        [
          'run',
          '--enable-vm-service=0',
          '--no-serve-devtools',
          '--write-service-info=${info.path}',
          program.path,
        ],
        workingDirectory: dir.path,
      );
      final output = StringBuffer();
      final stdout = target.stdout.transform(utf8.decoder).listen(output.write);
      final stderr = target.stderr.transform(utf8.decoder).listen(output.write);
      int? exitCode;
      unawaited(target.exitCode.then<void>((code) {
        exitCode = code;
      }));
      DartDebugAdapter? adapter;
      StreamSubscription<Map<String, dynamic>>? events;
      try {
        // A service URI alone does not mean the user's isolate is running.
        // Wait for both the machine-readable URI and the program's ready
        // signal before configuring the already-live debugger target.
        final startup = Stopwatch()..start();
        Uri? address;
        while (address == null || !ready.existsSync()) {
          if (exitCode != null) {
            fail('Dart target exited during startup ($exitCode): $output');
          }
          if (startup.elapsed > const Duration(seconds: 30)) {
            fail(
              'Dart target did not publish its service and ready signal: $output',
            );
          }
          if (info.existsSync()) {
            try {
              final data = jsonDecode(info.readAsStringSync()) as Map;
              address = Uri.tryParse(data['uri'] as String? ?? '');
              if (address?.hasScheme != true) address = null;
            } on FormatException {
              // The service may still be writing the JSON file.
            }
          }
          if (address == null || !ready.existsSync()) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
        }
        adapter = await DartDebugAdapter.start(
          dartExecutable: dart,
          workingDirectory: dir.path,
          onDiagnostic: output.write,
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
        await session.request('initialize', {
          'adapterID': 'dart',
          'linesStartAt1': true,
          'columnsStartAt1': true,
        });
        final breakpointArgs = {
          'source': {'path': program.path},
          'breakpoints': [
            {'line': line},
          ],
        };
        final attach = adapter.attach(address);
        final configured = initialized.future
            .timeout(
              const Duration(seconds: 15),
              onTimeout: () => throw TimeoutException('DAP initialized event'),
            )
            .then((_) async {
              await session.request('setBreakpoints', breakpointArgs);
              return session.request('configurationDone', {});
            });
        // Attach can respond only after configurationDone. Observe failures
        // from both operations immediately rather than waiting on an event
        // while a failed attach request goes unhandled.
        await Future.wait([attach, configured]);
        final threads = await session.waitForThreads(
          timeout: const Duration(seconds: 30),
        );
        expect(threads, isNotEmpty, reason: 'Adapter output: $output');

        // Configure the breakpoint once the running isolate is attached, then
        // let the target execute. This avoids an SDK-dependent race between
        // setting a pending breakpoint and initial isolate registration.
        final breakpoints = await session.request(
          'setBreakpoints',
          breakpointArgs,
        );
        expect(breakpoints['body']['breakpoints'], hasLength(1));
        gate.createSync();
        final thread = await stopped.future.timeout(
          const Duration(seconds: 30),
          onTimeout: () =>
              throw TimeoutException('DAP breakpoint event: $output'),
        );
        final stack = await session.request('stackTrace', {'threadId': thread});
        expect(stack['body']['stackFrames'].first['line'], line);
        await session.request('continue', {'threadId': thread});
        await adapter.close(terminateDebuggee: false);

        // Prove the program actually executes after disconnect (not merely
        // that the OS process survives for an arbitrary number of milliseconds).
        finish.createSync();
        expect(
          await target.exitCode.timeout(const Duration(seconds: 20)),
          0,
          reason: '$output',
        );
        expect(completed.existsSync(), isTrue);
      } finally {
        await events?.cancel();
        await adapter?.close();
        if (exitCode == null) target.kill();
        await target.exitCode.timeout(const Duration(seconds: 5));
        await stdout.cancel();
        await stderr.cancel();
        temp.deleteSync(recursive: true);
      }
    },
    skip: dart == null ? 'Dart SDK executable unavailable' : false,
    timeout: const Timeout(Duration(minutes: 2)),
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
