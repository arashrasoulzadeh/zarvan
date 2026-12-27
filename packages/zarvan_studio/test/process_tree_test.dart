import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_studio/src/project/process_tree.dart';
import 'package:zarvan_studio/src/project/studio_terminal.dart';

void main() {
  test(
    'stopping an owned process also stops its children',
    () async {
      final dir = Directory.systemTemp.createTempSync('studio_process_tree');
      addTearDown(() => dir.deleteSync(recursive: true));
      final marker = File('${dir.path}/orphan');
      final process = await Process.start(
        '/bin/sh',
        ['-c', r'(sleep 2; echo orphan > "$MARKER") & echo ready; wait'],
        environment: {...Platform.environment, 'MARKER': marker.path},
      );
      final controlMarker = File('${dir.path}/control');
      final control = await Process.start(
        '/bin/sh',
        ['-c', r'(sleep 2; echo orphan > "$MARKER") & wait'],
        environment: {...Platform.environment, 'MARKER': controlMarker.path},
      );
      try {
        final ready = await process.stdout
            .transform(utf8.decoder)
            .transform(const LineSplitter())
            .first
            .timeout(const Duration(seconds: 5));
        expect(ready, 'ready');
        await terminateStudioProcess(process);
        await process.exitCode.timeout(const Duration(seconds: 5));
        await Future<void>.delayed(const Duration(milliseconds: 2200));
        expect(await control.exitCode.timeout(const Duration(seconds: 5)), 0);
        expect(controlMarker.existsSync(), isTrue);
        expect(marker.existsSync(), isFalse);
      } finally {
        process.kill();
        control.kill();
      }
    },
    skip: Platform.isWindows,
    timeout: const Timeout(Duration(seconds: 15)),
  );

  test('terminal cancellation also handles a pending process start', () async {
    final started = Completer<Process>();
    final session = TerminalSession(
      command: 'sleep 20',
      workingDirectory: Directory.current.path,
      start: (_, _, {required workingDirectory}) => started.future,
    );
    final run = session.run();
    session.kill();
    final process = await Process.start('/bin/sh', ['-c', 'sleep 20']);
    started.complete(process);
    try {
      await run.timeout(const Duration(seconds: 5));
      await process.exitCode.timeout(const Duration(seconds: 5));
      expect(session.isRunning, isFalse);
    } finally {
      process.kill();
      session.dispose();
    }
  }, skip: Platform.isWindows);
}
