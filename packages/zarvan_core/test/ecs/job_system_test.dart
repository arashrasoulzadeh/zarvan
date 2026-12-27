import 'dart:async';

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

class _SquareJob extends Job<int, int> {
  @override
  int run(int input) => input * input;
}

class _ThrowingJob extends Job<String, int> {
  @override
  int run(String input) => throw ArgumentError(input);
}

class _SlowJob extends Job<int, int> {
  @override
  int run(int input) {
    final end = DateTime.now().add(Duration(milliseconds: input));
    while (DateTime.now().isBefore(end)) {}
    return input;
  }
}

void main() {
  test('JobResult exposes success and failure states', () {
    final ok = JobResult.success(1, 42);
    expect(ok.isSuccess, isTrue);
    expect(ok.jobId, 1);
    expect(ok.output, 42);
    expect(ok.error, isNull);

    final err = JobResult<int>.failure(2, StateError('fail'), StackTrace.empty);
    expect(err.isSuccess, isFalse);
    expect(err.output, isNull);
    expect(err.error, isA<StateError>());
  });

  test('dispatches jobs across workers and preserves batch order', () async {
    final jobs = JobSystem(workerCount: 2);
    addTearDown(jobs.shutdown);

    // Concurrent start() calls share the same spawn future.
    await Future.wait([jobs.start(), jobs.start()]);

    expect(await jobs.dispatch(_SquareJob(), 7), 49);
    expect(
      await jobs.dispatchBatch(_SquareJob(), [1, 2, 3, 4, 5]),
      [1, 4, 9, 16, 25],
    );
  });

  test('propagates job errors back to the caller', () async {
    final jobs = JobSystem(workerCount: 1);
    addTearDown(jobs.shutdown);

    await expectLater(
      jobs.dispatch(_ThrowingJob(), 'bad payload'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('shutdown fails in-flight jobs and allows restarting', () async {
    final jobs = JobSystem(workerCount: 1);
    await jobs.start();

    final inflight = jobs.dispatch(_SlowJob(), 200);
    // Yield so the job is queued and registered in _pendingJobs.
    await Future<void>.delayed(const Duration(milliseconds: 10));
    jobs.shutdown();

    await expectLater(inflight, throwsA(isA<StateError>()));

    // Restarting via dispatch() spawns a fresh worker.
    expect(await jobs.dispatch(_SquareJob(), 9), 81);
    jobs.shutdown();
  });

  test('shutdown during startup aborts cleanly without leaving workers', () async {
    final jobs = JobSystem(workerCount: 2);
    final dispatchFuture = jobs.dispatch(_SquareJob(), 3);
    jobs.shutdown();

    await expectLater(dispatchFuture, throwsA(isA<StateError>()));
  });
}
