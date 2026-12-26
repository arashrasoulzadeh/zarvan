import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';

class _Handler implements PipelineStepHandler {
  final calls = <String>[];
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    calls.add(context.step.id);
    File(
      '${context.projectDirectory}/${context.step.id}.out',
    ).writeAsStringSync('ok');
    return const StepResult();
  }
}

class _Capture implements Stdout {
  final buffer = StringBuffer();
  @override
  void writeln([Object? value = '']) => buffer.writeln(value);
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  test(
    'plan defers dependency cache and never executes version queries',
    () async {
      final dir = Directory.systemTemp.createTempSync('build_plan_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/input').writeAsStringSync('input');
      final tool = File('${dir.path}/tool')..writeAsStringSync('unused');
      final config = PipelineConfig(
        steps: [
          PipelineStepConfig(
            id: 'a',
            uses: 'test',
            inputs: ['input'],
            outputs: ['a.out'],
            cacheTools: [tool.path],
          ),
          PipelineStepConfig(id: 'b', uses: 'test', needs: ['a']),
        ],
      );
      final handler = _Handler();
      final runner = PipelineRunner(
        projectDirectory: dir.path,
        handlers: [handler],
      );
      final plan = await const PipelineBuildAssistance().plan(
        runner: runner,
        config: config,
        cache: FilePipelineCache(projectDirectory: dir.path),
        durationHints: {'a': 100, 'b': 200},
      );
      final steps = plan['steps'] as List;
      expect(steps[0]['cache']['reason'], 'toolchain-unresolved');
      expect(steps[1]['cache']['reason'], 'dependencies-pending');
      expect(plan['criticalPathEstimateMs'], 300);
      expect(handler.calls, isEmpty);
      expect(Directory('${dir.path}/.zarvan').existsSync(), isFalse);
    },
  );

