import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

BenchmarkEnvironment _env() {
  final isProduct = const bool.fromEnvironment('dart.vm.product');
  final mode = isProduct || !Platform.resolvedExecutable.endsWith('dart')
      ? 'aot'
      : 'jit';
  String cpu = 'unknown';
  int mem = 0;
  String? commit;
  if (Platform.isMacOS) {
    cpu = _run('sysctl', ['-n', 'machdep.cpu.brand_string']) ?? cpu;
    mem = int.tryParse(_run('sysctl', ['-n', 'hw.memsize']) ?? '') ?? 0;
  }
  commit = _run('git', ['rev-parse', '--short', 'HEAD']);
  return BenchmarkEnvironment(
    platform: Platform.operatingSystem,
    osVersion: Platform.operatingSystemVersion,
    cpuModel: cpu,
    cpuCores: Platform.numberOfProcessors,
    memoryBytes: mem,
    dartVersion: Platform.version.split(' ').first,
    compilationMode: mode,
    rendererBackend: 'headless',
    gitCommit: commit,
    timestampUtc: DateTime.now().toUtc().toIso8601String(),
  );
}

String? _run(String exe, List<String> args) {
  try {
    final r = Process.runSync(exe, args);
    if (r.exitCode == 0) {
      final s = (r.stdout as String).trim();
      if (s.isNotEmpty) return s;
    }
  } catch (_) {}
  return null;
}

World _collisionWorld(
  int n,
  int seed, {
  required double spacing,
  bool includeGiantCollider = false,
}) {
  final cols = math.sqrt(n).ceil();
  final span = cols * spacing + 64.0;
  final w = World(width: span, height: span, seed: seed);
  registerCoreComponents(w);
  registerPhysicsComponents(w);
  w.addSystem(MovementSystem());
  w.addSystem(CollisionSystem());

  final pos = w.componentsOf<Position>();
  final vel = w.componentsOf<Velocity>();
  final col = w.componentsOf<Collider>();
  final rng = WorldRandom(seed);

  for (var i = 0; i < n; i++) {
    final e = w.spawn();
    final x = 32.0 + (i % cols) * spacing;
    final y = 32.0 + (i ~/ cols) * spacing;
    pos.set(e, Position(x, y));
    vel.set(e, Velocity((rng.nextDouble() - 0.5) * 80, (rng.nextDouble() - 0.5) * 80));
    col.set(e, Collider(4.0));
  }
  if (includeGiantCollider) {
    final giant = w.spawn();
    pos.set(giant, Position(span / 2, span / 2));
    col.set(giant, Collider(200.0, pushable: false));
  }
  return w;
}

TileMap _mazeTileMap(int cols, int rows, int seed) {
  final tiles = List<int>.filled(cols * rows, 0);
  final rng = WorldRandom(seed);
  // Build deterministic obstacle pillars leaving guaranteed traversable lanes.
  for (var r = 1; r < rows - 1; r++) {
    for (var c = 1; c < cols - 1; c++) {
      if (r % 2 == 1 && c % 2 == 1 && rng.nextDouble() < 0.65) {
        tiles[r * cols + c] = 1;
      }
    }
  }
  tiles[0] = 0;
  tiles[(rows - 1) * cols + (cols - 1)] = 0;
  return TileMap(
    cols: cols,
    rows: rows,
    tileWidth: 16,
    tileHeight: 16,
    tiles: tiles,
    solidTileIds: const {1},
  );
}

