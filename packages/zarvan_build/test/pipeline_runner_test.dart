import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_build/zarvan_build.dart';

void main() {
  group('PipelineRunner', () {
    test('rejects duplicate IDs, missing dependencies and cycles', () async {
      final runner = PipelineRunner(handlers: [_Handler('task')]);
      expect(
        () => runner.run(
          PipelineConfig(
            steps: [
              PipelineStepConfig(id: 'same', uses: 'task'),
              PipelineStepConfig(id: 'same', uses: 'task'),
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => runner.run(
          PipelineConfig(
            steps: [
              PipelineStepConfig(
                id: 'one',
                uses: 'task',
                needs: const ['missing'],
              ),
            ],
          ),
        ),
        throwsFormatException,
      );
      expect(
        () => runner.run(
          PipelineConfig(
            steps: [
              PipelineStepConfig(id: 'one', uses: 'task', needs: const ['two']),
              PipelineStepConfig(id: 'two', uses: 'task', needs: const ['one']),
            ],
          ),
        ),
        throwsFormatException,
      );
    });

    test(
      'runs ready steps concurrently and passes direct dependency outputs',
      () async {
        var active = 0;
        var peak = 0;
        final started = <String>[];
        final runner = PipelineRunner(
          handlers: [
            _Handler('task', (context) async {
              started.add(context.step.id);
              active++;
              if (active > peak) peak = active;
              await Future<void>.delayed(const Duration(milliseconds: 20));
              active--;
              if (context.step.id == 'source') {
                return const StepResult(outputs: {'value': 'ready'});
              }
              if (context.step.id == 'dependent') {
                expect(context.dependencyOutputs['source']?['value'], 'ready');
              }
              return const StepResult();
            }),
          ],
        );
        final result = await runner.run(
          PipelineConfig(
            maxParallel: 2,
            steps: [
              PipelineStepConfig(id: 'source', uses: 'task'),
              PipelineStepConfig(id: 'parallel', uses: 'task'),
              PipelineStepConfig(
                id: 'dependent',
                uses: 'task',
                needs: const ['source'],
              ),
            ],
          ),
        );

        expect(result.succeeded, isTrue);
        expect(peak, 2);
        expect(
          started.indexOf('dependent'),
          greaterThan(started.indexOf('source')),
        );
      },
    );

    test(
      'continue policy runs independent work and blocks dependents',
      () async {
        final runner = PipelineRunner(
          handlers: [
            _Handler('task', (context) async {
              if (context.step.id == 'bad')
                throw StateError('expected failure');
              return const StepResult();
            }),
          ],
        );
        final result = await runner.run(
          PipelineConfig(
            maxParallel: 1,
            onFailure: FailurePolicy.continueOnError,
            steps: [
              PipelineStepConfig(id: 'bad', uses: 'task'),
              PipelineStepConfig(
                id: 'blocked',
                uses: 'task',
                needs: const ['bad'],
              ),
              PipelineStepConfig(id: 'independent', uses: 'task'),
            ],
          ),
        );

        expect(result.succeeded, isFalse);
        expect(result.steps['bad']!.state, PipelineStepState.failed);
        expect(result.steps['blocked']!.state, PipelineStepState.blocked);
        expect(result.steps['independent']!.state, PipelineStepState.succeeded);
      },
    );

    test('stop policy blocks pending work after the first failure', () async {
      final runner = PipelineRunner(
        handlers: [
          _Handler('task', (context) async {
            if (context.step.id == 'bad') throw StateError('expected failure');
            return const StepResult();
          }),
        ],
      );
      final result = await runner.run(
        PipelineConfig(
          maxParallel: 1,
          steps: [
            PipelineStepConfig(id: 'bad', uses: 'task'),
            PipelineStepConfig(id: 'pending', uses: 'task'),
          ],
        ),
      );

      expect(result.steps['pending']!.state, PipelineStepState.blocked);
    });

    test('publishes output metadata and persists JSONL run events', () async {
      final project = Directory.systemTemp.createTempSync(
        'zarvan_build_events_',
      );
      addTearDown(() => project.deleteSync(recursive: true));
      final eventsFile = File('${project.path}/.zarvan/build/events.jsonl');
      final output = File('${project.path}/build/result.txt');
      final events = <PipelineEvent>[];
      final runner = PipelineRunner(
        projectDirectory: project.path,
        eventLogFile: '.zarvan/build/events.jsonl',
        handlers: [
          _Handler('task', (context) async {
            output.parent.createSync(recursive: true);
            output.writeAsStringSync('artifact');
            context.reportProgress(0.5, 'halfway');
            return const StepResult();
          }),
        ],
      );
      final result = await runner.run(
        PipelineConfig(
          steps: [
            PipelineStepConfig(
              id: 'write',
              uses: 'task',
              outputs: const ['build/result.txt'],
            ),
          ],
        ),
        onEvent: events.add,
      );

      expect(result.succeeded, isTrue);
      final artifact = events.singleWhere(
        (event) => event.kind == PipelineEventKind.artifactPublished,
      );
      expect(artifact.artifactPath, 'build/result.txt');
      expect(artifact.artifactSize, 8);
      expect(artifact.artifactSha256, hasLength(64));
      final saved = eventsFile
          .readAsLinesSync()
          .map((line) => jsonDecode(line) as Map<String, dynamic>)
          .toList();
      expect(saved.first['kind'], 'pipelineStarted');
      expect(saved.last['kind'], 'pipelineSucceeded');
      expect(saved.last['overallProgress'], 1);
      expect(saved.every((event) => event['runId'] == result.runId), isTrue);
    });
  });

  group('FilePipelineCache', () {
    test(
      'restores outputs on a hit and rebuilds when an input changes',
      () async {
        final project = Directory.systemTemp.createTempSync(
          'zarvan_build_cache_',
        );
        addTearDown(() => project.deleteSync(recursive: true));
        final input = File('${project.path}/source.txt')
          ..writeAsStringSync('one');
        final output = File('${project.path}/build/result.txt');
        var calls = 0;
        final runner = PipelineRunner(
          projectDirectory: project.path,
          cache: FilePipelineCache(projectDirectory: project.path),
          handlers: [
            _Handler('task', (context) async {
              calls++;
              output.parent.createSync(recursive: true);
              output.writeAsStringSync(input.readAsStringSync());
              return const StepResult(outputs: {'answer': 42});
            }),
          ],
        );
        PipelineConfig config() => PipelineConfig(
          steps: [
            PipelineStepConfig(
              id: 'copy',
              uses: 'task',
              inputs: const ['source.txt'],
              outputs: const ['build/result.txt'],
            ),
          ],
        );

        await runner.run(config());
        expect(output.readAsStringSync(), 'one');
        output.writeAsStringSync('deleted by a later step');
        final secondEvents = <PipelineEvent>[];
        final second = await runner.run(config(), onEvent: secondEvents.add);
        expect(calls, 1);
        expect(output.readAsStringSync(), 'one');
        expect(second.steps['copy']!.outputs['answer'], 42);
        expect(
          secondEvents.any(
            (event) => event.kind == PipelineEventKind.stepCacheHit,
          ),
          isTrue,
        );

        input.writeAsStringSync('two');
        await runner.run(config());
        expect(calls, 2);
        expect(output.readAsStringSync(), 'two');
      },
    );
  });
}

class _Handler implements PipelineStepHandler {
  _Handler(this.type, [this.action]);

  @override
  final String type;

  final Future<StepResult> Function(PipelineStepContext context)? action;

  @override
  Future<StepResult> run(PipelineStepContext context) async =>
      action?.call(context) ?? const StepResult();
}
