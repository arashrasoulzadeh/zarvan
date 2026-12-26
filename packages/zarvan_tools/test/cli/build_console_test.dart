import 'dart:io';

import 'package:test/test.dart';
import 'package:zarvan_tools/build.dart';
import 'package:zarvan_tools/src/cli/build_console.dart';

void main() {
  PipelineEvent event(
    PipelineEventKind kind, {
    String? step,
    String? message,
    PipelineLogStream? stream,
    double? progress,
  }) => PipelineEvent(
    kind: kind,
    runId: 'run-1',
    sequence: 3,
    stepId: step,
    timestamp: DateTime.utc(2026, 12, 26),
    message: message,
    stream: stream,
    overallProgress: progress,
  );

  test('pipes produce stable records without terminal controls', () {
    final out = _Stream(false);
    final err = _Stream(false);
    final console = BuildConsole(output: out, errors: err, environment: {});
    console.write(
      event(
        PipelineEventKind.stepLog,
        step: 'compile',
        message: '\x1B[31mfailed\x1B[0m\rnext',
        stream: PipelineLogStream.stderr,
      ),
    );
    expect(out.text, isEmpty);
    expect(err.text, contains('event="stepLog"'));
    expect(err.text, contains('run="run-1"'));
    expect(err.text, contains('seq=3'));
    expect(err.text, contains('step="compile"'));
    expect(err.text, contains('stream="stderr"'));
    expect(err.text, contains('message="failed next"'));
    expect(err.text, isNot(contains('\x1B')));
    expect(err.text, isNot(contains('\r')));
    expect(err.text, endsWith('\n'));
  });

  test('TTY shows progress and clears it after parallel steps', () {
    final out = _Stream(true);
    final err = _Stream(false);
    final console = BuildConsole(
      output: out,
      errors: err,
      ascii: true,
      environment: {},
    );
    console.write(event(PipelineEventKind.pipelineStarted));
    console.write(
      event(PipelineEventKind.stepStarted, step: 'a', progress: 0.1),
    );
    console.write(
      event(PipelineEventKind.stepStarted, step: 'b', progress: 0.2),
    );
    console.write(
      event(
        PipelineEventKind.stepLog,
        step: 'b',
        message: 'problem',
        stream: PipelineLogStream.stderr,
      ),
    );
    expect(out.text, contains('\r\x1B[2K'));
    expect(out.text, contains('(+1 running)'));
    expect(out.text, contains('#'));
    expect(out.text, isNot(contains('━')));
    expect(err.text, contains('problem'));
    expect(err.text, isNot(contains('\x1B')));
    console.close();
  });

  test(
    'color and cursor controls respect terminal and environment settings',
    () {
      for (final env in [
        {'NO_COLOR': ''},
        {'CI': 'true'},
        {'TERM': 'dumb'},
      ]) {
        final out = _Stream(true);
        final console = BuildConsole(
          output: out,
          errors: _Stream(true),
          environment: env,
        );
        console.write(event(PipelineEventKind.pipelineStarted));
        expect(out.text, isNot(contains('\x1B[')));
      }
      final out = _Stream(true);
      final err = _Stream(false);
      final console = BuildConsole(
        mode: 'pretty',
        output: out,
        errors: err,
        environment: {'CI': 'true'},
      );
      console.write(
        event(PipelineEventKind.stepFailed, step: 'a', message: 'bad'),
      );
      expect(err.text, contains('bad'));
      expect(err.text, isNot(contains('\x1B')));
      console.close();
    },
  );

  test('explicit plain mode and summary remain line-oriented on a TTY', () {
    final out = _Stream(true);
    final console = BuildConsole(
      mode: 'plain',
      output: out,
      errors: _Stream(true),
      environment: {},
    );
    console.write(event(PipelineEventKind.stepSucceeded, step: 'a'));
    console.finish(
      const PipelineResult(
        runId: 'run-1',
        steps: {
          'a': PipelineStepResult(
            stepId: 'a',
            state: PipelineStepState.succeeded,
          ),
        },
      ),
    );
    expect(out.text, contains('event=summary run="run-1" status=succeeded'));
    expect(out.text, isNot(contains('\x1B')));
  });
}

class _Stream implements Stdout {
  _Stream(this.hasTerminal);

  @override
  final bool hasTerminal;

  @override
  int get terminalColumns => 100;

  final _buffer = StringBuffer();
  String get text => _buffer.toString();

  @override
  void write(Object? object) => _buffer.write(object);

  @override
  void writeln([Object? object = '']) => _buffer.writeln(object);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}
