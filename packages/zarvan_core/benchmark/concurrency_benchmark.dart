import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

import '_bench_env.dart';

class _EchoDoubleListJob implements Job<List<double>, double> {
  @override
  double run(List<double> input) {
    var s = 0.0;
    for (var i = 0; i < input.length; i++) {
      s += input[i];
    }
    return s;
  }
}

class _TransferableSumJob implements Job<TransferableTypedData, double> {
  @override
  double run(TransferableTypedData input) {
    final data = input.materialize().asFloat64List();
    var s = 0.0;
    for (var i = 0; i < data.length; i++) {
      s += data[i];
    }
    return s;
  }
}

class _NoopJob implements Job<int, int> {
  @override
  int run(int input) => input + 1;
}

List<CollisionEntity> _makeCollisionEntities(int n, int seed) {
  final cols = math.sqrt(n).ceil();
  final rng = WorldRandom(seed);
  return [
    for (var i = 0; i < n; i++)
      CollisionEntity(
        id: i + 1,
        x: 32.0 + (i % cols) * 10.0 + rng.nextDouble() * 2.0,
        y: 32.0 + (i ~/ cols) * 10.0 + rng.nextDouble() * 2.0,
        radius: 4.0,
        collisionGroup: 1,
        collisionMask: 0xFFFFFFFF,
        pushable: true,
      ),
  ];
}

PathfindingInput _makePathInput(int g, int seed) {
  final grid = [for (var r = 0; r < g; r++) List<int>.filled(g, 0)];
  final rng = WorldRandom(seed);
  for (var r = 1; r < g - 1; r++) {
    for (var c = 1; c < g - 1; c++) {
      if (r % 2 == 1 && c % 2 == 1 && rng.nextDouble() < 0.65) {
        grid[r][c] = 1;
      }
    }
  }
  return PathfindingInput(
    startX: 8,
    startY: 8,
    goalX: (g - 1) * 16.0 + 8,
    goalY: (g - 1) * 16.0 + 8,
    grid: grid,
    tileWidth: 16,
    tileHeight: 16,
  );
}

