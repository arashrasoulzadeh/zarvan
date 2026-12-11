import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    if (context.step.id == 'fail') throw StateError('failed');
    File('${context.projectDirectory}/game.bin').writeAsStringSync('game');
    return const StepResult();
  }
}

void main() {
  test('reads completed and failed runs with step and artifact metadata', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_history_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final runner = PipelineRunner(
      projectDirectory: directory.path,
      handlers: [_Handler()],
      eventLogFile: 'runs.jsonl',
    );
    await runner.run(PipelineConfig(steps: [
      PipelineStepConfig(id: 'build', uses: 'test', outputs: ['game.bin']),
    ]), runId: 'good');
    await runner.run(PipelineConfig(steps: [
      PipelineStepConfig(id: 'fail', uses: 'test'),
      PipelineStepConfig(id: 'blocked', uses: 'test', needs: ['fail']),
    ]), runId: 'bad');
    final file = File('${directory.path}/runs.jsonl');
    final before = file.readAsStringSync();
    final history = await PipelineHistory.read(file);
    expect(history.runs.map((run) => run.runId), ['bad', 'good']);
    expect(history.invalidLines, isEmpty);
    final good = history.find('good')!;
    expect(good.status, PipelineHistoryStatus.succeeded);
    expect(good.steps, {'build': PipelineStepState.succeeded});
    expect(good.artifacts.single.path, 'game.bin');
    expect(good.startedAt, isNotNull);
    expect(good.finishedAt, isNotNull);
    expect(good.toJson().containsKey('events'), isFalse);
    expect(good.toJson(includeEvents: true)['events'], hasLength(good.events.length));
    final bad = history.find('bad')!;
    expect(bad.status, PipelineHistoryStatus.failed);
    expect(bad.steps, {
      'fail': PipelineStepState.failed,
      'blocked': PipelineStepState.blocked,
    });
    expect(history.find('../unknown'), isNull);
    expect(file.readAsStringSync(), before);
  });

  test('legacy interleaved runs and malformed lines preserve incomplete status', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_history_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/runs.jsonl');
    String event(String id, String kind, [String? step]) => jsonEncode({
      'runId': id, 'kind': kind, 'stepId': step,
      'timestamp': '2026-12-01T00:00:00Z',
    });
    file.writeAsStringSync([
      event('a', 'pipelineStarted'),
      event('b', 'pipelineStarted'),
      event('a', 'stepStarted', 'compile'),
      '{broken',
      event('b', 'pipelineSucceeded'),
      event('', 'pipelineSucceeded'),
      '',
      '{"version":99}',
    ].join('\n'));
    final history = await PipelineHistory.read(file);
    expect(history.invalidLines, [4, 6, 8]);
    expect(history.find('a')!.status, PipelineHistoryStatus.incomplete);
    expect(history.find('a')!.finishedAt, isNull);
    expect(history.find('a')!.steps, {'compile': PipelineStepState.running});
    expect(history.find('b')!.status, PipelineHistoryStatus.succeeded);
  });

  test('missing log is empty and does not create files', () async {
    final directory = Directory.systemTemp.createTempSync('zarvan_history_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/missing/runs.jsonl');
    final history = await PipelineHistory.read(file);
    expect(history.runs, isEmpty);
    expect(history.invalidLines, isEmpty);
    expect(directory.listSync(), isEmpty);
  });
}
