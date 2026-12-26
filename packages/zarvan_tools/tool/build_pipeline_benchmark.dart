import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:zarvan_tools/build.dart';

class _Compile implements PipelineStepHandler {
  int executions = 0;
  @override
  String get type => 'benchmark.compile';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    executions++;
    final input = File('${context.projectDirectory}/${context.step.id}.input');
    final bytes = await input.readAsBytes();
    var digest = sha256.convert(bytes);
    for (var i = 0; i < 100; i++) {
      digest = sha256.convert(digest.bytes);
    }
    await File(
      '${context.projectDirectory}/${context.step.id}.out',
    ).writeAsString(digest.toString());
    return const StepResult();
  }
}

/// Measures cold, unchanged and single-input builds in a temporary project.
Future<void> main(List<String> args) async {
  final count = args.isEmpty ? 100 : int.parse(args.single);
  if (count < 1) throw ArgumentError('Step count must be positive.');
  final root = await Directory.systemTemp.createTemp('zarvan-build-bench-');
  try {
    final steps = <PipelineStepConfig>[];
    for (var i = 0; i < count; i++) {
      await File(
        '${root.path}/s$i.input',
      ).writeAsBytes(List<int>.filled(4096, i % 256));
      steps.add(
        PipelineStepConfig(
          id: 's$i',
          uses: 'benchmark.compile',
          inputs: ['s$i.input'],
          outputs: ['s$i.out'],
        ),
      );
    }
    final handler = _Compile();
    final runner = PipelineRunner(
      projectDirectory: root.path,
      handlers: [handler],
      cache: FilePipelineCache(projectDirectory: root.path),
    );
    final config = PipelineConfig(steps: steps);
    final results = <Map<String, Object?>>[];
    for (final phase in ['cold', 'unchanged', 'one-input-changed']) {
      if (phase == 'one-input-changed') {
        await File('${root.path}/s0.input').writeAsString('changed');
      }
      final before = handler.executions;
      final timer = Stopwatch()..start();
      final result = await runner.run(config);
      timer.stop();
      if (!result.succeeded) throw StateError('Benchmark build failed.');
      final executed = handler.executions - before;
      final expected = switch (phase) {
        'cold' => count,
        'unchanged' => 0,
        _ => 1,
      };
      if (executed != expected)
        throw StateError('Unexpected execution count: $executed');
      results.add({
        'phase': phase,
        'durationMs': timer.elapsedMilliseconds,
        'executed': executed,
        'restored': count - executed,
      });
    }
    stdout.writeln(
      jsonEncode({'version': 1, 'steps': count, 'results': results}),
    );
  } finally {
    await root.delete(recursive: true);
  }
}