Future<void> main(List<String> args) async {
  final cli = BenchCliArgs.parse(args);
  final env = captureDartEnvironment();
  final results = <BenchmarkCaseResult>[];

  // 1. Short-lived Isolate.run startup + round-trip vs long-lived JobSystem dispatch
  results.add(
    await runAsyncBenchmarkCase(
      id: 'concurrency.isolate_run.noop',
      suite: 'concurrency',
      name: 'Isolate.run short-lived spawn+return (noop)',
      seed: cli.seed,
      warmupIterations: 2,
      measuredIterations: cli.isSmoke ? 5 : 15,
      unit: 'ms/spawn',
      body: () async {
        final v = await Isolate.run(() => 42 + 1);
        if (v != 43) throw StateError('unexpected');
      },
    ),
  );

  {
    final jobs = JobSystem(workerCount: 2);
    await jobs.start();
    results.add(
      await runAsyncBenchmarkCase(
        id: 'concurrency.job_system.noop_dispatch',
        suite: 'concurrency',
        name: 'JobSystem long-lived worker dispatch (noop)',
        seed: cli.seed,
        warmupIterations: 5,
        measuredIterations: cli.isSmoke ? 15 : 50,
        unit: 'ms/dispatch',
        body: () async {
          final v = await jobs.dispatch(_NoopJob(), 42);
          if (v != 43) throw StateError('unexpected');
        },
        teardown: () async => jobs.shutdown(),
      ),
    );
  }

  // 2. Message passing: copied List<double> vs TransferableTypedData
  final payloadDoubles = cli.isSmoke ? const [8192, 131072] : const [128, 8192, 131072, 524288];
  {
    final jobs = JobSystem(workerCount: 2);
    await jobs.start();
    for (final len in payloadDoubles) {
      final bytes = len * 8;
      final label = bytes >= 1024 * 1024
          ? '${(bytes / (1024 * 1024)).toStringAsFixed(1)}MB'
          : '${(bytes / 1024).toStringAsFixed(0)}KB';
      final list = List<double>.generate(len, (i) => i * 0.25);

      results.add(
        await runAsyncBenchmarkCase(
          id: 'concurrency.transfer.copied_list.$label',
          suite: 'concurrency',
          name: 'JobSystem copied List<double> ($label)',
          seed: cli.seed,
          warmupIterations: 2,
          measuredIterations: cli.isSmoke ? 5 : 15,
          unit: 'ms/dispatch',
          body: () async {
            await jobs.dispatch(_EchoDoubleListJob(), list);
          },
          extraMetricsProvider: () => {'payloadBytes': bytes},
        ),
      );

      results.add(
        await runAsyncBenchmarkCase(
          id: 'concurrency.transfer.transferable.$label',
          suite: 'concurrency',
          name: 'JobSystem TransferableTypedData ($label)',
          seed: cli.seed,
          warmupIterations: 2,
          measuredIterations: cli.isSmoke ? 5 : 15,
          unit: 'ms/dispatch',
          body: () async {
            final buf = Float64List(len);
            for (var i = 0; i < len; i++) {
              buf[i] = i * 0.25;
            }
            final ttd = TransferableTypedData.fromList([buf]);
            await jobs.dispatch(_TransferableSumJob(), ttd);
          },
          extraMetricsProvider: () => {'payloadBytes': bytes},
        ),
      );
    }
    jobs.shutdown();
  }

  // 3. Parallel Pathfinding batch crossover: main thread vs JobSystem (2 & 4 workers)
  final batchSizes = cli.isSmoke ? const [4, 8] : const [4, 16, 32];
  for (final batch in batchSizes) {
    final inputs = [
      for (var i = 0; i < batch; i++) _makePathInput(32, cli.seed + i),
    ];
    final job = PathfindingJob();
    List<List<int>>? seqSig;

    results.add(
      runBenchmarkCase(
        id: 'concurrency.pathfinding.sequential.b$batch',
        suite: 'concurrency',
        name: 'PathfindingJob batch=$batch (main thread sequential)',
        entityCount: batch,
        seed: cli.seed,
        warmupIterations: 1,
        measuredIterations: cli.isSmoke ? 3 : 8,
        opsPerSample: batch,
        unit: 'ms/batch',
        body: () {
          final out = [for (final inp in inputs) job.run(inp).path];
          seqSig = [for (final p in out) [p.length]];
        },
      ),
    );

    for (final workers in const [2, 4]) {
      final pool = JobSystem(workerCount: workers);
      await pool.start();
      results.add(
        await runAsyncBenchmarkCase(
          id: 'concurrency.pathfinding.parallel_w$workers.b$batch',
          suite: 'concurrency',
          name: 'PathfindingJob batch=$batch (JobSystem $workers workers)',
          entityCount: batch,
          seed: cli.seed,
          warmupIterations: 1,
          measuredIterations: cli.isSmoke ? 3 : 8,
          opsPerSample: batch,
          unit: 'ms/batch',
          body: () async {
            final out = await pool.dispatchBatch(job, inputs);
            final parSig = [for (final p in out) [p.path.length]];
            if (seqSig != null && parSig.toString() != seqSig.toString()) {
              throw StateError('Parallel pathfinding diverged from sequential');
            }
          },
          teardown: () async => pool.shutdown(),
        ),
      );
    }
  }

  // 4. CollisionBroadphaseJob crossover: main thread vs JobSystem
  for (final n in cli.isSmoke ? const [1000] : const [500, 2000, 10000]) {
    final entities = _makeCollisionEntities(n, cli.seed);
    final entityMap = {for (final e in entities) e.id: e};
    final input = CollisionBroadphaseInput(
      entities: entities,
      entityMap: entityMap,
      cellSize: 16,
      worldWidth: 4000,
    );
    final job = CollisionBroadphaseJob();
    int seqPairs = 0;

    results.add(
      runBenchmarkCase(
        id: 'concurrency.broadphase.sequential.n$n',
        suite: 'concurrency',
        name: 'CollisionBroadphaseJob main thread (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 2,
        measuredIterations: cli.isSmoke ? 5 : 12,
        opsPerSample: n,
        unit: 'ms/pass',
        body: () {
          seqPairs = job.run(input).pairs.length;
        },
        extraMetricsProvider: () => {'pairs': seqPairs},
      ),
    );

    final pool = JobSystem(workerCount: 2);
    await pool.start();
    results.add(
      await runAsyncBenchmarkCase(
        id: 'concurrency.broadphase.isolate.n$n',
        suite: 'concurrency',
        name: 'CollisionBroadphaseJob off-thread isolate (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 2,
        measuredIterations: cli.isSmoke ? 5 : 12,
        opsPerSample: n,
        unit: 'ms/pass',
        body: () async {
          final out = await pool.dispatch(job, input);
          if (out.pairs.length != seqPairs) {
            throw StateError('Broadphase pair count mismatch');
          }
        },
        teardown: () async => pool.shutdown(),
      ),
    );
  }

  emitReport(
    BenchmarkReport(
      suite: 'concurrency',
      mode: cli.mode,
      environment: env,
      results: results,
    ),
    cli,
  );
}
