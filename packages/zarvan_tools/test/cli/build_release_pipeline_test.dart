import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/src/cli/build_release_command.dart';

void main() {
  test(
    'release streams Flutter and project steps in one persisted run',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('release_trace_');
      addTearDown(() => project.deleteSync(recursive: true));
      File(
        '${project.path}/pubspec.yaml',
      ).writeAsStringSync('name: game\nversion: 1.2.3+4\n');
      final flutter = File('${project.path}/flutter')
        ..writeAsStringSync(
          '#!/bin/sh\necho "flutter \$*"\necho diagnostic >&2\n',
        );
      Process.runSync('chmod', ['+x', flutter.path]);
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'pipeline': {
            'steps': {
              'prepare': {
                'uses': 'command',
                'with': {
                  'command': 'echo',
                  'args': ['prepare'],
                },
              },
            },
          },
        }),
      );
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildReleaseCommand(flutterExecutable: flutter.path));
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build-release',
          '--project-dir',
          project.path,
          '--json',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      final events = output.buffer
          .toString()
          .trim()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      expect(events.map((event) => event['runId']).toSet(), hasLength(1));
      final started = events
          .where((event) => event['kind'] == 'stepStarted')
          .map((event) => event['stepId'])
          .toList();
      expect(started, [
        'zarvan_release_preflight',
        'zarvan_release_dependencies',
        'zarvan_release_assets',
        'prepare',
        'zarvan_release_android',
      ]);
      expect(
        events.any(
          (event) =>
              event['kind'] == 'stepLog' &&
              event['stepId'] == 'zarvan_release_android' &&
              event['message'] == 'diagnostic' &&
              event['stream'] == 'stderr',
        ),
        isTrue,
      );
      expect(
        events.any(
          (event) =>
              event['message'] is String &&
              (event['message'] as String).contains('build appbundle') &&
              (event['message'] as String).contains('--no-pub'),
        ),
        isTrue,
      );
      expect(events.last['kind'], 'pipelineSucceeded');
      final persisted = File(
        '${project.path}/.zarvan/build/runs.jsonl',
      ).readAsLinesSync().map(jsonDecode).toList();
      expect(persisted, events);
    },
  );

  test(
    'build-release reports its ordered steps and keeps dry-run side-effect free',
    () async {
      final project = Directory.systemTemp.createTempSync('release_pipeline_');
      addTearDown(() => project.deleteSync(recursive: true));
      File(
        '${project.path}/pubspec.yaml',
      ).writeAsStringSync('name: game\nversion: 1.2.3+4\n');
      Directory('${project.path}/android/app').createSync(recursive: true);
      File(
        '${project.path}/android/app/build.gradle.kts',
      ).writeAsStringSync('android {}');
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildReleaseCommand());

      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build-release',
          '--project-dir',
          project.path,
          '--android',
          '--dry-run',
        ]),
        stdout: () => output,
      );

      expect(code, 0);
      final text = output.buffer.toString();
      int started(String id) => text
          .split('\n')
          .indexWhere(
            (line) =>
                line.contains('event="stepStarted"') &&
                line.contains('step="$id"'),
          );
      final preflight = started('zarvan_release_preflight');
      final assets = started('zarvan_release_assets');
      final android = started('zarvan_release_android');
      expect(preflight, greaterThanOrEqualTo(0));
      expect(assets, greaterThan(preflight));
      expect(android, greaterThan(assets));
      expect(
        text
            .split('\n')
            .any(
              (line) =>
                  line.contains('event="stepSucceeded"') &&
                  line.contains('step="zarvan_release_android"'),
            ),
        isTrue,
      );
      expect(
        File('${project.path}/android/key.properties').existsSync(),
        isFalse,
      );
    },
  );
}

class _CaptureStdout implements Stdout {
  final buffer = StringBuffer();

  @override
  bool get hasTerminal => false;

  @override
  void write(Object? object) => buffer.write(object);

  @override
  void writeln([Object? object = '']) => buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