  test('resume restores verified work and refuses changed inputs', () async {
    final dir = Directory.systemTemp.createTempSync('build_resume_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final input = File('${dir.path}/input')..writeAsStringSync('one');
    final handler = _Handler();
    final runner = PipelineRunner(
      projectDirectory: dir.path,
      handlers: [handler],
      cache: FilePipelineCache(projectDirectory: dir.path),
    );
    final config = PipelineConfig(
      steps: [
        PipelineStepConfig(
          id: 'a',
          uses: 'test',
          inputs: ['input'],
          outputs: ['a.out'],
        ),
      ],
    );
    expect((await runner.run(config)).succeeded, isTrue);
    handler.calls.clear();
    expect(
      (await runner.run(config, requireCacheForSteps: {'a'})).succeeded,
      isTrue,
    );
    input.writeAsStringSync('two');
    final events = <PipelineEvent>[];
    expect(
      (await runner.run(
        config,
        requireCacheForSteps: {'a'},
        onEvent: events.add,
      )).succeeded,
      isFalse,
    );
    expect(handler.calls, isEmpty);
    final failure = events.singleWhere(
      (e) => e.kind == PipelineEventKind.stepFailed,
    );
    expect(failure.diagnostic!.code, 'RESUME_CACHE_UNAVAILABLE');
    expect(
      PipelineEvent.fromJson(
        jsonDecode(jsonEncode(failure.toJson())),
      ).diagnostic!.code,
      'RESUME_CACHE_UNAVAILABLE',
    );
  });

  test(
    'declared tool versions invalidate keys and missing tools disable caching',
    () async {
      if (Platform.isWindows) return;
      final dir = Directory.systemTemp.createTempSync('build_toolchain_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/input').writeAsStringSync('input');
      final tool = File('${dir.path}/tool')
        ..writeAsStringSync('#!/bin/sh\necho version-one\n');
      Process.runSync('chmod', ['+x', tool.path]);
      final step = PipelineStepConfig(
        id: 'a',
        uses: 'test',
        inputs: ['input'],
        outputs: ['a.out'],
        cacheTools: [tool.path],
      );
      final first = await FilePipelineCache(
        projectDirectory: dir.path,
      ).keyFor(step, {});
      tool.writeAsStringSync('#!/bin/sh\necho version-two\n');
      final second = await FilePipelineCache(
        projectDirectory: dir.path,
      ).keyFor(step, {});
      expect(first, isNotNull);
      expect(second, isNot(first));
      final missing = PipelineStepConfig(
        id: 'a',
        uses: 'test',
        inputs: ['input'],
        outputs: ['a.out'],
        cacheTools: ['${dir.path}/missing'],
      );
      expect(
        await FilePipelineCache(projectDirectory: dir.path).keyFor(missing, {}),
        isNull,
      );
    },
  );

  test(
    'shared cache publishes immutable entries for concurrent writers',
    () async {
      final dir = Directory.systemTemp.createTempSync('build_shared_cache_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/input').writeAsStringSync('input');
      final output = File('${dir.path}/a.out')..writeAsStringSync('output');
      final step = PipelineStepConfig(
        id: 'a',
        uses: 'test',
        inputs: ['input'],
        outputs: ['a.out'],
      );
      final shared = '${dir.path}/shared-cache';
      final first = FilePipelineCache(
        projectDirectory: dir.path,
        directory: shared,
      );
      final second = FilePipelineCache(
        projectDirectory: dir.path,
        directory: shared,
      );
      final key = (await first.keyFor(step, {}))!;
      await Future.wait([
        first.store(step, key, {}),
        second.store(step, key, {}),
      ]);
      output.deleteSync();
      expect(await second.restore(step, key), isNotNull);
      expect(output.readAsStringSync(), 'output');
    },
  );

  test(
    'capacity limits constrain scheduling and reject impossible costs',
    () async {
      final started = <String>[];
      final gate = Completer<void>();
      final independent = Completer<void>();
      final runner = PipelineRunner(
        handlers: [
          _CallbackHandler((context) async {
            started.add(context.step.id);
            if (context.step.id == 'a') await gate.future;
            if (context.step.id == 'c') independent.complete();
            return const StepResult();
          }),
        ],
      );
      final config = PipelineConfig(
        maxParallel: 3,
        resourceLimits: {'memory': 3},
        steps: [
          PipelineStepConfig(
            id: 'a',
            uses: 'test',
            resourceCosts: {'memory': 2},
          ),
          PipelineStepConfig(
            id: 'b',
            uses: 'test',
            resourceCosts: {'memory': 2},
          ),
          PipelineStepConfig(
            id: 'c',
            uses: 'test',
            resourceCosts: {'memory': 1},
          ),
        ],
      );
      expect(runner.inspect(config).batches.first, ['a', 'c']);
      final events = <PipelineEvent>[];
      final running = runner.run(
        config,
        onEvent: events.add,
        stepDurationHints: {'a': 100, 'b': 100, 'c': 20},
      );
      await independent.future;
      expect(started, ['a', 'c']);
      gate.complete();
      expect((await running).succeeded, isTrue);
      expect(events.first.estimatedRemainingMs, isNotNull);
      expect(events.last.estimatedRemainingMs, 0);
      expect(started, ['a', 'c', 'b']);
      expect(
        () => runner.inspect(
          PipelineConfig(
            steps: [
              PipelineStepConfig(
                id: 'bad',
                uses: 'test',
                resourceCosts: {'memory': 4},
              ),
            ],
            resourceLimits: {'memory': 3},
          ),
        ),
        throwsFormatException,
      );
    },
  );

  test('preflight rejects an incompatible Flutter SDK constraint', () async {
    if (Platform.isWindows) return;
    final dir = Directory.systemTemp.createTempSync('build_sdk_preflight_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final flutter = File('${dir.path}/flutter')
      ..writeAsStringSync("""#!/bin/sh
echo '{"frameworkVersion":"3.1.0","dartSdkVersion":"3.9.0"}'
""");
    Process.runSync('chmod', ['+x', flutter.path]);
    File('${dir.path}/pubspec.yaml').writeAsStringSync(
      'name: test_game\nenvironment:\n  sdk: ^3.9.0\n  flutter: ">=3.20.0"\n',
    );
    final output = _Capture();
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand(flutterExecutable: flutter.path));
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run([
        'build',
        'web',
        '--project-dir=${dir.path}',
        '--preflight',
        '--json',
      ]),
      stdout: () => output,
    );
    final report = jsonDecode(output.buffer.toString()) as Map;
    expect(code, 1);
    expect(report['ready'], isFalse);
    expect(
      (report['checks'] as List)
          .where((c) => c['id'] == 'sdk-constraint:flutter')
          .single['status'],
      'error',
    );
  });

