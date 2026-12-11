import 'dart:async';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  _Handler(this.execute);

  final Future<StepResult> Function(PipelineStepContext) execute;

  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) => execute(context);
}

void main() {
  test('exclusive resources serialize conflicts but not independent steps',
      () async {
    final config = PipelineConfig.fromYaml('''
version: 1
pipeline:
  maxParallel: 3
  steps:
    first:
      uses: test
      resources: [compiler, signing]
    second:
      uses: test
      resources: [signing]
    independent:
      uses: test
      resources: [atlas]
    last:
      uses: test
      needs: [second]
      resources: [compiler]
''');
    final started = <String>[];
    final independentStarted = Completer<void>();
    final allowFirst = Completer<void>();
    final held = <String>{};
    final result = PipelineRunner(
      handlers: [
        _Handler((context) async {
          final step = context.step;
          expect(step.resources.any(held.contains), isFalse);
          held.addAll(step.resources);
          started.add(step.id);
          try {
            if (step.id == 'first') await allowFirst.future;
            if (step.id == 'independent') independentStarted.complete();
            return const StepResult();
          } finally {
            held.removeAll(step.resources);
          }
        }),
      ],
    ).run(config);

    await independentStarted.future;
    expect(started, ['first', 'independent']);
    allowFirst.complete();
    expect((await result).succeeded, isTrue);
    expect(started, ['first', 'independent', 'second', 'last']);
    expect(held, isEmpty);
  });

  test('failed step releases its resources under continue policy', () async {
    final started = <String>[];
    final runner = PipelineRunner(
      handlers: [
        _Handler((context) async {
          started.add(context.step.id);
          if (context.step.id == 'fail') throw StateError('failed');
          return const StepResult();
        }),
      ],
    );
    final result = await runner.run(
      PipelineConfig(
        onFailure: FailurePolicy.continueOnError,
        steps: [
          PipelineStepConfig(id: 'fail', uses: 'test', resources: ['sdk']),
          PipelineStepConfig(id: 'next', uses: 'test', resources: ['sdk']),
          PipelineStepConfig(id: 'blocked', uses: 'test', needs: ['fail']),
        ],
      ),
    );
    expect(started, ['fail', 'next']);
    expect(result.steps['fail']!.state, PipelineStepState.failed);
    expect(result.steps['next']!.state, PipelineStepState.succeeded);
    expect(result.steps['blocked']!.state, PipelineStepState.blocked);
  });

  test('invalid resource declarations fail before execution', () async {
    final runner = PipelineRunner(
      handlers: [_Handler((_) async => throw StateError('must not run'))],
    );
    for (final resources in [
      [''],
      [' sdk'],
      ['sdk', 'sdk'],
    ]) {
      await expectLater(
        runner.run(PipelineConfig(steps: [
          PipelineStepConfig(id: 'invalid', uses: 'test', resources: resources),
        ])),
        throwsFormatException,
      );
    }
    expect(
      () => PipelineConfig.fromYaml('''
pipeline:
  steps:
    invalid:
      uses: test
      resources: sdk
'''),
      throwsFormatException,
    );
  });
}
