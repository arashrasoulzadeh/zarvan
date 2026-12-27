import 'dart:async';
import 'dart:isolate';


/// A job that can be executed in a background isolate.
/// Jobs must be stateless and contain all data needed for execution.
abstract class Job<Input, Output> {
  /// Runs the job and returns the result.
  Output run(Input input);
}

/// Result of a job execution, sent back from the worker isolate.
class JobResult<Output> {
  final int jobId;
  final Output? output;
  final Object? error;
  final StackTrace? stackTrace;

  JobResult.success(this.jobId, this.output) : error = null, stackTrace = null;
  JobResult.failure(this.jobId, this.error, this.stackTrace) : output = null;

  bool get isSuccess => error == null;
}

/// Message sent to worker isolates.
class WorkerMessage<Input> {
  final int jobId;
  final Job<Input, dynamic> job;
  final Input input;
  final SendPort replyPort;

  WorkerMessage(this.jobId, this.job, this.input, this.replyPort);
}

/// Chunked batch message sent once per worker instead of once per input item.
class _BatchWorkerMessage<Input> {
  final int jobId;
  final Job<Input, dynamic> job;
  final List<Input> inputs;
  final SendPort replyPort;

  _BatchWorkerMessage(this.jobId, this.job, this.inputs, this.replyPort);
}

/// A simple job queue that distributes work across multiple worker isolates.
/// Designed for CPU-intensive tasks like collision broadphase, pathfinding, etc.
class JobSystem {
  final int workerCount;
  final List<Isolate> _workers = [];
  final List<SendPort> _workerPorts = [];
  final Map<int, Completer<JobResult>> _pendingJobs = {};
  ReceivePort? _replyPort;
  int _nextJobId = 0;
  int _currentWorker = 0;

  JobSystem({this.workerCount = 3});

  Future<void>? _starting;

  /// Starts the worker isolates. Safe to call repeatedly or concurrently: every caller gets the
  /// same in-progress start, so a [dispatchBatch] issued before the workers are up waits for
  /// them instead of finding none.
  Future<void> start() => _starting ??= _spawnWorkers();

  /// Bumped by [shutdown]. A start that finds it changed has been shut down mid-way and must
  /// not leave workers behind.
  int _generation = 0;

  Future<void> _spawnWorkers() async {
    final generation = _generation;
    final sharedReply = ReceivePort();
    sharedReply.listen((message) {
      if (message is JobResult) {
        final completer = _pendingJobs.remove(message.jobId);
        if (completer != null && !completer.isCompleted) {
          completer.complete(message);
        }
      }
    });
    _replyPort = sharedReply;

    for (int i = 0; i < workerCount; i++) {
      final receivePort = ReceivePort();
      final isolate = await Isolate.spawn(_workerEntry, receivePort.sendPort);
      if (generation != _generation) {
        isolate.kill(priority: Isolate.immediate);
        receivePort.close();
        return;
      }
      _workers.add(isolate);

      final sendPort = await receivePort.first as SendPort;
      if (generation != _generation) {
        isolate.kill(priority: Isolate.immediate);
        _workers.remove(isolate);
        return;
      }
      _workerPorts.add(sendPort);
    }
  }

  /// Entry point for worker isolates.
  static void _workerEntry(SendPort mainPort) {
    final port = ReceivePort();
    mainPort.send(port.sendPort);

    port.listen((message) {
      if (message is WorkerMessage) {
        try {
          final result = message.job.run(message.input);
          message.replyPort.send(JobResult.success(message.jobId, result));
        } catch (e, st) {
          message.replyPort.send(JobResult.failure(message.jobId, e, st));
        }
      } else if (message is _BatchWorkerMessage) {
        try {
          final inputs = message.inputs;
          final outputs = List<dynamic>.filled(inputs.length, null);
          for (var i = 0; i < inputs.length; i++) {
            outputs[i] = message.job.run(inputs[i]);
          }
          message.replyPort.send(JobResult.success(message.jobId, outputs));
        } catch (e, st) {
          message.replyPort.send(JobResult.failure(message.jobId, e, st));
        }
      }
    });
  }

  /// Dispatches a job to a worker and returns a future that completes with the result.
  Future<Output> dispatch<Input, Output>(
    Job<Input, Output> job,
    Input input,
  ) async {
    await start();
    final replyPort = _replyPort;
    if (_workerPorts.isEmpty || replyPort == null) {
      // shutdown() ran while this dispatch was waiting for the workers.
      throw StateError('JobSystem was shut down');
    }

    final jobId = _nextJobId++;
    final completer = Completer<JobResult>();
    _pendingJobs[jobId] = completer;

    // Round-robin worker selection
    final workerPort = _workerPorts[_currentWorker];
    _currentWorker = (_currentWorker + 1) % _workerPorts.length;

    workerPort.send(WorkerMessage(jobId, job, input, replyPort.sendPort));

    final result = await completer.future;

    if (!result.isSuccess) {
      throw result.error!;
    }
    return result.output as Output;
  }

  /// Dispatches multiple jobs of the same type across workers in chunks (at
  /// most one message per worker) and returns results in exact input order.
  Future<List<Output>> dispatchBatch<Input, Output>(
    Job<Input, Output> job,
    List<Input> inputs,
  ) async {
    final total = inputs.length;
    if (total == 0) return <Output>[];
    if (total == 1) return <Output>[await dispatch(job, inputs[0])];

    await start();
    final replyPort = _replyPort;
    final workerCount = _workerPorts.length;
    if (workerCount == 0 || replyPort == null) {
      throw StateError('JobSystem was shut down');
    }

    final chunks = total < workerCount ? total : workerCount;
    final baseSize = total ~/ chunks;
    final remainder = total % chunks;
    final futures = <Future<JobResult>>[];
    final starts = <int>[];
    var offset = 0;

    for (var c = 0; c < chunks; c++) {
      final size = baseSize + (c < remainder ? 1 : 0);
      final end = offset + size;
      starts.add(offset);
      final jobId = _nextJobId++;
      final completer = Completer<JobResult>();
      _pendingJobs[jobId] = completer;

      final workerPort = _workerPorts[_currentWorker];
      _currentWorker = (_currentWorker + 1) % workerCount;
      workerPort.send(
        _BatchWorkerMessage(
          jobId,
          job,
          inputs.sublist(offset, end),
          replyPort.sendPort,
        ),
      );
      futures.add(completer.future);
      offset = end;
    }

    final chunkResults = await Future.wait(futures);
    final results = List<Output?>.filled(total, null);
    for (var c = 0; c < chunkResults.length; c++) {
      final res = chunkResults[c];
      if (!res.isSuccess) throw res.error!;
      final list = res.output as List;
      final start = starts[c];
      for (var i = 0; i < list.length; i++) {
        results[start + i] = list[i] as Output;
      }
    }
    return results.cast<Output>();
  }

  /// Shuts down all worker isolates. Jobs still in flight fail with a [StateError] rather than
  /// waiting forever for a worker that no longer exists. Can be followed by [start] (or just
  /// another [dispatch]) to bring up fresh workers.
  void shutdown() {
    _generation++;
    for (final pending in _pendingJobs.values.toList()) {
      if (!pending.isCompleted) {
        pending.complete(
          JobResult.failure(-1, StateError('JobSystem was shut down'), null),
        );
      }
    }
    _pendingJobs.clear();
    for (final worker in _workers) {
      worker.kill(priority: Isolate.immediate);
    }
    _workers.clear();
    _replyPort?.close();
    _replyPort = null;
    _workerPorts.clear();
    _starting = null;
  }
}
