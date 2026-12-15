import 'dart:convert';

import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';

import '_bench_env.dart';

class _IntegrateSystem extends System {
  @override
  String get name => 'bench_integrate';

  @override
  void update(World world, double dt) {
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    for (var i = 0; i < velocities.length; i++) {
      final id = velocities.entityAt(i);
      final pos = positions.get(id);
      if (pos == null) continue;
      final vel = velocities.denseAt(i);
      pos.x += vel.x * dt;
      pos.y += vel.y * dt;
    }
  }
}

class _StructuralChurnSystem extends System {
  final int churnPerTick;
  final List<EntityId> _ring = [];
  int _cursor = 0;

  _StructuralChurnSystem(this.churnPerTick);

  @override
  String get name => 'bench_structural_churn';

  @override
  void update(World world, double dt) {
    for (var i = 0; i < churnPerTick; i++) {
      if (_ring.length >= churnPerTick * 4) {
        final dead = _ring[_cursor % _ring.length];
        world.commands.destroy(dead);
        final spawned = world.spawn();
        world.commands.set(spawned, Position(i.toDouble(), dt));
        world.commands.set(spawned, Velocity(10, -5));
        _ring[_cursor % _ring.length] = spawned;
        _cursor++;
      } else {
        final spawned = world.spawn();
        world.commands.set(spawned, Position(i.toDouble(), dt));
        world.commands.set(spawned, Velocity(10, -5));
        _ring.add(spawned);
      }
    }
  }
}

World _makeCoreWorld(int n, int seed, {double velocityRatio = 0.5, double tagRatio = 0.25}) {
  final w = World(width: 4000, height: 4000, seed: seed);
  registerCoreComponents(w);
  final positions = w.componentsOf<Position>();
  final velocities = w.componentsOf<Velocity>();
  final colliders = w.componentsOf<Collider>();
  final rng = WorldRandom(seed);
  for (var i = 0; i < n; i++) {
    final e = w.spawn();
    positions.set(e, Position(rng.nextDouble() * 4000, rng.nextDouble() * 4000));
    if (rng.nextDouble() < velocityRatio) {
      velocities.set(e, Velocity((rng.nextDouble() - 0.5) * 200, (rng.nextDouble() - 0.5) * 200));
    }
    if (rng.nextDouble() < tagRatio) {
      colliders.set(e, Collider(4.0 + (i % 8)));
    }
  }
  return w;
}

