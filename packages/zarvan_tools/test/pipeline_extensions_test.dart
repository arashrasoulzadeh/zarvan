import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Recorder implements PipelineStepHandler {
  _Recorder(this.calls, {this.fail});
  final List<String> calls;
  final String? fail;
  @override
  String get type => 'record';
  @override
  Future<StepResult> run(PipelineStepContext context) async {
    calls.add(context.step.id);
    if (context.step.id == fail) throw StateError('failed');
    return const StepResult(outputs: {'ready': true});
  }
}

void main() {
  test(
    'profiles, versioned plugins, matrices and conditions compose',
    () async {
      final config = PipelineConfig.fromYaml(
        r'''
version: 1
pipeline:
  plugins:
    record@1: {uses: record, with: {label: default}}
  steps:
    prepare: {uses: record@1}
    target:
      uses: record@1
      needs: [prepare]
      matrix: {os: [web, android]}
      with: {label: '${matrix.os}'}
    finish:
      uses: record
      needs: [prepare, target]
      when: {all: [{profile: ci}, {output: {step: prepare, key: ready, equals: true}}]}
profiles:
  ci:
    maxParallel: 1
''',
        profile: 'ci',
        platform: 'web',
      );
      expect(config.maxParallel, 1);
      expect(config.steps[1].options['label'], 'web');
      expect(config.steps[2].options['label'], 'android');
      final calls = <String>[];
      final result = await PipelineRunner(
        handlers: [_Recorder(calls)],
      ).run(config);
      expect(result.succeeded, isTrue);
      expect(calls, [
        'prepare',
        'target__os_web',
        'target__os_android',
        'finish',
      ]);
    },
  );

  test('conditions skip work and allow dependents to proceed', () async {
    final config = PipelineConfig.fromYaml('''
version: 1
pipeline:
  steps:
    mobile: {uses: record, when: {platform: [android, ios]}}
    finish: {uses: record, needs: [mobile]}
''', platform: 'web');
    final calls = <String>[];
    final result = await PipelineRunner(
      handlers: [_Recorder(calls)],
    ).run(config);
    expect(calls, ['finish']);
    expect(result.steps['mobile']!.outputs['skipped'], isTrue);
  });

  test('hooks run in order on success and failure', () async {
    final config = PipelineConfig.fromYaml('''
version: 1
pipeline:
  hooks:
    before: [start]
    after: [success]
    onFailure: [report]
    finally: [cleanup]
  steps:
    start: {uses: record}
    work: {uses: record}
    success: {uses: record}
    report: {uses: record}
    cleanup: {uses: record}
''');
    for (final fail in [null, 'work', 'start']) {
      final calls = <String>[];
      final result = await PipelineRunner(
        handlers: [_Recorder(calls, fail: fail)],
      ).run(config);
      expect(result.succeeded, fail == null);
      expect(
        calls,
        fail == null
            ? ['start', 'work', 'success', 'cleanup']
            : fail == 'start'
            ? ['start', 'report', 'cleanup']
            : ['start', 'work', 'report', 'cleanup'],
      );
    }
  });

  test(
    'targeted runs retain cleanup and cancellation still runs finally',
    () async {
      final config = PipelineConfig.fromYaml('''
pipeline:
  hooks: {before: [start], finally: [cleanup]}
  steps:
    start: {uses: record}
    work: {uses: record}
    other: {uses: record}
    cleanup: {uses: record}
''');
      final calls = <String>[];
      final token = PipelineCancellation();
      final result = await PipelineRunner(handlers: [_Recorder(calls)]).run(
        config,
        targets: {'work'},
        cancellation: token,
        onEvent: (event) {
          if (event.kind == PipelineEventKind.stepStarted &&
              event.stepId == 'work')
            token.cancel();
        },
      );
      expect(result.cancelled, isTrue);
      expect(calls, ['start', 'cleanup']);
      expect(result.steps.containsKey('other'), isFalse);
    },
  );

  test(
    'invalid profiles, plugin cycles and invalid conditions fail early',
    () async {
      expect(
        () => PipelineConfig.fromYaml(
          'pipeline: {steps: {}}',
          profile: 'missing',
        ),
        throwsFormatException,
      );
      expect(
        () => PipelineConfig.fromYaml('''
pipeline:
  plugins:
    a@1: {uses: b@1}
    b@1: {uses: a@1}
  steps:
    a: {uses: a@1}
'''),
        throwsFormatException,
      );
      final config = PipelineConfig.fromYaml(
        'pipeline: {steps: {a: {uses: record, when: {output: {step: missing, key: x, equals: 1}}}}}',
      );
      expect(
        () => PipelineRunner(handlers: [_Recorder([])]).inspect(config),
        throwsFormatException,
      );
    },
  );

  test(
    'quality gates, archive, manifests and notifications use the runner',
    () async {
      final dir = Directory.systemTemp.createTempSync('zarvan_modules_');
      addTearDown(() => dir.deleteSync(recursive: true));
      File(
        '${dir.path}/lcov.info',
      ).writeAsStringSync('SF:lib/a.dart\nDA:1,1\nDA:2,0\nend_of_record\n');
      File(
        '${dir.path}/baseline.json',
      ).writeAsStringSync('{"metrics":{"ms":100}}');
      File(
        '${dir.path}/current.json',
      ).writeAsStringSync('{"metrics":{"ms":103}}');
      Directory('${dir.path}/game').createSync();
      File('${dir.path}/game/data.txt').writeAsStringSync('game');
      final config = PipelineConfig.fromYaml('''
pipeline:
  steps:
    coverage:
      uses: zarvan.coverage
      with: {report: lcov.info, minimum: 50}
    benchmark:
      uses: zarvan.benchmark
      with: {baseline: baseline.json, current: current.json, maxRegressionPercent: 5}
    archive:
      uses: zarvan.archive
      needs: [coverage, benchmark]
      with: {source: game, output: out/game.zip}
    manifest:
      uses: zarvan.artifact.manifest
      needs: [archive]
      with: {files: [out/game.zip], output: out/manifest.json}
    notify:
      uses: zarvan.notify
      needs: [manifest]
      with: {message: Build complete}
''');
      final result = await PipelineRunner(
        handlers: builtInPipelineModules(),
        projectDirectory: dir.path,
      ).run(config);
      expect(result.succeeded, isTrue, reason: result.steps.toString());
      expect(result.steps['coverage']!.outputs['percent'], 50);
      final archive = ZipDecoder().decodeBytes(
        File('${dir.path}/out/game.zip').readAsBytesSync(),
      );
      expect(archive.findFile('game/data.txt'), isNotNull);
      final manifest =
          jsonDecode(File('${dir.path}/out/manifest.json').readAsStringSync())
              as Map;
      expect(
        manifest['files']['out/game.zip']['sha256'],
        result.steps['archive']!.outputs['sha256'],
      );
    },
  );

  test('quality gates fail closed and deployment requires opt-in', () async {
    final dir = Directory.systemTemp.createTempSync('zarvan_gates_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(
      '${dir.path}/lcov.info',
    ).writeAsStringSync('SF:a\nDA:1,0\nend_of_record\n');
    File('${dir.path}/data').writeAsStringSync('data');
    final config = PipelineConfig.fromYaml('''
pipeline:
  onFailure: continue
  steps:
    coverage: {uses: zarvan.coverage, with: {report: lcov.info, minimum: 100}}
    deploy:
      uses: zarvan.deploy.http
      with: {file: data, url: 'http://example.test/data', allowedHosts: [example.test]}
''');
    final result = await PipelineRunner(
      handlers: builtInPipelineModules(),
      projectDirectory: dir.path,
    ).run(config);
    expect(result.steps['coverage']!.state, PipelineStepState.failed);
    expect(result.steps['deploy']!.state, PipelineStepState.failed);
  });

  test('declared environment secrets are redacted from events', () async {
    final name = Platform.isWindows ? 'USERPROFILE' : 'HOME';
    if (!(Platform.environment[name]?.isNotEmpty ?? false)) return;
    final dir = Directory.systemTemp.createTempSync('zarvan_secret_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/echo.dart').writeAsStringSync(
      "import 'dart:io'; void main() => print(Platform.environment['TOKEN']);",
    );
    final config = PipelineConfig.fromYaml('''
pipeline:
  secrets: {token: $name}
  steps:
    echo:
      uses: command
      with: {command: '${Platform.resolvedExecutable.replaceAll(r'\', '/')}', args: [echo.dart], secretEnv: {TOKEN: token}}
''');
    final events = <PipelineEvent>[];
    final result = await PipelineRunner(
      handlers: [const CommandStepHandler()],
      projectDirectory: dir.path,
    ).run(config, onEvent: events.add);
    expect(result.succeeded, isTrue);
    expect(events.map((e) => e.message).join(), contains('[REDACTED]'));
    expect(
      events.map((e) => e.message).join(),
      isNot(contains(Platform.environment[name]!)),
    );
  });
}