Future<void> main(List<String> args) async {
  var mode = 'full';
  String? jsonOut;
  String? csvOut;
  String? mdOut;
  var seed = 42;
  for (final a in args) {
    if (a == '--smoke' || a == '--mode=smoke') mode = 'smoke';
    if (a == '--full' || a == '--mode=full') mode = 'full';
    if (a.startsWith('--json=')) jsonOut = a.substring('--json='.length);
    if (a.startsWith('--csv=')) csvOut = a.substring('--csv='.length);
    if (a.startsWith('--md=')) mdOut = a.substring('--md='.length);
    if (a.startsWith('--seed=')) seed = int.parse(a.substring('--seed='.length));
  }
  final isSmoke = mode == 'smoke';
  final results = <BenchmarkCaseResult>[];

  // 1. Collision detection: dense vs sparse worlds
  final collisionCounts = isSmoke
      ? const [100, 1000]
      : const [100, 1000, 5000, 10000];
  for (final n in collisionCounts) {
    late World denseW;
    results.add(
      runBenchmarkCase(
        id: 'physics.collision.dense.n$n',
        suite: 'physics',
        name: 'Movement + Collision (dense spacing=8, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: n >= 10000 ? 10 : (isSmoke ? 8 : 25),
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        rssBytesProvider: () => ProcessInfo.currentRss,
        setup: () => denseW = _collisionWorld(n, seed, spacing: 8.0),
        body: () => denseW.step(1 / 60),
      ),
    );

    late World sparseW;
    results.add(
      runBenchmarkCase(
        id: 'physics.collision.sparse.n$n',
        suite: 'physics',
        name: 'Movement + Collision (sparse spacing=64, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: isSmoke ? 3 : 8,
        measuredIterations: n >= 10000 ? 10 : (isSmoke ? 8 : 25),
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () => sparseW = _collisionWorld(n, seed, spacing: 64.0),
        body: () => sparseW.step(1 / 60),
      ),
    );
  }

  // 2. Mixed-radius worst-case (1 giant collider r=200 + N small r=4)
  for (final n in isSmoke ? const [500] : const [500, 2000]) {
    late World mixedW;
    results.add(
      runBenchmarkCase(
        id: 'physics.collision.mixed_radius.n$n',
        suite: 'physics',
        name: 'Collision mixed-radius (1x r=200 + ${n}x r=4)',
        entityCount: n + 1,
        seed: seed,
        warmupIterations: 2,
        measuredIterations: isSmoke ? 5 : 12,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () => mixedW = _collisionWorld(
          n,
          seed,
          spacing: 12.0,
          includeGiantCollider: true,
        ),
        body: () => mixedW.step(1 / 60),
      ),
    );
  }

  // 3. SpatialHash direct broadphase (insert + forEachNearbyPair)
  for (final n in isSmoke ? const [1000] : const [1000, 10000, 50000]) {
    final hash = SpatialHash(cellSize: 16, worldWidth: 4000);
    final xs = List<double>.filled(n, 0);
    final ys = List<double>.filled(n, 0);
    var pairCount = 0;
    results.add(
      runBenchmarkCase(
        id: 'physics.spatial_hash.broadphase.n$n',
        suite: 'physics',
        name: 'SpatialHash clear+insert+pairs (n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: isSmoke ? 2 : 5,
        measuredIterations: n >= 50000 ? 8 : (isSmoke ? 6 : 20),
        opsPerSample: n,
        unit: 'ms/pass',
        evaluateFrameBudget: true,
        setup: () {
          final cols = math.sqrt(n).ceil();
          for (var i = 0; i < n; i++) {
            xs[i] = (i % cols) * 14.0;
            ys[i] = (i ~/ cols) * 14.0;
          }
        },
        body: () {
          hash.clear();
          for (var i = 0; i < n; i++) {
            hash.insert(i + 1, xs[i], ys[i]);
          }
          var pairs = 0;
          hash.forEachNearbyPair((a, b) {
            pairs++;
          });
          pairCount = pairs;
        },
        extraMetricsProvider: () => {'candidatePairs': pairCount},
      ),
    );
  }

  // 4. Spatial queries: findNear & raycastEntities
  for (final n in isSmoke ? const [1000] : const [1000, 10000]) {
    late World w;
    var found = 0;
    results.add(
      runBenchmarkCase(
        id: 'physics.spatial.find_near.n$n',
        suite: 'physics',
        name: 'WorldSpatial.findNear (20 queries, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: 3,
        measuredIterations: isSmoke ? 6 : 15,
        opsPerSample: 20,
        unit: 'ms/20queries',
        evaluateFrameBudget: true,
        setup: () => w = _collisionWorld(n, seed, spacing: 24.0),
        body: () {
          var count = 0;
          for (var q = 0; q < 20; q++) {
            count += w.findNear(100.0 + q * 30, 100.0 + q * 20, 120.0).length;
          }
          found = count;
        },
        extraMetricsProvider: () => {'hits': found},
      ),
    );

    late SpatialHash nearHash;
    var spatialNearFound = 0;
    results.add(
      runBenchmarkCase(
        id: 'physics.spatial.find_near_spatial.n$n',
        suite: 'physics',
        name: 'WorldSpatial.findNear with SpatialHash (20 queries, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: 3,
        measuredIterations: isSmoke ? 6 : 15,
        opsPerSample: 20,
        unit: 'ms/20queries',
        evaluateFrameBudget: true,
        setup: () {
          w = _collisionWorld(n, seed, spacing: 24.0);
          nearHash = SpatialHash(cellSize: 64.0, worldWidth: w.width);
          final pos = w.componentsOf<Position>();
          for (var i = 0; i < pos.length; i++) {
            final p = pos.denseAt(i);
            nearHash.insert(pos.entityAt(i), p.x, p.y);
          }
        },
        body: () {
          var count = 0;
          for (var q = 0; q < 20; q++) {
            count += w
                .findNear(
                  100.0 + q * 30,
                  100.0 + q * 20,
                  120.0,
                  spatialHash: nearHash,
                )
                .length;
          }
          spatialNearFound = count;
        },
        extraMetricsProvider: () => {'hits': spatialNearFound},
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'physics.raycast.entities.n$n',
        suite: 'physics',
        name: 'raycastEntities (50 rays, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: 3,
        measuredIterations: isSmoke ? 6 : 15,
        opsPerSample: 50,
        unit: 'ms/50rays',
        evaluateFrameBudget: true,
        setup: () => w = _collisionWorld(n, seed, spacing: 24.0),
        body: () {
          var hits = 0;
          for (var r = 0; r < 50; r++) {
            final angle = r * (math.pi * 2 / 50);
            final hit = raycastEntities(
              w,
              fromX: w.width / 2,
              fromY: w.height / 2,
              toX: w.width / 2 + math.cos(angle) * 500,
              toY: w.height / 2 + math.sin(angle) * 500,
            );
            if (hit != null) hits++;
          }
          found = hits;
        },
        extraMetricsProvider: () => {'hits': found},
      ),
    );

    late SpatialHash rayHash;
    var spatialFound = 0;
    results.add(
      runBenchmarkCase(
        id: 'physics.raycast.entities_spatial.n$n',
        suite: 'physics',
        name: 'raycastEntities with SpatialHash (50 rays, n=$n)',
        entityCount: n,
        seed: seed,
        warmupIterations: 3,
        measuredIterations: isSmoke ? 6 : 15,
        opsPerSample: 50,
        unit: 'ms/50rays',
        evaluateFrameBudget: true,
        setup: () {
          w = _collisionWorld(n, seed, spacing: 24.0);
          rayHash = SpatialHash(cellSize: 48.0, worldWidth: w.width);
          final pos = w.componentsOf<Position>();
          final col = w.componentsOf<Collider>();
          for (var i = 0; i < col.length; i++) {
            final e = col.entityAt(i);
            final p = pos.get(e);
            if (p != null) rayHash.insert(e, p.x, p.y);
          }
        },
        body: () {
          var hits = 0;
          for (var r = 0; r < 50; r++) {
            final angle = r * (math.pi * 2 / 50);
            final hit = raycastEntities(
              w,
              fromX: w.width / 2,
              fromY: w.height / 2,
              toX: w.width / 2 + math.cos(angle) * 500,
              toY: w.height / 2 + math.sin(angle) * 500,
              spatialHash: rayHash,
              maxColliderRadius: 12.0,
            );
            if (hit != null) hits++;
          }
          spatialFound = hits;
        },
        extraMetricsProvider: () => {'hits': spatialFound},
      ),
    );
  }

  // 5. TileMap raycast + line-of-sight + A* pathfinding (findPath vs PathfindingJob)
  final gridSizes = isSmoke ? const [32, 64] : const [32, 64, 128];
  for (final g in gridSizes) {
    late TileMap map;
    late World w;
    var pathLen = 0;

    results.add(
      runBenchmarkCase(
        id: 'physics.raycast.tilemap.${g}x$g',
        suite: 'physics',
        name: 'raycastTileMap (200 rays, ${g}x$g grid)',
        entityCount: g * g,
        seed: seed,
        warmupIterations: 3,
        measuredIterations: isSmoke ? 8 : 20,
        opsPerSample: 200,
        unit: 'ms/200rays',
        evaluateFrameBudget: true,
        setup: () => map = _mazeTileMap(g, g, seed),
        body: () {
          var hits = 0;
          final span = g * 16.0;
          for (var i = 0; i < 200; i++) {
            final a = i * (math.pi * 2 / 200);
            if (raycastTileMap(
                  map,
                  Position(0, 0),
                  span / 2,
                  span / 2,
                  span / 2 + math.cos(a) * span * 0.45,
                  span / 2 + math.sin(a) * span * 0.45,
                ) !=
                null) {
              hits++;
            }
          }
          pathLen = hits;
        },
        extraMetricsProvider: () => {'hits': pathLen},
      ),
    );

    results.add(
      runBenchmarkCase(
        id: 'physics.pathfinding.find_path.${g}x$g',
        suite: 'physics',
        name: 'A* findPath corner-to-corner (${g}x$g)',
        entityCount: g * g,
        seed: seed,
        warmupIterations: 2,
        measuredIterations: g >= 128 ? 8 : (isSmoke ? 6 : 20),
        opsPerSample: 1,
        unit: 'ms/path',
        evaluateFrameBudget: true,
        setup: () {
          map = _mazeTileMap(g, g, seed);
          w = World(width: g * 16.0, height: g * 16.0, seed: seed);
          registerCoreComponents(w);
          final e = w.spawn();
          w.setComponent(e, map);
        },
        body: () {
          final p = findPath(
            map,
            Position(0, 0),
            8.0,
            8.0,
            (g - 1) * 16.0 + 8.0,
            (g - 1) * 16.0 + 8.0,
          );
          pathLen = p.length;
        },
        extraMetricsProvider: () => {'pathSteps': pathLen},
      ),
    );

    if (g <= 64 || !isSmoke) {
      late PathfindingInput jobInput;
      final job = PathfindingJob();
      results.add(
        runBenchmarkCase(
          id: 'physics.pathfinding.job_linear.${g}x$g',
          suite: 'physics',
          name: 'PathfindingJob inline (linear frontier, ${g}x$g)',
          entityCount: g * g,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: g >= 128 ? 3 : (isSmoke ? 4 : 10),
          opsPerSample: 1,
          unit: 'ms/path',
          evaluateFrameBudget: true,
          setup: () {
            map = _mazeTileMap(g, g, seed);
            final grid = [
              for (var r = 0; r < g; r++)
                [for (var c = 0; c < g; c++) map.tileAt(c, r)],
            ];
            jobInput = PathfindingInput(
              startX: 8,
              startY: 8,
              goalX: (g - 1) * 16.0 + 8,
              goalY: (g - 1) * 16.0 + 8,
              grid: grid,
              tileWidth: 16,
              tileHeight: 16,
            );
          },
          body: () {
            final p = job.run(jobInput);
            pathLen = p.path.length;
          },
          extraMetricsProvider: () => {'pathSteps': pathLen},
        ),
      );
    }
  }

  // 6. PushableSystem (O(P * C)) & JointSystem
  {
    const pushables = 50;
    final colliders = isSmoke ? 500 : 2000;
    late World w;
    results.add(
      runBenchmarkCase(
        id: 'physics.pushable.p${pushables}_c$colliders',
        suite: 'physics',
        name: 'PushableSystem ($pushables pushables x $colliders colliders)',
        entityCount: colliders,
        seed: seed,
        warmupIterations: 2,
        measuredIterations: isSmoke ? 6 : 15,
        ticksPerSample: 1,
        unit: 'ms/tick',
        evaluateFrameBudget: true,
        setup: () {
          w = _collisionWorld(colliders, seed, spacing: 20.0);
          w.addSystem(PushableSystem());
          final pStore = w.componentsOf<Pushable>();
          for (var i = 1; i <= pushables; i++) {
            pStore.set(i, Pushable());
          }
        },
        body: () => w.step(1 / 60),
      ),
    );
  }

  // 7. Isolate broadphase: CollisionBroadphaseJob (object graph copy) vs
  //    PackedBroadphaseJob (TransferableTypedData zero-copy).
  {
    final n = isSmoke ? 1000 : 5000;
    final rng = DeterministicRandom(seed);
    final entities = <CollisionEntity>[];
    final entityMap = <int, CollisionEntity>{};
    final ids = Int32List(n);
    final positions = Float64List(n * 2);
    for (var i = 0; i < n; i++) {
      final x = rng.nextDouble() * 1200.0;
      final y = rng.nextDouble() * 1200.0;
      final e = CollisionEntity(
        id: i + 1,
        x: x,
        y: y,
        radius: 8.0,
        collisionGroup: 1,
        collisionMask: 1,
        pushable: true,
      );
      entities.add(e);
      entityMap[e.id] = e;
      ids[i] = e.id;
      positions[i * 2] = x;
      positions[i * 2 + 1] = y;
    }

    final jobs = JobSystem(workerCount: 2);
    await jobs.start();
    try {
      var legacyPairs = 0;
      results.add(
        await runAsyncBenchmarkCase(
          id: 'physics.broadphase_job.legacy.n$n',
          suite: 'physics',
          name: 'CollisionBroadphaseJob via JobSystem (n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: isSmoke ? 5 : 15,
          opsPerSample: n,
          unit: 'ms/job',
          evaluateFrameBudget: true,
          body: () async {
            final out = await jobs.dispatch(
              CollisionBroadphaseJob(),
              CollisionBroadphaseInput(
                cellSize: 32.0,
                worldWidth: 1200.0,
                entities: entities,
                entityMap: entityMap,
              ),
            );
            legacyPairs = out.pairs.length;
          },
          extraMetricsProvider: () => {'pairs': legacyPairs},
        ),
      );

      var packedPairs = 0;
      results.add(
        await runAsyncBenchmarkCase(
          id: 'physics.broadphase_job.packed.n$n',
          suite: 'physics',
          name: 'PackedBroadphaseJob (TransferableTypedData) via JobSystem (n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: isSmoke ? 5 : 15,
          opsPerSample: n,
          unit: 'ms/job',
          evaluateFrameBudget: true,
          body: () async {
            final out = await jobs.dispatch(
              const PackedBroadphaseJob(),
              PackedBroadphaseInput.pack(
                cellSize: 32.0,
                worldWidth: 1200.0,
                ids: ids,
                positions: positions,
              ),
            );
            packedPairs = out.pairCount;
            out.materializePairs();
          },
          extraMetricsProvider: () => {'pairs': packedPairs},
        ),
      );
    } finally {
      jobs.shutdown();
    }
  }

  final report = BenchmarkReport(
    suite: 'physics',
    mode: mode,
    environment: _env(),
    results: results,
  );
  if (jsonOut != null) {
    final f = File(jsonOut)..parent.createSync(recursive: true);
    f.writeAsStringSync('${report.toPrettyJson()}\n');
  }
  if (csvOut != null) {
    final f = File(csvOut)..parent.createSync(recursive: true);
    f.writeAsStringSync(report.toCsv());
  }
  if (mdOut != null) {
    final f = File(mdOut)..parent.createSync(recursive: true);
    f.writeAsStringSync(report.toMarkdown());
  }
  stdout.writeln(report.toMarkdown());
}
