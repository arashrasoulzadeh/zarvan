import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';
import 'package:zarvan_tools/src/build/pipeline_config.dart';
import 'package:zarvan_tools/src/build/pipeline_event.dart';
import 'package:zarvan_tools/src/build/pipeline_modules.dart';
import 'package:zarvan_tools/src/build/pipeline_runner.dart';

PipelineStepContext _ctx(
  String dir,
  String uses,
  Map<String, Object?> options,
) => PipelineStepContext(
  projectDirectory: dir,
  step: PipelineStepConfig(id: 's1', uses: uses, options: options),
  dependencyOutputs: const {},
  emit: (PipelineEvent _) {},
  cancellation: PipelineCancellation(),
  secrets: const {},
);

void main() {
  test('CoverageStepHandler passes above min, fails below, rejects invalid', () async {
    final dir = Directory.systemTemp.createTempSync('zt_cov_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final lcov = File(p.join(dir.path, 'lcov.info'))
      ..writeAsStringSync(
        'SF:lib/a.dart\n'
        'DA:1,1\n'
        'DA:2,0\n'
        'end_of_record\n',
      );
    final handler = const CoverageStepHandler();
    expect(handler.type, 'zarvan.coverage');
    final ok = await handler.run(
      _ctx(dir.path, 'zarvan.coverage', {'report': 'lcov.info', 'minimum': 50}),
    );
    expect(ok.outputs['percent'], 50.0);

    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.coverage', {
          'report': 'lcov.info',
          'minimum': 80,
        }),
      ),
      throwsStateError,
    );
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.coverage', {
          'report': 'lcov.info',
          'minimum': 200,
        }),
      ),
      throwsFormatException,
    );
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.coverage', {
          'report': '../escape.info',
          'minimum': 0,
        }),
      ),
      throwsFormatException,
    );

    final empty = File(p.join(dir.path, 'empty.info'))..writeAsStringSync('');
    expect(empty.existsSync(), isTrue);
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.coverage', {'report': 'empty.info'}),
      ),
      throwsFormatException,
    );
    final bad = File(p.join(dir.path, 'bad.info'))
      ..writeAsStringSync('SF:a.dart\nDA:bad,1\nend_of_record\n');
    expect(bad.existsSync(), isTrue);
    await expectLater(
      handler.run(_ctx(dir.path, 'zarvan.coverage', {'report': 'bad.info'})),
      throwsFormatException,
    );
  });

  test('BenchmarkStepHandler checks metrics and flags regression', () async {
    final dir = Directory.systemTemp.createTempSync('zt_bench_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(p.join(dir.path, 'base.json')).writeAsStringSync(
      jsonEncode({
        'metrics': {'frame_ms': 10.0},
      }),
    );
    File(p.join(dir.path, 'good.json')).writeAsStringSync(
      jsonEncode({
        'metrics': {'frame_ms': 10.2},
      }),
    );
    File(p.join(dir.path, 'bad.json')).writeAsStringSync(
      jsonEncode({
        'metrics': {'frame_ms': 15.0},
      }),
    );

    final handler = const BenchmarkStepHandler();
    expect(handler.type, 'zarvan.benchmark');
    final res = await handler.run(
      _ctx(dir.path, 'zarvan.benchmark', {
        'baseline': 'base.json',
        'current': 'good.json',
        'maxRegressionPercent': 5,
      }),
    );
    expect(res.outputs['metricsChecked'], 1);

    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.benchmark', {
          'baseline': 'base.json',
          'current': 'bad.json',
          'maxRegressionPercent': 5,
        }),
      ),
      throwsStateError,
    );
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.benchmark', {
          'baseline': 'base.json',
          'current': 'good.json',
          'maxRegressionPercent': -1,
        }),
      ),
      throwsFormatException,
    );
  });

  test('ArchiveStepHandler archives file and directory and validates paths', () async {
    final dir = Directory.systemTemp.createTempSync('zt_arch_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final srcDir = Directory(p.join(dir.path, 'src'))..createSync();
    File(p.join(srcDir.path, 'a.txt')).writeAsStringSync('hello');

    final handler = const ArchiveStepHandler();
    expect(handler.type, 'zarvan.archive');
    final r1 = await handler.run(
      _ctx(dir.path, 'zarvan.archive', {
        'source': 'src',
        'output': 'out/src.zip',
      }),
    );
    expect(File(p.join(dir.path, r1.outputs['path'] as String)).existsSync(), isTrue);

    final r2 = await handler.run(
      _ctx(dir.path, 'zarvan.archive', {
        'source': 'src/a.txt',
        'output': 'out/a.zip',
      }),
    );
    expect(r2.outputs['sha256'], isA<String>());

    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.archive', {
          'source': 'src',
          'output': 'src/inside.zip',
        }),
      ),
      throwsFormatException,
    );
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.archive', {
          'source': 'missing',
          'output': 'out/m.zip',
        }),
      ),
      throwsFormatException,
    );
  });

  test('QualityStepHandler validates tool, check and args', () async {
    final dir = Directory.systemTemp.createTempSync('zt_qual_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final handler = const QualityStepHandler();
    expect(handler.type, 'zarvan.quality');
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.quality', {'tool': 'bad', 'check': 'test'}),
      ),
      throwsFormatException,
    );
    await expectLater(
      handler.run(
        _ctx(dir.path, 'zarvan.quality', {
          'tool': 'dart',
          'check': 'test',
          'args': [123],
        }),
      ),
      throwsFormatException,
    );
    expect(builtInPipelineModules().length, greaterThanOrEqualTo(6));
  });
}