  test('CLI preflight and plan return JSON without running work', () async {
    final dir = Directory.systemTemp.createTempSync('build_cli_assistance_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/zarvan.build.yaml').writeAsStringSync('''
pipeline:
  steps:
    check:
      uses: command
      with:
        command: definitely-missing-build-command
''');
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(BuildCommand());
    for (final mode in ['--plan', '--preflight']) {
      final output = _Capture();
      final code = await IOOverrides.runZoned<Future<int?>>(
        () =>
            runner.run(['build', '--project-dir=${dir.path}', mode, '--json']),
        stdout: () => output,
      );
      final report = jsonDecode(output.buffer.toString()) as Map;
      expect(report['version'], 1);
      expect(code, mode == '--plan' ? 0 : 1);
      if (mode == '--preflight') expect(report['ready'], isFalse);
    }
    expect(Directory('${dir.path}/.zarvan').existsSync(), isFalse);
  });

  test('CLI diagnoses, compares and safely resumes failed runs', () async {
    final dir = Directory.systemTemp.createTempSync('build_cli_resume_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/input').writeAsStringSync('one');
    File('${dir.path}/fail').writeAsStringSync('fail');
    File('${dir.path}/step.dart').writeAsStringSync("""
import 'dart:io';
void main(List<String> args) {
  if (args.single == 'a') {
    File('a.out').writeAsStringSync('ok');
    File('calls').writeAsStringSync('a\\n', mode: FileMode.append);
  } else if (File('fail').existsSync()) {
    exit(2);
  }
}
""");
    File('${dir.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'a': {
              'uses': 'command',
              'inputs': ['input', 'step.dart'],
              'outputs': ['a.out'],
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['step.dart', 'a'],
              },
            },
            'b': {
              'uses': 'command',
              'needs': ['a'],
              'with': {
                'command': Platform.resolvedExecutable,
                'args': ['step.dart', 'b'],
              },
            },
          },
        },
      }),
    );
    Future<(int?, String)> invoke(List<String> options) async {
      final output = _Capture();
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir=${dir.path}',
          '--json',
          ...options,
        ]),
        stdout: () => output,
      );
      return (code, output.buffer.toString());
    }

    expect((await invoke([])).$1, 1);
    final historyFile = File('${dir.path}/.zarvan/build/runs.jsonl');
    final failed = (await PipelineHistory.read(historyFile)).runs.first.runId;
    final diagnosis = await invoke(['--diagnose=$failed']);
    expect(diagnosis.$1, 0);
    expect(
      jsonDecode(diagnosis.$2)['failures'][0]['diagnostic']['code'],
      'COMMAND_FAILED',
    );
    File('${dir.path}/fail').deleteSync();
    expect((await invoke(['--resume=$failed'])).$1, 0);
    final succeeded = (await PipelineHistory.read(
      historyFile,
    )).runs.first.runId;
    expect(File('${dir.path}/calls').readAsLinesSync(), ['a']);
    final comparison = await invoke([
      '--compare=$failed',
      '--against=$succeeded',
    ]);
    expect(comparison.$1, 0);
    expect(jsonDecode(comparison.$2)['steps'], hasLength(2));
    File('${dir.path}/input').writeAsStringSync('two');
    expect((await invoke(['--resume=$failed'])).$1, 1);
    expect(File('${dir.path}/calls').readAsLinesSync(), ['a']);
  });
}

class _CallbackHandler implements PipelineStepHandler {
  _CallbackHandler(this.callback);
  final Future<StepResult> Function(PipelineStepContext) callback;
  @override
  String get type => 'test';
  @override
  Future<StepResult> run(PipelineStepContext context) => callback(context);
}
