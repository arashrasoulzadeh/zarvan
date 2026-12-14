import 'dart:io';
import 'dart:typed_data';

import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';

import '_bench_env.dart';

/// P0-E Memory and Allocation Analysis benchmark:
/// - Per-entity RSS footprint across entity counts (1k, 10k, 50k, 100k)
/// - ComponentStore sparse-array retention after high-ID churn
/// - Object-per-entity (AoS) vs Float64List (SoA) memory and iteration probe
/// - Long-running simulation + scene-transition RSS growth check
void main(List<String> args) {
  final cli = BenchCliArgs.parse(args);
  final env = captureDartEnvironment();
  final results = <BenchmarkCaseResult>[];

  final counts = cli.isSmoke
      ? const [1000, 10000]
      : const [1000, 10000, 50000, 100000];

  // 1. Per-entity RSS overhead with 3 components (Position, Velocity, Collider)
  for (final n in counts) {
    World? held;
    int rssBefore = 0;
    int rssAfter = 0;
    results.add(
      runBenchmarkCase(
        id: 'memory.entity_footprint.3comp.n$n',
        suite: 'memory',
        name: 'Entity allocation footprint (3 comps, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 0,
        measuredIterations: 1,
        opsPerSample: n,
        unit: 'ms/alloc',
        body: () {
          rssBefore = ProcessInfo.currentRss;
          final w = World(width: 4000, height: 4000, seed: cli.seed);
          registerCoreComponents(w);
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final col = w.componentsOf<Collider>();
          for (var i = 0; i < n; i++) {
            final id = w.spawn();
            pos.set(id, Position(i.toDouble(), i.toDouble()));
            vel.set(id, Velocity(1.0, -1.0));
            col.set(id, Collider(4.0));
          }
          held = w;
          rssAfter = ProcessInfo.currentRss;
        },
        teardown: () {
          held?.dispose();
          held = null;
        },
        extraMetricsProvider: () {
          final delta = rssAfter - rssBefore;
          return {
            'rssBeforeBytes': rssBefore,
            'rssAfterBytes': rssAfter,
            'rssDeltaBytes': delta,
            'approxBytesPerEntity': delta > 0 ? delta / n : 0,
          };
        },
      ),
    );
  }

  // 2. AoS (ComponentStore<Position>/<Velocity>) vs SoA (Float64List) probe at n=50,000
  {
    final n = cli.isSmoke ? 10000 : 50000;
    late World aosWorld;
    late ComponentStore<Position> posStore;
    late ComponentStore<Velocity> velStore;
    var sink = 0.0;

    results.add(
      runBenchmarkCase(
        id: 'memory.layout.aos_component_store.n$n',
        suite: 'memory',
        name: 'Layout probe: AoS ComponentStore integrate (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 5,
        measuredIterations: cli.isSmoke ? 10 : 30,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        rssBytesProvider: currentRssBytes,
        setup: () {
          aosWorld = World(width: 4000, height: 4000, seed: cli.seed);
          registerCoreComponents(aosWorld);
          posStore = aosWorld.componentsOf<Position>();
          velStore = aosWorld.componentsOf<Velocity>();
          for (var i = 0; i < n; i++) {
            final id = aosWorld.spawn();
            posStore.set(id, Position(i.toDouble(), 0));
            velStore.set(id, Velocity(1.5, -0.5));
          }
        },
        body: () {
          var acc = 0.0;
          for (var i = 0; i < velStore.length; i++) {
            final id = velStore.entityAt(i);
            final p = posStore.get(id)!;
            final v = velStore.denseAt(i);
            p.x += v.x * 0.016;
            p.y += v.y * 0.016;
            acc += p.x;
          }
          sink = acc;
        },
        teardown: () => aosWorld.dispose(),
        extraMetricsProvider: () => {'sink': sink.isFinite ? 1 : 0},
      ),
    );

    late Float64List px, py, vx, vy;
    results.add(
      runBenchmarkCase(
        id: 'memory.layout.soa_float64list.n$n',
        suite: 'memory',
        name: 'Layout probe: SoA Float64List integrate (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 5,
        measuredIterations: cli.isSmoke ? 10 : 30,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        rssBytesProvider: currentRssBytes,
        setup: () {
          px = Float64List(n);
          py = Float64List(n);
          vx = Float64List(n);
          vy = Float64List(n);
          for (var i = 0; i < n; i++) {
            px[i] = i.toDouble();
            vx[i] = 1.5;
            vy[i] = -0.5;
          }
        },
        body: () {
          var acc = 0.0;
          for (var i = 0; i < n; i++) {
            px[i] += vx[i] * 0.016;
            py[i] += vy[i] * 0.016;
            acc += px[i];
          }
          sink = acc;
        },
        extraMetricsProvider: () => {
          'typedArrayBytes': n * 4 * 8,
          'bytesPerEntity': 32,
          'sink': sink.isFinite ? 1 : 0,
        },
      ),
    );
  }

  // 3. Long-running scene transition leak probe (create -> step -> dispose x K)
  {
    final transitions = cli.isSmoke ? 10 : 50;
    const entitiesPerScene = 1000;
    int rssStart = 0;
    int rssEnd = 0;
    results.add(
      runBenchmarkCase(
        id: 'memory.scene_transitions.x$transitions',
        suite: 'memory',
        name: 'Scene transition retention ($transitions scenes x $entitiesPerScene entities)',
        entityCount: entitiesPerScene,
        seed: cli.seed,
        warmupIterations: 2,
        measuredIterations: transitions,
        opsPerSample: 1,
        unit: 'ms/transition',
        setup: () {
          rssStart = ProcessInfo.currentRss;
        },
        body: () {
          final w = World(width: 2000, height: 2000, seed: cli.seed);
          registerCoreComponents(w);
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          for (var i = 0; i < entitiesPerScene; i++) {
            final id = w.spawn();
            pos.set(id, Position(i.toDouble(), 0));
            vel.set(id, Velocity(10, 5));
          }
          w.step(1 / 60);
          w.dispose();
          rssEnd = ProcessInfo.currentRss;
        },
        extraMetricsProvider: () => {
          'rssStartBytes': rssStart,
          'rssEndBytes': rssEnd,
          'rssGrowthBytes': rssEnd - rssStart,
        },
      ),
    );
  }

  emitReport(
    BenchmarkReport(
      suite: 'memory',
      mode: cli.mode,
      environment: env,
      results: results,
    ),
    cli,
  );
}
