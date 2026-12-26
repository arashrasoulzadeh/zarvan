import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:zarvan_studio/src/project/project_screen.dart';
import 'package:zarvan_studio/src/project/studio_project.dart';
import 'package:zarvan_studio/src/project/studio_terminal.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'test_support/studio_ui_test_builder.dart';

class _FakeProcess implements Process {
  _FakeProcess(int code, {String out = '', String err = ''})
    : _exit = Completer<int>()..complete(code),
      stdout = Stream.value(out.codeUnits),
      stderr = Stream.value(err.codeUnits);

  _FakeProcess.withOutput(Stream<List<int>> output)
    : _exit = Completer<int>()..complete(0),
      stdout = output,
      stderr = const Stream.empty();

  final Completer<int> _exit;

  @override
  final Stream<List<int>> stdout;
  @override
  final Stream<List<int>> stderr;
  @override
  Future<int> get exitCode => _exit.future;
  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
  @override
  IOSink get stdin => throw UnimplementedError();
  @override
  int get pid => 1;
}

void main() {
  test('TerminalSession collects stdout and exit code', () async {
    String? ran;
    final session = TerminalSession(
      command: 'echo hi',
      workingDirectory: '/proj',
      start: (exe, args, {required workingDirectory}) async {
        ran = '$exe ${args.join(' ')}';
        return _FakeProcess(0, out: 'hi\n');
      },
    );
    await session.run();
    expect(ran, '/bin/sh -c echo hi');
    expect(session.exitCode, 0);
    expect(session.transcript, contains('\$ echo hi'));
    expect(session.transcript, contains('hi'));
    expect(session.transcript, contains('[exit 0]'));
    session.dispose();
  });

  test('decodes UTF-8 across chunks and bounds retained output', () async {
    final bytes = utf8.encode('سلام 🌟');
    final session = TerminalSession(
      command: 'test',
      workingDirectory: '/proj',
      start: (exe, args, {required workingDirectory}) async =>
          _FakeProcess.withOutput(
            Stream.fromIterable([
              bytes.sublist(0, 1),
              bytes.sublist(1, bytes.length - 1),
              bytes.sublist(bytes.length - 1),
              utf8.encode('x' * TerminalSession.maxTranscriptLength),
            ]),
          ),
    );
    await session.run();
    expect(session.transcript.length, TerminalSession.maxTranscriptLength);
    expect(session.transcript, endsWith('[exit 0]\n'));
    session.dispose();

    final unicode = TerminalSession(
      command: 'test',
      workingDirectory: '/proj',
      start: (exe, args, {required workingDirectory}) async =>
          _FakeProcess.withOutput(
            Stream.fromIterable([
              bytes.sublist(0, 1),
              bytes.sublist(1, bytes.length - 1),
              bytes.sublist(bytes.length - 1),
            ]),
          ),
    );
    await unicode.run();
    expect(unicode.transcript, contains('سلام 🌟'));
    unicode.dispose();
  });

  testWidgets('project terminal button opens the panel and runs a command', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final root = Directory.systemTemp.createTempSync('studio_term');
    addTearDown(() => root.deleteSync(recursive: true));
    File('${root.path}/pubspec.yaml').writeAsStringSync('name: g\n');
    Directory('${root.path}/assets/levels').createSync(recursive: true);

    var started = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: studioUiTestBuilder,
        home: ProjectScreen(
          project: StudioProject.open(root.path),
          useLanguageServer: false,
          terminalStarter: (exe, args, {required workingDirectory}) async {
            started++;
            expect(workingDirectory, root.path);
            return _FakeProcess(0, out: 'ok\n');
          },
        ),
      ),
    );

    expect(find.byKey(const Key('studio-terminal')), findsNothing);
    await tester.tap(find.byKey(const Key('project-tools')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const Key('project-terminal')));
    await tester.pump();
    expect(find.byKey(const Key('studio-terminal')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('terminal-input')), 'ls');
    await tester.tap(find.byKey(const Key('terminal-run')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 20));

    expect(started, 1);
    expect(find.textContaining('ok'), findsOneWidget);
  });
}
