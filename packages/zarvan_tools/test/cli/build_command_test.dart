import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';

void main() {
  test(
    'streams JSONL events and persists the same run for automation',
    () async {
      final project = Directory.systemTemp.createTempSync('build_command_');
      addTearDown(() => project.deleteSync(recursive: true));
      final config = {
        'version': 1,
        'pipeline': {
          'maxParallel': 2,
          'steps': {
            'runtime_version': {
              'uses': 'command',
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['--version'],
              },
            },
          },
        },
      };
      File(
        '${project.path}/zarvan.build.yaml',
      ).writeAsStringSync(jsonEncode(config));
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());

      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run(['build', '--project-dir', project.path, '--json']),
        stdout: () => output,
      );

      expect(code, 0);
      final events = output.buffer
          .toString()
          .trim()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      expect(events.first['kind'], 'pipelineStarted');
      expect(events.last['kind'], 'pipelineSucceeded');
      expect(events.last['overallProgress'], 1);
      final persisted = File(
        '${project.path}/.zarvan/build/runs.jsonl',
      ).readAsLinesSync();
      expect(persisted.length, events.length);
    },
  );

  test(
    'uses a single updating progress line in an interactive terminal',
    () async {
      final project = Directory.systemTemp.createTempSync('build_tty_');
      addTearDown(() => project.deleteSync(recursive: true));
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'pipeline': {
            'steps': {
              'runtime_version': {
                'uses': 'command',
                'with': {
                  'command': Platform.resolvedExecutable,
                  'args': ['--version'],
                },
              },
            },
          },
        }),
      );
      final output = _CaptureStdout(terminal: true);
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());

      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run(['build', '--project-dir', project.path]),
        stdout: () => output,
      );

      expect(code, 0);
      expect(output.buffer.toString(), contains('\r\x1B[2K'));
      expect(output.buffer.toString(), contains('[100%] pipeline: complete'));
    },
  );
}

class _CaptureStdout implements Stdout {
  _CaptureStdout({this.terminal = false});

  final bool terminal;
  final buffer = StringBuffer();

  @override
  bool get hasTerminal => terminal;

  @override
  void write(Object? object) => buffer.write(object);

  @override
  void writeln([Object? object = '']) => buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
