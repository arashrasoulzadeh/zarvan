import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async =>
      throw StateError('Inspection must never execute a handler.');
}

void main() {
  test('inspection resolves parallel batches and policies without side effects', () {
    final directory = Directory.systemTemp.createTempSync('zarvan_inspect_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final runner = PipelineRunner(
      projectDirectory: directory.path,
      handlers: [_Handler()],
      cache: FilePipelineCache(projectDirectory: directory.path),
      eventLogFile: 'events.jsonl',
    );
    final config = PipelineConfig(
      maxParallel: 2,
      onFailure: FailurePolicy.continueOnError,
      steps: [
        PipelineStepConfig(id: 'last', uses: 'test', needs: ['b', 'c']),
        PipelineStepConfig(id: 'a', uses: 'test', resources: ['sdk']),
        PipelineStepConfig(id: 'b', uses: 'test', resources: ['sdk']),
        PipelineStepConfig(
          id: 'c', uses: 'test', needs: ['a'],
          onFailure: FailurePolicy.stop,
          timeout: const Duration(seconds: 5),
          maxAttempts: 2,
          retryDelay: const Duration(seconds: 1),
          options: {'secret': 'must-not-appear'},
        ),
        PipelineStepConfig(id: 'd', uses: 'test'),
      ],
    );
    final plan = runner.inspect(config);
    expect(plan.batches, [['a', 'd'], ['b', 'c'], ['last']]);
    expect(() => plan.batches.first.add('x'), throwsUnsupportedError);
    final json = plan.toJson();
    expect(json['maxParallel'], 2);
    final steps = json['steps'] as List;
    expect(steps[0]['onFailure'], 'continue');
    expect(steps[3]['onFailure'], 'stop');
    expect(steps[3]['timeoutMilliseconds'], 5000);
    expect(steps[3]['maxAttempts'], 2);
    expect(steps[3]['retryDelayMilliseconds'], 1000);
    expect(steps[3].containsKey('options'), isFalse);
    expect(directory.listSync(), isEmpty);
  });

  test('inspection uses execution validation for invalid graphs', () {
    final runner = PipelineRunner(handlers: [_Handler()]);
    for (final steps in [
      [PipelineStepConfig(id: 'x', uses: 'unknown')],
      [PipelineStepConfig(id: 'x', uses: 'test', needs: ['missing'])],
      [
        PipelineStepConfig(id: 'x', uses: 'test', needs: ['y']),
        PipelineStepConfig(id: 'y', uses: 'test', needs: ['x']),
      ],
      [PipelineStepConfig(id: 'x', uses: 'test', resources: ['sdk', 'sdk'])],
    ]) {
      expect(() => runner.inspect(PipelineConfig(steps: steps)),
          throwsFormatException);
    }
    expect(runner.inspect(PipelineConfig(steps: [])).batches, isEmpty);
  });
}
