import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';
import 'package:zarvan_tools/src/cli/flutter_build_command.dart';

void main() {
  test(
    'build flutter target resolves dependencies and forwards options',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('build_flutter_');
      addTearDown(() => project.deleteSync(recursive: true));
      final executable = File('${project.path}/flutter');
      final calls = File('${project.path}/calls.txt');
      executable.writeAsStringSync(
        '#!/bin/sh\nprintf "%s\\n" "\$*" >> '
        '${_shellQuote(calls.path)}\necho "ran \$*"\n',
      );
      Process.runSync('chmod', ['+x', executable.path]);
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'pipeline': {
            'steps': {
              'prepare': {
                'uses': 'command',
                'with': {
                  'command': executable.path,
                  'args': ['prepare'],
                },
              },
            },
          },
        }),
      );
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(FlutterBuildCommand(flutterExecutable: executable.path));
      final output = _CaptureStdout();

      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build-flutter',
          'web',
          '--project-dir',
          project.path,
          '--release',
          '--base-href=/showcase/',
        ]),
        stdout: () => output,
      );

      expect(code, 0);
      expect(calls.readAsLinesSync(), [
        'pub get',
        'prepare',
        'build web --release --base-href /showcase/',
      ]);
      expect(output.buffer.toString(), contains('[out] ran build web'));
    },
  );

  test(
    'build-install compiles before installing the selected device',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('build_install_');
      addTearDown(() => project.deleteSync(recursive: true));
      final executable = File('${project.path}/flutter');
      final calls = File('${project.path}/calls.txt');
      executable.writeAsStringSync(
        '#!/bin/sh\nprintf "%s\\n" "\$*" >> '
        '${_shellQuote(calls.path)}\necho "ran \$*"\n',
      );
      Process.runSync('chmod', ['+x', executable.path]);
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(
          FlutterBuildCommand(
            installAfterBuild: true,
            flutterExecutable: executable.path,
          ),
        );

      final code = await runner.run([
        'build-install',
        'apk',
        '--project-dir',
        project.path,
        '--no-pub',
        '--device-id=emulator-5554',
      ]);

      expect(code, 0);
      expect(calls.readAsLinesSync(), [
        'build apk --no-pub',
        'install --device-id emulator-5554',
      ]);
    },
  );

  test(
    'refreshes stale package metadata even when no-pub is requested',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('build_stale_graph_');
      addTearDown(() => project.deleteSync(recursive: true));
      final executable = File('${project.path}/flutter');
      final calls = File('${project.path}/calls.txt');
      executable.writeAsStringSync(
        '#!/bin/sh\nprintf "%s\\n" "\$*" >> '
        '${_shellQuote(calls.path)}\necho "ran \$*"\n',
      );
      Process.runSync('chmod', ['+x', executable.path]);
      File('${project.path}/pubspec.yaml').writeAsStringSync('''
name: stale_game
dependencies:
  zarvan_rendering:
    git:
      url: https://example.invalid/zarvan.git
''');
      Directory('${project.path}/.dart_tool').createSync();
      File('${project.path}/.dart_tool/package_graph.json').writeAsStringSync(
        jsonEncode({
          'packages': [
            {'name': 'stale_game', 'dependencies': <String>[]},
          ],
        }),
      );
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(FlutterBuildCommand(flutterExecutable: executable.path));

      final code = await runner.run([
        'build-flutter',
        'apk',
        '--project-dir',
        project.path,
        '--no-pub',
      ]);

      expect(code, 0);
      expect(calls.readAsLinesSync(), ['pub get', 'build apk --no-pub']);
    },
  );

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

String _shellQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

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
