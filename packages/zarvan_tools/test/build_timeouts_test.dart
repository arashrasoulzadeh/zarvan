import 'dart:async';
import 'dart:io';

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
  test('timeout signals only its handler and holds resources until settlement', () async {
    final timedOut = Completer<void>();
    final allowExit = Completer<void>();
    final started = <String>[];
    final token = PipelineCancellation();
    final future = PipelineRunner(
      handlers: [
        _Handler((context) async {
          started.add(context.step.id);
          if (context.step.id == 'slow') {
            await context.cancellation.whenCancelled;
            timedOut.complete();
            await allowExit.future;
            return const StepResult(outputs: {'late': true});
          }
          return const StepResult();
        }),
      ],
    ).run(
      PipelineConfig(
        maxParallel: 2,
        onFailure: FailurePolicy.continueOnError,
        steps: [
          PipelineStepConfig(
            id: 'slow', uses: 'test', resources: ['sdk'],
            timeout: const Duration(milliseconds: 20),
          ),
          PipelineStepConfig(id: 'next', uses: 'test', resources: ['sdk']),
          PipelineStepConfig(id: 'independent', uses: 'test'),
          PipelineStepConfig(id: 'dependent', uses: 'test', needs: ['slow']),
        ],
      ),
      cancellation: token,
    );
    await timedOut.future;
    expect(started, ['slow', 'independent']);
    expect(token.isCancelled, isFalse);
    allowExit.complete();
    final result = await future;
    expect(result.cancelled, isFalse);
    expect(result.steps['slow']!.error, isA<TimeoutException>());
    expect(result.steps['slow']!.outputs, isEmpty);
    expect(result.steps['next']!.state, PipelineStepState.succeeded);
    expect(result.steps['dependent']!.state, PipelineStepState.blocked);
    expect(started, ['slow', 'independent', 'next']);
  });

  test('run cancellation propagates to a handler with a timeout', () async {
    final token = PipelineCancellation();
    final started = Completer<void>();
    final future = PipelineRunner(
      handlers: [
        _Handler((context) async {
          started.complete();
          await context.cancellation.whenCancelled;
          context.cancellation.throwIfCancelled();
          return const StepResult();
        }),
      ],
    ).run(
      PipelineConfig(steps: [
        PipelineStepConfig(id: 'a', uses: 'test', timeout: const Duration(minutes: 1)),
      ]),
      cancellation: token,
    );
    await started.future;
    token.cancel();
    final result = await future;
    expect(result.cancelled, isTrue);
    expect(result.steps['a']!.error, isA<PipelineCancelledException>());
  });

  test('timeout configuration is validated before execution', () async {
    final config = PipelineConfig.fromYaml('''
pipeline:
  steps:
    a:
      uses: test
      timeoutSeconds: 30
''');
    expect(config.steps.single.timeout, const Duration(seconds: 30));
    for (final value in ['0', '-1', '1.5', 'bad']) {
      expect(
        () => PipelineConfig.fromYaml('''
pipeline:
  steps:
    a:
      uses: test
      timeoutSeconds: $value
'''),
        throwsFormatException,
      );
    }
    await expectLater(
      PipelineRunner(handlers: [_Handler((_) async => throw StateError('must not run'))])
          .run(PipelineConfig(steps: [
        PipelineStepConfig(id: 'a', uses: 'test', timeout: Duration.zero),
      ])),
      throwsFormatException,
    );
  });

  test('command timeout terminates its direct child', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_timeout_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final script = File('${directory.path}/wait.dart');
    script.writeAsStringSync("""
Future<void> main() async {
  await Future<void>.delayed(const Duration(minutes: 2));
}
""");
    final result = await PipelineRunner(
      projectDirectory: directory.path,
      handlers: const [CommandStepHandler()],
    ).run(PipelineConfig(steps: [
      PipelineStepConfig(
        id: 'command',
        uses: 'command',
        timeout: const Duration(seconds: 1),
        options: {'command': Platform.resolvedExecutable, 'args': [script.path]},
      ),
    ]));
    expect(result.cancelled, isFalse);
    expect(result.steps['command']!.error, isA<TimeoutException>());
  }, timeout: const Timeout(Duration(seconds: 45)));
}
