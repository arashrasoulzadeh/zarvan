import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';

class _Handler implements PipelineStepHandler {
  final calls = <String>[];
  @override
  String get type => 'test';

  @override
  Future<StepResult> run(PipelineStepContext context) async {
    calls.add(context.step.id);
    File('${context.projectDirectory}/${context.step.id}.out')
        .writeAsStringSync('output-${context.step.id}');
    return const StepResult();
  }
}

void main() {
  test('target closure and forced downstream rebuild preserve unrelated cache', () async {
    final dir = Directory.systemTemp.createTempSync('zarvan_cache_controls_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/source').writeAsStringSync('source');
    final handler = _Handler();
    final runner = PipelineRunner(
      projectDirectory: dir.path,
      handlers: [handler],
      cache: FilePipelineCache(projectDirectory: dir.path),
    );
    PipelineStepConfig step(String id, [List<String> needs = const []]) =>
        PipelineStepConfig(id: id, uses: 'test', needs: needs,
            inputs: ['source'], outputs: ['$id.out']);
    final config = PipelineConfig(maxParallel: 1, steps: [
      step('a'), step('b', ['a']), step('c', ['b']), step('other'),
    ]);
    expect((await runner.run(config)).succeeded, isTrue);
    handler.calls.clear();
    expect((await runner.run(config)).succeeded, isTrue);
    expect(handler.calls, isEmpty);
    final events = <PipelineEvent>[];
    expect((await runner.run(config, rerunSteps: {'a'}, onEvent: events.add)).succeeded, isTrue);
    expect(handler.calls, ['a', 'b', 'c']);
    expect(events.where((e) => e.kind == PipelineEventKind.stepCacheHit)
        .map((e) => e.stepId), ['other']);
    expect(events.where((e) => e.message?.startsWith('Cache bypassed:') ?? false),
        hasLength(3));
    handler.calls.clear();
    final targeted = await runner.run(config, targets: {'b'}, useCache: false);
    expect(targeted.steps.keys, ['a', 'b']);
    expect(handler.calls, ['a', 'b']);
    expect(runner.inspect(config, targets: {'b'}).batches, [['a'], ['b']]);
    await expectLater(runner.run(config, targets: {'b'}, rerunSteps: {'other'}),
        throwsFormatException);
    expect(() => runner.inspect(config, targets: {'missing'}), throwsFormatException);
  });

  test('no-cache run never creates a cache and a miss is reported', () async {
    final dir = Directory.systemTemp.createTempSync('zarvan_cache_disabled_');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/source').writeAsStringSync('source');
    final runner = PipelineRunner(
      projectDirectory: dir.path,
      handlers: [_Handler()],
      cache: FilePipelineCache(projectDirectory: dir.path),
    );
    final config = PipelineConfig(steps: [
      PipelineStepConfig(id: 'a', uses: 'test', inputs: ['source'], outputs: ['a.out']),
    ]);
    expect((await runner.run(config, useCache: false)).succeeded, isTrue);
    expect(Directory('${dir.path}/.zarvan').existsSync(), isFalse);
    final events = <PipelineEvent>[];
    expect((await runner.run(config, onEvent: events.add)).succeeded, isTrue);
    expect(events.any((e) => e.message?.startsWith('Cache miss:') ?? false), isTrue);
  });
}
