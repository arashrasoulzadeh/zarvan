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
  test('retry succeeds before dependents start and holds exclusive resources', () async {
    final calls = <String>[];
    final events = <PipelineEvent>[];
    final result = await PipelineRunner(
      handlers: [
        _Handler((context) async {
          calls.add('${context.step.id}:${context.attempt}');
          if (context.step.id == 'retry' && context.attempt == 1) {
            context.reportProgress(0.7);
            throw StateError('transient');
          }
          if (context.step.id == 'dependent') {
            expect(context.dependencyOutputs['retry'], {'ready': true});
          }
          return const StepResult(outputs: {'ready': true});
        }),
      ],
    ).run(
      PipelineConfig(
        maxParallel: 2,
        steps: [
          PipelineStepConfig(
            id: 'retry', uses: 'test', resources: ['sdk'], maxAttempts: 2,
          ),
          PipelineStepConfig(id: 'locked', uses: 'test', resources: ['sdk']),
          PipelineStepConfig(id: 'dependent', uses: 'test', needs: ['retry']),
        ],
      ),
      onEvent: events.add,
    );
    expect(result.succeeded, isTrue);
    expect(calls, ['retry:1', 'retry:2', 'locked:1', 'dependent:1']);
    expect(events.where((e) => e.kind == PipelineEventKind.stepFailed), isEmpty);
    expect(events.any((e) => e.message?.contains('Attempt 1/2 failed') ?? false), isTrue);
    expect(events.any((e) => e.stepId == 'retry' && e.progress == 0), isTrue);
  });

  test('exhausted attempts apply failure policy and default does not retry', () async {
    final calls = <String>[];
    final result = await PipelineRunner(
      handlers: [
        _Handler((context) async {
          calls.add('${context.step.id}:${context.attempt}');
          throw StateError('failure ${context.attempt}');
        }),
      ],
    ).run(PipelineConfig(
      maxParallel: 1,
      onFailure: FailurePolicy.continueOnError,
      steps: [
        PipelineStepConfig(id: 'retry', uses: 'test', maxAttempts: 3),
        PipelineStepConfig(id: 'default', uses: 'test'),
        PipelineStepConfig(id: 'blocked', uses: 'test', needs: ['retry']),
      ],
    ));
    expect(calls, ['retry:1', 'retry:2', 'retry:3', 'default:1']);
    expect(result.steps['retry']!.error.toString(), contains('failure 3'));
    expect(result.steps['blocked']!.state, PipelineStepState.blocked);
    expect(result.succeeded, isFalse);
  });

  test('cancellation interrupts retry delay and prevents further attempts', () async {
    final token = PipelineCancellation();
    final retrying = Completer<void>();
    var attempts = 0;
    final future = PipelineRunner(
      handlers: [_Handler((_) async {
        attempts++;
        throw StateError('transient');
      })],
    ).run(
      PipelineConfig(steps: [
        PipelineStepConfig(
          id: 'a', uses: 'test', maxAttempts: 3,
          retryDelay: const Duration(minutes: 1),
        ),
      ]),
      cancellation: token,
      onEvent: (event) {
        if (event.message == 'Retrying step') retrying.complete();
      },
    );
    await retrying.future;
    token.cancel();
    final result = await future.timeout(const Duration(seconds: 5));
    expect(attempts, 1);
    expect(result.cancelled, isTrue);
    expect(result.steps['a']!.error, isA<PipelineCancelledException>());
  });

  test('timed out attempt can retry with a fresh cancellation token', () async {
    final tokens = <PipelineCancellation>[];
    final result = await PipelineRunner(
      handlers: [_Handler((context) async {
        tokens.add(context.cancellation);
        expect(context.cancellation.isCancelled, isFalse);
        if (context.attempt == 1) {
          await context.cancellation.whenCancelled;
          context.cancellation.throwIfCancelled();
        }
        return const StepResult();
      })],
    ).run(PipelineConfig(steps: [
      PipelineStepConfig(
        id: 'a', uses: 'test', maxAttempts: 2,
        timeout: const Duration(milliseconds: 100),
      ),
    ]));
    expect(result.succeeded, isTrue);
    expect(tokens, hasLength(2));
    expect(identical(tokens.first, tokens.last), isFalse);
    expect(tokens.first.isCancelled, isTrue);
    expect(tokens.last.isCancelled, isFalse);
  });

  test('retry configuration validates YAML and direct construction', () async {
    final parsed = PipelineConfig.fromYaml('''
pipeline:
  steps:
    a:
      uses: test
      maxAttempts: 3
      retryDelaySeconds: 2
''').steps.single;
    expect(parsed.maxAttempts, 3);
    expect(parsed.retryDelay, const Duration(seconds: 2));
    for (final entry in ['maxAttempts: 0', 'maxAttempts: 1.5', 'retryDelaySeconds: -1']) {
      expect(() => PipelineConfig.fromYaml('''
pipeline:
  steps:
    a:
      uses: test
      $entry
'''), throwsFormatException);
    }
    for (final step in [
      PipelineStepConfig(id: 'a', uses: 'test', maxAttempts: 0),
      PipelineStepConfig(id: 'a', uses: 'test', retryDelay: const Duration(seconds: -1)),
    ]) {
      await expectLater(
        PipelineRunner(handlers: [_Handler((_) async => throw StateError('must not run'))])
            .run(PipelineConfig(steps: [step])),
        throwsFormatException,
      );
    }
  });
}
