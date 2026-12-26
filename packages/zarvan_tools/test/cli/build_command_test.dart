import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';
import 'package:zarvan_tools/src/cli/flutter_build_command.dart';

void main() {
  test('silent Flutter builds emit a heartbeat until completion', () async {
    if (Platform.isWindows) return;
    final events = <PipelineEvent>[];
    final context = PipelineStepContext(
      projectDirectory: '.',
      step: PipelineStepConfig(id: 'compile', uses: 'zarvan.flutter'),
      dependencyOutputs: const {},
      emit: events.add,
    );
    await runFlutterProcess(context, 'sh', [
      '-c',
      'sleep 0.2',
    ], heartbeatInterval: const Duration(milliseconds: 40));
    expect(
      events.where(
        (event) => event.message?.contains('still running') ?? false,
      ),
      isNotEmpty,
    );
  });

  test('custom Flutter builds require explicit dependency handling', () async {
    for (final args in [
      ['build', 'web'],
      ['build', 'web', '--no-pub', '--pub'],
    ]) {
      final context = PipelineStepContext(
        projectDirectory: '.',
        step: PipelineStepConfig(
          id: 'compile',
          uses: 'zarvan.flutter',
          options: {'args': args},
        ),
        dependencyOutputs: const {},
        emit: (_) {},
      );
      await expectLater(
        const FlutterStepHandler().run(context),
        throwsFormatException,
      );
    }
  });

  test('Flutter steps log failures and block downstream work', () async {
    if (Platform.isWindows) return;
    final project = Directory.systemTemp.createTempSync('flutter_step_');
    addTearDown(() => project.deleteSync(recursive: true));
    final flutter = File('${project.path}/flutter')
      ..writeAsStringSync(
        '#!/bin/sh\necho compiling\necho broken >&2\nexit 7\n',
      );
    Process.runSync('chmod', ['+x', flutter.path]);
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'version': 1,
        'pipeline': {
          'steps': {
            'compile': {
              'uses': 'zarvan.flutter',
              'with': {
                'args': ['build', 'web', '--no-pub'],
              },
            },
            'publish': {
              'uses': 'command',
              'needs': ['compile'],
              'with': {
                'command': 'echo',
                'args': ['published'],
              },
            },
          },
        },
      }),
    );
    final output = _CaptureStdout();
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand(flutterExecutable: flutter.path));
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run(['build', '--project-dir', project.path, '--json']),
      stdout: () => output,
    );
    expect(code, isNot(0));
    final events = output.buffer
        .toString()
        .trim()
        .split('\n')
        .map((line) => jsonDecode(line) as Map<String, dynamic>)
        .toList();
    expect(events.map((e) => e['runId']).toSet(), hasLength(1));
    expect(
      events.any(
        (e) =>
            e['kind'] == 'stepLog' &&
            e['message'] == 'broken' &&
            e['stream'] == 'stderr',
      ),
      isTrue,
    );
    expect(
      events.any((e) => e['kind'] == 'stepFailed' && e['stepId'] == 'compile'),
      isTrue,
    );
    expect(
      events.any((e) => e['kind'] == 'stepBlocked' && e['stepId'] == 'publish'),
      isTrue,
    );
    expect(events.last['kind'], 'pipelineFailed');
  });

  test('direct Flutter command steps require the Flutter handler', () async {
    final project = Directory.systemTemp.createTempSync('flutter_direct_');
    addTearDown(() => project.deleteSync(recursive: true));
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'version': 1,
        'pipeline': {
          'steps': {
            'compile': {
              'uses': 'command',
              'with': {
                'command': 'flutter',
                'args': ['build', 'web'],
              },
            },
          },
        },
      }),
    );
    final output = _CaptureStdout();
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand());
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run(['build', '--project-dir', project.path, '--json']),
      stdout: () => output,
    );
    expect(code, isNot(0));
    expect(output.buffer.toString(), contains('zarvan.flutter'));
  });
  test(
    'build platform runs the pipeline before Flutter and forwards options',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('platform_build_');
      addTearDown(() => project.deleteSync(recursive: true));
      final calls = File('${project.path}/calls.txt');
      final flutter = File('${project.path}/flutter')
        ..writeAsStringSync(
          '#!/bin/sh\nprintf "%s\\n" "\$*" >> ${_shellQuote(calls.path)}\n',
        );
      Process.runSync('chmod', ['+x', flutter.path]);
      File('${project.path}/prepare.dart').writeAsStringSync(
        "import 'dart:io';\nvoid main() => File('calls.txt').writeAsStringSync('prepare\\n', mode: FileMode.append);\n",
      );
      File('${project.path}/custom.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'gameBuild': {'defaultTarget': 'web'},
          'pipeline': {
            'steps': {
              'prepare': {
                'uses': 'command',
                'with': {
                  'command': Platform.resolvedExecutable,
                  'args': ['prepare.dart'],
                },
              },
            },
          },
        }),
      );
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand(flutterExecutable: flutter.path));
      final output = _CaptureStdout();
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir=${project.path}',
          '--config=custom.yaml',
          '--release',
          '--verbose',
          '--offline',
          '--base-href=/game/',
          '--entrypoint=lib/game.dart',
          '--dart-define=LABEL=one,two',
          '--json',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      expect(calls.readAsLinesSync(), [
        'pub get --offline',
        'prepare',
        'build web --release --verbose --base-href /game/ --target lib/game.dart --dart-define LABEL=one,two --no-pub',
      ]);
      final events = output.buffer
          .toString()
          .trim()
          .split('\n')
          .map(jsonDecode);
      expect(events.last['type'], 'buildSucceeded');
    },
  );

  test(
    'explicit android target builds an app bundle without a pipeline',
    () async {
      if (Platform.isWindows) return;
      final project = Directory.systemTemp.createTempSync('android_build_');
      addTearDown(() => project.deleteSync(recursive: true));
      final calls = File('${project.path}/calls.txt');
      final flutter = File('${project.path}/flutter')
        ..writeAsStringSync(
          '#!/bin/sh\nprintf "%s\\n" "\$*" >> ${_shellQuote(calls.path)}\n',
        );
      Process.runSync('chmod', ['+x', flutter.path]);
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand(flutterExecutable: flutter.path));
      expect(
        await runner.run([
          'build',
          'android',
          '--project-dir=${project.path}',
          '--no-pub',
          '--release',
        ]),
        0,
      );
      expect(calls.readAsLinesSync(), ['build appbundle --no-pub --release']);
    },
  );

  test(
    'platform build rejects pipeline controls and unknown targets without running',
    () async {
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      for (final args in [
        ['build', 'web', '--dry-run', '--json'],
        ['build', 'unknown', '--json'],
      ]) {
        final output = _CaptureStdout();
        final code = await IOOverrides.runZoned<Future<int?>>(
          () => runner.run(args),
          stdout: () => output,
        );
        expect(code, 64);
        expect(jsonDecode(output.buffer.toString())['code'], 'INVALID_USAGE');
      }
    },
  );

  test('invalid default target is reported before invoking Flutter', () async {
    final project = Directory.systemTemp.createTempSync(
      'invalid_default_build_',
    );
    addTearDown(() => project.deleteSync(recursive: true));
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      'gameBuild: {defaultTarget: 42}\npipeline: {steps: {}}\n',
    );
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand(flutterExecutable: 'does-not-exist'));
    final output = _CaptureStdout();
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run(['build', '--project-dir=${project.path}', '--json']),
      stdout: () => output,
    );
    expect(code, 64);
    expect(jsonDecode(output.buffer.toString())['code'], 'INVALID_USAGE');
  });

  test('build target dry run includes prerequisites only', () async {
    final project = Directory.systemTemp.createTempSync('build_target_');
    addTearDown(() => project.deleteSync(recursive: true));
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'a': {'uses': 'command'},
            'b': {
              'uses': 'command',
              'needs': ['a'],
            },
            'other': {'uses': 'command'},
          },
        },
      }),
    );
    final output = _CaptureStdout();
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand());
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run([
        'build',
        '--project-dir',
        project.path,
        '--dry-run',
        '--target',
        'b',
        '--json',
      ]),
      stdout: () => output,
    );
    expect(code, 0);
    expect((jsonDecode(output.buffer.toString()) as Map)['batches'], [
      ['a'],
      ['b'],
    ]);
    expect(Directory('${project.path}/.zarvan').existsSync(), isFalse);
  });

  test(
    'build retains artifacts on request and exports a historical output',
    () async {
      final temporary = Directory.systemTemp.createTempSync(
        'build_artifact_cli_',
      );
      addTearDown(() => temporary.deleteSync(recursive: true));
      final project = Directory(temporary.resolveSymbolicLinksSync());
      final script = File('${project.path}/write.dart')
        ..writeAsStringSync("""
import 'dart:io';
void main() => File('game.bin').writeAsStringSync('original');
""");
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'pipeline': {
            'steps': {
              'compile': {
                'uses': 'command',
                'outputs': ['game.bin'],
                'with': {
                  'command': Platform.resolvedExecutable,
                  'args': [script.path],
                },
              },
            },
          },
        }),
      );
      final output = _CaptureStdout();
      final build = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      expect(
        await IOOverrides.runZoned<Future<int?>>(
          () => build.run([
            'build',
            '--project-dir',
            project.path,
            '--retain-artifacts',
            '--json',
          ]),
          stdout: () => output,
        ),
        0,
      );
      final history = await PipelineHistory.read(
        File('${project.path}/.zarvan/build/runs.jsonl'),
      );
      final id = history.runs.single.runId;
      File('${project.path}/game.bin').writeAsStringSync('changed');
      File('${project.path}/zarvan.build.yaml').deleteSync();
      final destination = '${project.path}/export.bin';
      final export = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final report = _CaptureStdout();
      expect(
        await IOOverrides.runZoned<Future<int?>>(
          () => export.run([
            'build',
            '--project-dir',
            project.path,
            '--export-artifact',
            'game.bin',
            '--run-id',
            id,
            '--artifact-step',
            'compile',
            '--destination',
            destination,
            '--json',
          ]),
          stdout: () => report,
        ),
        0,
      );
      expect(File(destination).readAsStringSync(), 'original');
      expect(
        (jsonDecode(report.buffer.toString()) as Map)['destination'],
        destination,
      );
    },
  );

  test(
    'build history reads existing events without requiring configuration',
    () async {
      final project = Directory.systemTemp.createTempSync('build_history_');
      addTearDown(() => project.deleteSync(recursive: true));
      final file = File('${project.path}/.zarvan/build/runs.jsonl');
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        jsonEncode({
              'runId': 'previous',
              'kind': 'pipelineSucceeded',
              'timestamp': '2026-12-01T00:00:00Z',
            }) +
            '\n',
      );
      final before = file.readAsStringSync();
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir',
          project.path,
          '--history',
          '--run-id',
          'previous',
          '--json',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      final report =
          jsonDecode(output.buffer.toString()) as Map<String, dynamic>;
      final run = (report['runs'] as List).single as Map<String, dynamic>;
      expect(run['runId'], 'previous');
      expect(run['status'], 'succeeded');
      expect(run['events'], hasLength(1));
      expect(file.readAsStringSync(), before);
    },
  );

  test(
    'build dry run prints graph without executing or persisting events',
    () async {
      final project = Directory.systemTemp.createTempSync('build_dry_run_');
      addTearDown(() => project.deleteSync(recursive: true));
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'pipeline': {
            'maxParallel': 2,
            'steps': {
              'a': {
                'uses': 'command',
                'with': {'command': 'not-an-executable'},
              },
              'b': {
                'uses': 'command',
                'needs': ['a'],
              },
              'c': {'uses': 'command'},
            },
          },
        }),
      );
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir',
          project.path,
          '--dry-run',
          '--json',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      final report =
          jsonDecode(output.buffer.toString()) as Map<String, dynamic>;
      expect(report['batches'], [
        ['a', 'c'],
        ['b'],
      ]);
      expect(Directory('${project.path}/.zarvan').existsSync(), isFalse);
    },
  );

  test(
    'build capabilities reports handlers without loading config or running steps',
    () async {
      final project = Directory.systemTemp.createTempSync(
        'build_capabilities_',
      );
      addTearDown(() => project.deleteSync(recursive: true));
      final output = _CaptureStdout();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir',
          project.path,
          '--capabilities',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      final report =
          jsonDecode(output.buffer.toString()) as Map<String, dynamic>;
      expect(report['version'], 1);
      expect(report['stepTypes'], [
        'command',
        'zarvan.archive',
        'zarvan.artifact.manifest',
        'zarvan.assets.pack',
        'zarvan.assets.remote-manifest',
        'zarvan.assets.validate',
        'zarvan.benchmark',
        'zarvan.coverage',
        'zarvan.deploy.command',
        'zarvan.deploy.http',
        'zarvan.device-test',
        'zarvan.flutter',
        'zarvan.notify',
        'zarvan.provenance',
        'zarvan.quality',
        'zarvan.release.promote',
        'zarvan.release.rollback',
        'zarvan.sbom',
        'zarvan.sign',
        'zarvan.worker',
      ]);
      final features = report['features'] as Map<String, dynamic>;
      expect(features['cacheEnabled'], isTrue);
      expect(features['eventPersistenceEnabled'], isTrue);
      expect(project.listSync(), isEmpty);
    },
  );

  test(
    'embedded build cancellation returns 130 and persists failure',
    () async {
      final project = Directory.systemTemp.createTempSync('build_cancel_');
      addTearDown(() => project.deleteSync(recursive: true));
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'pipeline': {
            'steps': {
              'never': {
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
      final token = PipelineCancellation()..cancel();
      final output = _CaptureStdout();
      final code = await IOOverrides.runZoned<Future<int>>(
        () => BuildCommand().runForProject(
          project.path,
          jsonOutput: true,
          cancellation: token,
        ),
        stdout: () => output,
      );
      expect(code, 130);
      final events = output.buffer
          .toString()
          .trim()
          .split('\n')
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      expect(events.map((event) => event['kind']), [
        'pipelineStarted',
        'stepBlocked',
        'pipelineFailed',
      ]);
      expect(
        File('${project.path}/.zarvan/build/runs.jsonl').readAsLinesSync(),
        output.buffer.toString().trim().split('\n'),
      );
    },
  );

  test('build CLI handles SIGINT and flushes cancellation events', () async {
    if (Platform.isWindows) return;
    final project = Directory.systemTemp.createTempSync('build_signal_');
    addTearDown(() => project.deleteSync(recursive: true));
    final script = File('${project.path}/wait.dart');
    script.writeAsStringSync("""
import 'dart:io';
Future<void> main() async {
  stdout.writeln('ready-for-cancellation');
  await stdout.flush();
  await Future<void>.delayed(const Duration(minutes: 2));
}
""");
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'maxParallel': 1,
          'steps': {
            'active': {
              'uses': 'command',
              'with': {
                'command': Platform.resolvedExecutable,
                'args': [script.path],
              },
            },
            'pending': {
              'uses': 'command',
              'needs': ['active'],
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['--version'],
              },
            },
          },
        },
      }),
    );
    final process = await Process.start(Platform.resolvedExecutable, [
      'run',
      'bin/zarvan.dart',
      'build',
      '--project-dir',
      project.path,
      '--json',
    ]);
    addTearDown(() => process.kill(ProcessSignal.sigkill));
    final events = <Map<String, dynamic>>[];
    final ready = Completer<void>();
    final outputDone = process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .forEach((line) {
          final event = jsonDecode(line) as Map<String, dynamic>;
          events.add(event);
          if (event['message'] == 'ready-for-cancellation' &&
              !ready.isCompleted) {
            ready.complete();
          }
        });
    final errors = process.stderr.transform(utf8.decoder).join();
    await ready.future.timeout(const Duration(seconds: 60));
    expect(process.kill(ProcessSignal.sigint), isTrue);
    final code = await process.exitCode.timeout(const Duration(seconds: 30));
    await outputDone;
    expect(code, 130, reason: await errors);
    expect(events.last['kind'], 'pipelineFailed');
    expect(
      events.any(
        (event) => event['kind'] == 'stepFailed' && event['stepId'] == 'active',
      ),
      isTrue,
    );
    expect(
      events.any(
        (event) =>
            event['kind'] == 'stepBlocked' && event['stepId'] == 'pending',
      ),
      isTrue,
    );
    expect(
      events.any(
        (event) =>
            event['kind'] == 'stepStarted' && event['stepId'] == 'pending',
      ),
      isFalse,
    );
    final persisted = File(
      '${project.path}/.zarvan/build/runs.jsonl',
    ).readAsLinesSync().map((line) => jsonDecode(line)).toList();
    expect(persisted, events);
  }, timeout: const Timeout(Duration(minutes: 2)));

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
      final prepare = File('${project.path}/prepare')
        ..writeAsStringSync(executable.readAsStringSync());
      Process.runSync('chmod', ['+x', prepare.path]);
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'version': 1,
          'pipeline': {
            'steps': {
              'prepare': {
                'uses': 'command',
                'with': {
                  'command': '${project.path}/prepare',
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
        'build web --release --base-href /showcase/ --no-pub',
      ]);
      expect(
        output.buffer.toString(),
        allOf(
          contains('step="zarvan_flutter_build"'),
          contains('message="ran build web '),
        ),
      );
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
        () => runner.run([
          'build',
          '--project-dir',
          project.path,
          '--console=pretty',
        ]),
        stdout: () => output,
      );

      expect(code, 0);
      if (Platform.environment['TERM'] == 'dumb') {
        expect(output.buffer.toString(), contains('event="pipelineSucceeded"'));
        expect(output.buffer.toString(), isNot(contains('\x1B')));
      } else {
        expect(output.buffer.toString(), contains('\r\x1B[2K'));
        expect(output.buffer.toString(), contains('Build succeeded'));
      }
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
