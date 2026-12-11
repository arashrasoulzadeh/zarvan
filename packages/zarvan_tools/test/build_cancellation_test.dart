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
  test('cancellation blocks pending steps and waits for active work', () async {
    final token = PipelineCancellation();
    final started = Completer<void>();
    final allowExit = Completer<void>();
    final blocked = Completer<void>();
    final events = <PipelineEvent>[];
    final calls = <String>[];
    var finished = false;
    final future = PipelineRunner(
      handlers: [
        _Handler((context) async {
          calls.add(context.step.id);
          started.complete();
          await context.cancellation.whenCancelled;
          await allowExit.future;
          return const StepResult(outputs: {'shouldNotPublish': true});
        }),
      ],
    ).run(
      PipelineConfig(
        maxParallel: 2,
        steps: [
          PipelineStepConfig(id: 'active', uses: 'test', resources: ['sdk']),
          PipelineStepConfig(id: 'pending', uses: 'test', resources: ['sdk']),
        ],
      ),
      cancellation: token,
      onEvent: (event) {
        events.add(event);
        if (event.kind == PipelineEventKind.stepBlocked) blocked.complete();
      },
    ).then((result) {
      finished = true;
      return result;
    });

    await started.future;
    token.cancel();
    token.cancel();
    await blocked.future;
    expect(finished, isFalse);
    expect(calls, ['active']);
    allowExit.complete();
    final result = await future;
    expect(result.cancelled, isTrue);
    expect(result.succeeded, isFalse);
    expect(result.steps['active']!.error, isA<PipelineCancelledException>());
    expect(result.steps['active']!.outputs, isEmpty);
    expect(result.steps['pending']!.state, PipelineStepState.blocked);
    expect(events.last.kind, PipelineEventKind.pipelineFailed);
  });

  test('pre-cancelled runs never invoke handlers', () async {
    final token = PipelineCancellation()..cancel();
    final result = await PipelineRunner(
      handlers: [_Handler((_) async => throw StateError('must not run'))],
    ).run(
      PipelineConfig(steps: [PipelineStepConfig(id: 'a', uses: 'test')]),
      cancellation: token,
    );
    expect(result.cancelled, isTrue);
    expect(result.steps['a']!.state, PipelineStepState.blocked);
  });

  test('command cancellation terminates the direct child', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_cancel_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final script = File('${directory.path}/wait.dart');
    script.writeAsStringSync("""
import 'dart:io';
Future<void> main() async {
  stdout.writeln('ready');
  await stdout.flush();
  await Future<void>.delayed(const Duration(minutes: 2));
}
""");
    final token = PipelineCancellation();
    final result = await PipelineRunner(
      projectDirectory: directory.path,
      handlers: const [CommandStepHandler()],
    ).run(
      PipelineConfig(steps: [
        PipelineStepConfig(
          id: 'command',
          uses: 'command',
          options: {'command': Platform.resolvedExecutable, 'args': [script.path]},
        ),
      ]),
      cancellation: token,
      onEvent: (event) {
        if (event.kind == PipelineEventKind.stepLog && event.message == 'ready') {
          token.cancel();
        }
      },
    );
    expect(result.cancelled, isTrue);
    expect(result.steps['command']!.error, isA<PipelineCancelledException>());
    expect(result.succeeded, isFalse);
  }, timeout: const Timeout(Duration(seconds: 45)));
}
