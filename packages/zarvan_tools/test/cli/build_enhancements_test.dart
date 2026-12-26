import 'dart:convert';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_command.dart';
import 'package:zarvan_tools/src/cli/flutter_build_command.dart';

void main() {
  test(
    'json-summary emits one compact summary object without stepLog lines',
    () async {
      final project = Directory.systemTemp.createTempSync(
        'build_json_summary_',
      );
      addTearDown(() => project.deleteSync(recursive: true));
      final input = File('${project.path}/in.txt')..writeAsStringSync('hello');
      final script = File('${project.path}/gen.dart')
        ..writeAsStringSync("""
import 'dart:io';
void main() {
  stdout.writeln('noisy line');
  File('out.txt').writeAsStringSync(File('in.txt').readAsStringSync());
}
""");
      File('${project.path}/zarvan.build.yaml').writeAsStringSync(
        jsonEncode({
          'pipeline': {
            'steps': {
              'gen': {
                'uses': 'command',
                'inputs': ['in.txt'],
                'outputs': ['out.txt'],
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
      final runner = CommandRunner<int>('zarvan', 'test')
        ..addCommand(BuildCommand());
      final code = await IOOverrides.runZoned<Future<int?>>(
        () => runner.run([
          'build',
          '--project-dir',
          project.path,
          '--json-summary',
        ]),
        stdout: () => output,
      );
      expect(code, 0);
      final lines = output.buffer.toString().trim().split('\n');
      expect(lines, hasLength(1));
      final summary = jsonDecode(lines.single) as Map<String, dynamic>;
      expect(summary['version'], 1);
      expect(summary['status'], 'succeeded');
      expect(summary['exitCode'], 0);
      expect(summary['durationMs'], isA<int>());
      final step = (summary['steps'] as Map)['gen'] as Map<String, dynamic>;
      expect(step['state'], 'succeeded');
      expect(step['cacheStatus'], 'miss');
      expect(step['durationMs'], isA<int>());
      expect(summary['artifacts'], hasLength(1));

      // Second run should hit cache and report cacheStatus: hit.
      final secondOut = _CaptureStdout();
      final secondCode = await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run(['build', '--project-dir', project.path, '--json-summary']),
        stdout: () => secondOut,
      );
      expect(secondCode, 0);
      final secondSummary =
          jsonDecode(secondOut.buffer.toString()) as Map<String, dynamic>;
      expect(
        ((secondSummary['steps'] as Map)['gen'] as Map)['cacheStatus'],
        'hit',
      );
      expect(input.existsSync(), isTrue);
    },
  );

  test('dry-run supports mermaid, dot, and cache probes', () async {
    final project = Directory.systemTemp.createTempSync('build_graph_');
    addTearDown(() => project.deleteSync(recursive: true));
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'a': {
              'uses': 'command',
              'resources': ['sdk'],
            },
            'b': {
              'uses': 'command',
              'needs': ['a'],
            },
          },
        },
      }),
    );

    final mermaidOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--dry-run',
              '--format=mermaid',
            ]),
        stdout: () => mermaidOut,
      ),
      0,
    );
    expect(mermaidOut.buffer.toString(), contains('flowchart TD'));
    expect(mermaidOut.buffer.toString(), contains('s_a --> s_b'));

    final dotOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--dry-run',
              '--format=dot',
            ]),
        stdout: () => dotOut,
      ),
      0,
    );
    expect(dotOut.buffer.toString(), contains('digraph zarvan_build'));
    expect(dotOut.buffer.toString(), contains('"a" -> "b";'));

    final jsonOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--dry-run',
              '--json',
            ]),
        stdout: () => jsonOut,
      ),
      0,
    );
    final report =
        jsonDecode(jsonOut.buffer.toString()) as Map<String, dynamic>;
    expect(report['cache'], isA<Map>());
    expect(
      ((report['cache'] as Map)['a'] as Map)['reason'],
      'no-inputs-or-outputs',
    );
  });

  test('schema, explain, prune-cache, and history filters work', () async {
    final project = Directory.systemTemp.createTempSync('build_agent_flags_');
    addTearDown(() => project.deleteSync(recursive: true));
    File('${project.path}/zarvan.build.yaml').writeAsStringSync(
      jsonEncode({
        'pipeline': {
          'steps': {
            'a': {'uses': 'command'},
          },
        },
      }),
    );

    final schemaOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>(
          'zarvan',
          'test',
        )..addCommand(BuildCommand())).run(['build', '--schema']),
        stdout: () => schemaOut,
      ),
      0,
    );
    expect(
      (jsonDecode(schemaOut.buffer.toString()) as Map)['title'],
      'ZARVAN Build Pipeline',
    );

    final explainOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--explain',
              'a',
              '--json',
            ]),
        stdout: () => explainOut,
      ),
      0,
    );
    final explain =
        jsonDecode(explainOut.buffer.toString()) as Map<String, dynamic>;
    expect(explain['id'], 'a');
    expect((explain['cache'] as Map)['hit'], isFalse);

    final invalidOut = _CaptureStdout();
    final invalidCode = await IOOverrides.runZoned<Future<int?>>(
      () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
          .run([
            'build',
            '--project-dir',
            project.path,
            '--json',
            '--json-summary',
          ]),
      stdout: () => invalidOut,
    );
    expect(invalidCode, 64);
    expect(
      (jsonDecode(invalidOut.buffer.toString()) as Map)['code'],
      'INVALID_USAGE',
    );

    // Populate two cacheable entries and prune with maxBytes: 0.
    final cache = FilePipelineCache(projectDirectory: project.path);
    File('${project.path}/src.txt').writeAsStringSync('abc');
    File('${project.path}/dst.txt').writeAsStringSync('xyz');
    final step = PipelineStepConfig(
      id: 's',
      uses: 'command',
      inputs: ['src.txt'],
      outputs: ['dst.txt'],
    );
    final key = (await cache.keyFor(step, const {}))!;
    await cache.store(step, key, const {});
    final pruneOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--prune-cache',
              '--cache-max-bytes',
              '0',
              '--json',
            ]),
        stdout: () => pruneOut,
      ),
      0,
    );
    final prune =
        jsonDecode(pruneOut.buffer.toString()) as Map<String, dynamic>;
    expect(prune['removedEntries'], 1);
    expect(prune['remainingEntries'], 0);

    // History filters.
    final log = File('${project.path}/.zarvan/build/runs.jsonl');
    log.parent.createSync(recursive: true);
    log.writeAsStringSync(
      [
        jsonEncode({
          'runId': 'r1',
          'kind': 'stepStarted',
          'stepId': 'a',
          'timestamp': '2026-12-01T00:00:00Z',
        }),
        jsonEncode({
          'runId': 'r1',
          'kind': 'pipelineSucceeded',
          'timestamp': '2026-12-01T00:00:01Z',
        }),
        jsonEncode({
          'runId': 'r2',
          'kind': 'stepStarted',
          'stepId': 'b',
          'timestamp': '2026-12-02T00:00:00Z',
        }),
        jsonEncode({
          'runId': 'r2',
          'kind': 'pipelineFailed',
          'timestamp': '2026-12-02T00:00:01Z',
        }),
      ].join('\n'),
    );
    final histOut = _CaptureStdout();
    expect(
      await IOOverrides.runZoned<Future<int?>>(
        () => (CommandRunner<int>('zarvan', 'test')..addCommand(BuildCommand()))
            .run([
              'build',
              '--project-dir',
              project.path,
              '--history',
              '--status',
              'succeeded',
              '--step',
              'a',
              '--json',
            ]),
        stdout: () => histOut,
      ),
      0,
    );
    final histRuns =
        (jsonDecode(histOut.buffer.toString()) as Map)['runs'] as List;
    expect(histRuns, hasLength(1));
    expect((histRuns.single as Map)['runId'], 'r1');
  });

  test('build-flutter --json emits structured pipeline events', () async {
    if (Platform.isWindows) return;
    final project = Directory.systemTemp.createTempSync('build_flutter_json_');
    addTearDown(() => project.deleteSync(recursive: true));
    final executable = File('${project.path}/flutter');
    executable.writeAsStringSync('#!/bin/sh\necho "hello \$*"\n');
    Process.runSync('chmod', ['+x', executable.path]);
    final output = _CaptureStdout();
    final runner = CommandRunner<int>('zarvan', 'test')
      ..addCommand(FlutterBuildCommand(flutterExecutable: executable.path));
    final code = await IOOverrides.runZoned<Future<int?>>(
      () => runner.run([
        'build-flutter',
        'web',
        '--project-dir',
        project.path,
        '--no-pub',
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
    expect(
      events.any(
        (e) =>
            e['kind'] == 'stepStarted' && e['stepId'] == 'zarvan_flutter_build',
      ),
      isTrue,
    );
    expect(
      events.any((e) => e['kind'] == 'stepSucceeded' && e['durationMs'] is int),
      isTrue,
    );
    final pipelineEvents = events.where((e) => e.containsKey('kind')).toList();
    expect(pipelineEvents.map((e) => e['runId']).toSet(), hasLength(1));
    expect(pipelineEvents.last['kind'], 'pipelineSucceeded');
    final persisted = File(
      '${project.path}/.zarvan/build/runs.jsonl',
    ).readAsLinesSync().map(jsonDecode).toList();
    expect(persisted, pipelineEvents);
    expect(events.last['type'], 'buildSucceeded');
  });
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