void main(List<String> args) {
  final cli = BenchCliArgs.parse(args);
  final env = captureDartEnvironment();
  final results = <BenchmarkCaseResult>[];

  final scaleCounts = cli.isSmoke
      ? const [100, 1000, 10000]
      : const [100, 1000, 10000, 50000, 100000];
  final churnCounts = cli.isSmoke
      ? const [100, 1000]
      : const [100, 1000, 10000, 50000];
  final serCounts = cli.isSmoke ? const [100, 1000] : const [100, 1000, 10000];
  final snapCounts = cli.isSmoke ? const [100, 1000] : const [100, 1000, 5000];

  final warmup = cli.isSmoke ? 2 : 5;
  final iters = cli.isSmoke ? 8 : 25;

  // 1. Entity creation + destruction (full core registry vs minimal registry)
  for (final n in churnCounts) {
    final m = n >= 10000 ? (cli.isSmoke ? 3 : 7) : iters;
    results.add(
      runBenchmarkCase(
        id: 'ecs.spawn_destroy.core_registry.n$n',
        suite: 'ecs',
        name: 'Entity spawn+destroy (full core registry, 3 comps, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: n >= 10000 ? 1 : warmup,
        measuredIterations: m,
        opsPerSample: n,
        unit: 'ms/batch',
        rssBytesProvider: currentRssBytes,
        body: () {
          final w = World(width: 1000, height: 1000, seed: cli.seed);
          registerCoreComponents(w);
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final col = w.componentsOf<Collider>();
          final ids = List<EntityId>.filled(n, 0);
          for (var i = 0; i < n; i++) {
            final id = w.spawn();
            ids[i] = id;
            pos.set(id, Position(i.toDouble(), 0));
            vel.set(id, Velocity(1, 1));
            col.set(id, Collider(4));
          }
          for (var i = 0; i < n; i++) {
            w.destroy(ids[i]);
          }
        },
      ),
    );
  }

  // Minimal registry comparison at n=1000 and n=10000 to isolate O(C*R) cost
  for (final n in cli.isSmoke ? const [1000] : const [1000, 10000]) {
    results.add(
      runBenchmarkCase(
        id: 'ecs.spawn_destroy.minimal_registry.n$n',
        suite: 'ecs',
        name: 'Entity spawn+destroy (3-comp minimal registry, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 2,
        measuredIterations: cli.isSmoke ? 5 : 15,
        opsPerSample: n,
        unit: 'ms/batch',
        rssBytesProvider: currentRssBytes,
        body: () {
          final w = World(width: 1000, height: 1000, seed: cli.seed);
          w.components.register<Position>('position', (p) => p.toJson(), Position.fromJson);
          w.components.register<Velocity>('velocity', (v) => v.toJson(), Velocity.fromJson);
          w.components.register<Collider>('collider', (c) => c.toJson(), Collider.fromJson);
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final col = w.componentsOf<Collider>();
          final ids = List<EntityId>.filled(n, 0);
          for (var i = 0; i < n; i++) {
            final id = w.spawn();
            ids[i] = id;
            pos.set(id, Position(i.toDouble(), 0));
            vel.set(id, Velocity(1, 1));
            col.set(id, Collider(4));
          }
          for (var i = 0; i < n; i++) {
            w.destroy(ids[i]);
          }
        },
      ),
    );
  }

  // 2. Component insertion, lookup, mutation, and removal (store vs world.getComponent)
  for (final n in scaleCounts) {
    late World w;
    late List<EntityId> ids;
    late ComponentStore<Position> posStore;
    var sink = 0.0;
    results.add(
      runBenchmarkCase(
        id: 'ecs.component_lookup_mutate.store.n$n',
        suite: 'ecs',
        name: 'ComponentStore get+mutate (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: warmup,
        measuredIterations: n >= 50000 ? (cli.isSmoke ? 5 : 15) : iters,
        opsPerSample: n,
        unit: 'ms/pass',
        rssBytesProvider: currentRssBytes,
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 0, tagRatio: 0);
          posStore = w.componentsOf<Position>();
          ids = w.entities.all.toList();
        },
        body: () {
          var acc = 0.0;
          for (var i = 0; i < ids.length; i++) {
            final p = posStore.get(ids[i])!;
            p.x += 0.5;
            acc += p.x;
          }
          sink = acc;
        },
        extraMetricsProvider: () => {'sink': sink.isFinite ? 1 : 0},
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'ecs.component_lookup_mutate.world_api.n$n',
        suite: 'ecs',
        name: 'World.getComponent+mutate (Map<Type> lookup, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: warmup,
        measuredIterations: n >= 50000 ? (cli.isSmoke ? 5 : 15) : iters,
        opsPerSample: n,
        unit: 'ms/pass',
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 0, tagRatio: 0);
          ids = w.entities.all.toList();
        },
        body: () {
          var acc = 0.0;
          for (var i = 0; i < ids.length; i++) {
            final p = w.getComponent<Position>(ids[i])!;
            p.x += 0.5;
            acc += p.x;
          }
          sink = acc;
        },
      ),
    );
  }

  // 3. Single-, 2-, and 3-component queries across densities + 1,000,000 scale probe in full mode
  final queryCounts = cli.isSmoke
      ? const [100, 1000, 10000]
      : const [100, 1000, 10000, 50000, 100000, 1000000];
  for (final n in queryCounts) {
    late World w;
    var sink = 0.0;
    final m = n >= 100000 ? (n >= 1000000 ? 5 : 12) : iters;
    final wm = n >= 100000 ? 2 : warmup;

    results.add(
      runBenchmarkCase(
        id: 'ecs.query1.dense.n$n',
        suite: 'ecs',
        name: 'query<Position> (100% dense, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: wm,
        measuredIterations: m,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        rssBytesProvider: currentRssBytes,
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 0.5, tagRatio: 0.1);
        },
        body: () {
          var acc = 0.0;
          for (final (_, pos) in w.query<Position>()) {
            acc += pos.x;
          }
          sink = acc;
        },
        extraMetricsProvider: () => {'sink': sink.isFinite ? 1 : 0},
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'ecs.query2.mixed50.n$n',
        suite: 'ecs',
        name: 'query2<Position, Velocity> (50% density, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: wm,
        measuredIterations: m,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 0.5, tagRatio: 0.1);
        },
        body: () {
          var acc = 0.0;
          for (final (_, pos, vel) in w.query2<Position, Velocity>()) {
            pos.x += vel.x * 0.016;
            acc += pos.x;
          }
          sink = acc;
        },
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'ecs.query3.sparse10.n$n',
        suite: 'ecs',
        name: 'query3<Position, Velocity, Collider> (10% collider density, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: wm,
        measuredIterations: m,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 0.5, tagRatio: 0.1);
        },
        body: () {
          var acc = 0.0;
          for (final (_, pos, vel, col) in w.query3<Position, Velocity, Collider>()) {
            acc += pos.x + vel.x + col.radius;
          }
          sink = acc;
        },
      ),
    );
  }

  // 4. WorldView sync* vs direct query comparison at n=10000
  {
    const n = 10000;
    late World w;
    late WorldView view;
    var count = 0;
    results.add(
      runBenchmarkCase(
        id: 'ecs.world_view.entities_with.n$n',
        suite: 'ecs',
        name: 'WorldView.entitiesWith<Position> (sync*, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: warmup,
        measuredIterations: iters,
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        setup: () {
          w = _makeCoreWorld(n, cli.seed);
          view = WorldView(w);
        },
        body: () {
          var c = 0;
          for (final _ in view.entitiesWith<Position>()) {
            c++;
          }
          count = c;
        },
        extraMetricsProvider: () => {'matched': count},
      ),
    );
  }

  // 5. Fixed-step simulation throughput & structural changes during simulation
  for (final n in scaleCounts) {
    late World w;
    late FixedStepper stepper;
    results.add(
      runBenchmarkCase(
        id: 'ecs.fixed_step.throughput.n$n',
        suite: 'ecs',
        name: 'FixedStepper + World.step (integrate, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: warmup,
        measuredIterations: n >= 50000 ? (cli.isSmoke ? 5 : 15) : iters,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = _makeCoreWorld(n, cli.seed, velocityRatio: 1.0, tagRatio: 0);
          w.addSystem(_IntegrateSystem());
          stepper = FixedStepper(1 / 60);
        },
        body: () {
          stepper.advance(1 / 60, w.step);
        },
      ),
    );
  }

  // Structural changes via WorldCommands during simulation
  for (final churn in cli.isSmoke ? const [100] : const [100, 1000]) {
    late World w;
    results.add(
      runBenchmarkCase(
        id: 'ecs.structural_changes.commands.churn$churn',
        suite: 'ecs',
        name: 'World.step with $churn deferred spawn+destroy/tick',
        entityCount: churn * 4,
        seed: cli.seed,
        warmupIterations: 5,
        measuredIterations: cli.isSmoke ? 8 : 20,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = World(width: 1000, height: 1000, seed: cli.seed);
          registerCoreComponents(w);
          w.addSystem(_StructuralChurnSystem(churn));
        },
        body: () {
          w.step(1 / 60);
        },
      ),
    );
  }

  // 6. World serialization & deserialization
  for (final n in serCounts) {
    late World w;
    late String encoded;
    results.add(
      runBenchmarkCase(
        id: 'ecs.serialize.to_json_encode.n$n',
        suite: 'ecs',
        name: 'World.toJson + jsonEncode (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 1,
        measuredIterations: n >= 10000 ? 3 : (cli.isSmoke ? 5 : 10),
        opsPerSample: n,
        unit: 'ms/save',
        setup: () {
          w = _makeCoreWorld(n, cli.seed);
        },
        body: () {
          encoded = jsonEncode(w.toJson());
        },
        extraMetricsProvider: () => {'jsonBytes': encoded.length},
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'ecs.deserialize.from_json.n$n',
        suite: 'ecs',
        name: 'jsonDecode + World.load (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 1,
        measuredIterations: n >= 10000 ? 3 : (cli.isSmoke ? 5 : 10),
        opsPerSample: n,
        unit: 'ms/load',
        setup: () {
          w = _makeCoreWorld(n, cli.seed);
          encoded = jsonEncode(w.save());
        },
        body: () {
          final target = World(width: 4000, height: 4000, seed: cli.seed);
          registerCoreComponents(target);
          target.load(jsonDecode(encoded) as Map<String, dynamic>);
        },
      ),
    );

    if (n >= 1000) {
      late World dw;
      late WorldDeltaExporter exporter;
      late List<EntityId> dirtyIds;
      var deltaEncoded = '';
      results.add(
        runBenchmarkCase(
          id: 'ecs.serialize.delta_5pct.n$n',
          suite: 'ecs',
          name: 'WorldDeltaExporter (5% dirty) + jsonEncode (n=$n)',
          entityCount: n,
          seed: cli.seed,
          warmupIterations: 2,
          measuredIterations: n >= 10000 ? 10 : (cli.isSmoke ? 10 : 20),
          opsPerSample: n ~/ 20,
          unit: 'ms/delta',
          evaluateFrameBudget: true,
          setup: () {
            dw = _makeCoreWorld(n, cli.seed);
            exporter = WorldDeltaExporter();
            exporter.export(dw, compareValues: false);
            final all = dw.entities.all.toList();
            dirtyIds = [
              for (var i = 0; i < all.length; i += 20) all[i],
            ];
          },
          body: () {
            for (final id in dirtyIds) {
              dw.getComponent<Position>(id)!.x += 1.0;
            }
            deltaEncoded = jsonEncode(
              exporter.export(dw, dirtyEntities: dirtyIds, compareValues: false),
            );
          },
          extraMetricsProvider: () => {'jsonBytes': deltaEncoded.length},
        ),
      );
    }
  }

  // 7. WorldSnapshot capture & restoreInto
  for (final n in snapCounts) {
    late World w;
    late WorldSnapshot snap;
    results.add(
      runBenchmarkCase(
        id: 'ecs.snapshot.capture.n$n',
        suite: 'ecs',
        name: 'WorldSnapshot.capture (n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 1,
        measuredIterations: n >= 5000 ? 3 : (cli.isSmoke ? 5 : 10),
        opsPerSample: n,
        unit: 'ms/snapshot',
        setup: () {
          w = _makeCoreWorld(n, cli.seed);
        },
        body: () {
          snap = WorldSnapshot.capture(w);
        },
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'ecs.snapshot.restore.n$n',
        suite: 'ecs',
        name: 'WorldSnapshot.restoreInto (10% dirty, n=$n)',
        entityCount: n,
        seed: cli.seed,
        warmupIterations: 1,
        measuredIterations: n >= 5000 ? 3 : (cli.isSmoke ? 5 : 10),
        opsPerSample: n,
        unit: 'ms/restore',
        setup: () {
          w = _makeCoreWorld(n, cli.seed);
          snap = WorldSnapshot.capture(w);
        },
        body: () {
          final pos = w.componentsOf<Position>();
          for (var i = 0; i < pos.length; i += 10) {
            pos.denseAt(i).x += 1.0;
          }
          snap.restoreInto(w);
        },
      ),
    );
  }

  emitReport(
    BenchmarkReport(
      suite: 'ecs',
      mode: cli.mode,
      environment: env,
      results: results,
    ),
    cli,
  );
}
