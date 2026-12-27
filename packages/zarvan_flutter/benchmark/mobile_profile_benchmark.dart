import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Velocity;
import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_flutter/zarvan_flutter.dart' as zr show Text;
import 'package:zarvan_physics/zarvan_physics.dart';

/// On-device Profile/Release benchmark app for real phones and desktops.
///
/// Runs both:
/// 1. Headless CPU benchmarks (ECS, physics, memory layout, isolate concurrency)
/// 2. Live on-screen `EngineView` GPU/Impeller rendering benchmarks collecting
///    real `FrameTiming` (`buildDuration` UI thread + `rasterDuration` GPU
///    raster thread) via `FrameTimingMonitor` and `FrameStats`.
///
/// Launch in profile mode on a connected device:
///   flutter run --profile -d <device-id> -t benchmark/mobile_profile_benchmark.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _MobileBenchmarkApp());
}

class _MobileBenchmarkApp extends StatefulWidget {
  const _MobileBenchmarkApp();

  @override
  State<_MobileBenchmarkApp> createState() => _MobileBenchmarkAppState();
}

class _MobileBenchmarkAppState extends State<_MobileBenchmarkApp> {
  String _status = 'Initializing on-device P0 benchmark suite...';
  Widget? _activeScene;
  bool _done = false;
  String _summary = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _runAll());
  }

  Future<ui.Image> _makeAtlasImage() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 16, 16),
      Paint()..color = const Color(0xFFFFFFFF),
    );
    canvas.drawRect(
      const Rect.fromLTWH(16, 0, 16, 16),
      Paint()..color = const Color(0xFF44AAFF),
    );
    return recorder.endRecording().toImage(32, 16);
  }

  Future<BenchmarkCaseResult> _runRenderScene({
    required String id,
    required String name,
    required int entityCount,
    required World world,
    required AtlasRegistry registry,
    Camera? camera,
    double ambientBrightness = 1.0,
    bool singlePassLighting = false,
    bool showFpsOverlay = false,
    ShaderPostFx? postFx,
    int warmupFrames = 20,
    int measuredFrames = 90,
    void Function(int frame)? onFrame,
  }) async {
    final stats = FrameStats();
    final monitor = FrameTimingMonitor()..jankThresholdMs = FrameBudget.fps60Ms;
    final buildUs = <double>[];
    final rasterUs = <double>[];
    final paintMsList = <double>[];
    final lightMsList = <double>[];
    final totalFrames = warmupFrames + measuredFrames;
    var tickCount = 0;
    final doneCompleter = Completer<void>();

    void onTimings(List<ui.FrameTiming> timings) {
      for (final t in timings) {
        if (tickCount >= warmupFrames && buildUs.length < measuredFrames) {
          buildUs.add(t.buildDuration.inMicroseconds.toDouble());
          rasterUs.add(t.rasterDuration.inMicroseconds.toDouble());
        }
      }
      monitor.record(timings);
    }

    WidgetsBinding.instance.addTimingsCallback(onTimings);
    final initWatch = Stopwatch()..start();
    setState(() {
      _status = 'Rendering: $name';
      final view = EngineView(
        key: ValueKey(id),
        world: world,
        atlasRegistry: registry,
        camera: camera ?? Camera(),
        frameStats: stats,
        ambientBrightness: ambientBrightness,
        singlePassLighting: singlePassLighting,
        showFpsOverlay: showFpsOverlay,
        onPostTick: (_, __) {
          onFrame?.call(tickCount);
          if (tickCount >= warmupFrames && paintMsList.length < measuredFrames) {
            paintMsList.add(stats.paintMs);
            lightMsList.add(stats.lightingMs);
          }
          tickCount++;
          if (tickCount >= totalFrames && !doneCompleter.isCompleted) {
            doneCompleter.complete();
          }
        },
      );
      _activeScene = postFx == null
          ? view
          : ShaderPostProcessed(fx: postFx, child: view);
    });
    initWatch.stop();

    await doneCompleter.future.timeout(
      const Duration(seconds: 25),
      onTimeout: () {},
    );
    // Allow final FrameTiming callback batch to flush.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    WidgetsBinding.instance.removeTimingsCallback(onTimings);

    setState(() => _activeScene = null);
    world.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));

    final samples = rasterUs.isNotEmpty
        ? rasterUs
        : (paintMsList.isNotEmpty
              ? [for (final m in paintMsList) m * 1000.0]
              : [0.0]);
    final buildStats = buildUs.isNotEmpty
        ? BenchmarkStats.fromSamplesUs(buildUs, ticksPerSample: 1)
        : null;
    final rasterStats = BenchmarkStats.fromSamplesUs(samples, ticksPerSample: 1);
    final avgPaint = paintMsList.isEmpty
        ? 0.0
        : paintMsList.reduce((a, b) => a + b) / paintMsList.length;
    final avgLight = lightMsList.isEmpty
        ? 0.0
        : lightMsList.reduce((a, b) => a + b) / lightMsList.length;
    final jank60 = rasterUs.where((u) => u > FrameBudget.fps60Ms * 1000).length;

    return BenchmarkCaseResult(
      id: id,
      suite: 'rendering_device',
      name: name,
      entityCount: entityCount,
      seed: 42,
      warmupIterations: warmupFrames,
      measuredIterations: rasterStats.count,
      initMs: initWatch.elapsedMicroseconds / 1000.0,
      stats: rasterStats,
      unit: 'ms/raster(gpu)',
      rssBytesAfter: ProcessInfo.currentRss,
      evaluateFrameBudget: true,
      extraMetrics: {
        'uiBuildMedianMs': buildStats?.medianMs ?? 0,
        'uiBuildP95Ms': buildStats?.p95Ms ?? 0,
        'gpuRasterMedianMs': rasterStats.medianMs,
        'gpuRasterP95Ms': rasterStats.p95Ms,
        'gpuRasterMaxMs': rasterStats.maxMs,
        'cpuPaintAvgMs': avgPaint,
        'cpuLightingAvgMs': avgLight,
        'jankFramesOver60fps': jank60,
        'totalMeasuredFrames': rasterStats.count,
      },
    );
  }

  Future<void> _runAll() async {
    final results = <BenchmarkCaseResult>[];
    const seed = 42;

    // ── PART 1: On-Device CPU Benchmarks (ARM64 AOT) ──────────────────────
    setState(() => _status = 'Running on-device CPU ECS benchmarks...');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    // ECS spawn + destroy (core vs minimal)
    for (final n in const [1000, 10000]) {
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.spawn_destroy.core.n$n',
          suite: 'ecs',
          name: 'Entity spawn+destroy (full core registry, n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: n >= 10000 ? 5 : 12,
          opsPerSample: n,
          unit: 'ms/batch',
          rssBytesProvider: () => ProcessInfo.currentRss,
          body: () {
            final w = World(width: 1000, height: 1000, seed: seed);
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

    results.add(
      runBenchmarkCase(
        id: 'mobile.ecs.spawn_destroy.minimal.n10000',
        suite: 'ecs',
        name: 'Entity spawn+destroy (3-comp minimal registry, n=10000)',
        entityCount: 10000,
        seed: seed,
        warmupIterations: 2,
        measuredIterations: 5,
        opsPerSample: 10000,
        unit: 'ms/batch',
        body: () {
          final w = World(width: 1000, height: 1000, seed: seed);
          w.components.register<Position>('position', (p) => p.toJson(), Position.fromJson);
          w.components.register<Velocity>('velocity', (v) => v.toJson(), Velocity.fromJson);
          w.components.register<Collider>('collider', (c) => c.toJson(), Collider.fromJson);
          final pos = w.componentsOf<Position>();
          final vel = w.componentsOf<Velocity>();
          final col = w.componentsOf<Collider>();
          final ids = List<EntityId>.filled(10000, 0);
          for (var i = 0; i < 10000; i++) {
            final id = w.spawn();
            ids[i] = id;
            pos.set(id, Position(i.toDouble(), 0));
            vel.set(id, Velocity(1, 1));
            col.set(id, Collider(4));
          }
          for (var i = 0; i < 10000; i++) {
            w.destroy(ids[i]);
          }
        },
      ),
    );

    // FixedStepper + World.step n=100,000 + query2 n=100,000
    {
      const n = 100000;
      late World w;
      late FixedStepper stepper;
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.fixed_step.n$n',
          suite: 'ecs',
          name: 'FixedStepper + World.step (integrate, n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 5,
          measuredIterations: 20,
          ticksPerSample: 1,
          unit: 'ms/tick',
          evaluateFrameBudget: true,
          rssBytesProvider: () => ProcessInfo.currentRss,
          setup: () {
            w = World(width: 4000, height: 4000, seed: seed);
            registerCoreComponents(w);
            w.addSystem(MovementSystem());
            final pos = w.componentsOf<Position>();
            final vel = w.componentsOf<Velocity>();
            final rng = WorldRandom(seed);
            for (var i = 0; i < n; i++) {
              final e = w.spawn();
              pos.set(e, Position(rng.nextDouble() * 4000, rng.nextDouble() * 4000));
              vel.set(e, Velocity((rng.nextDouble() - 0.5) * 100, (rng.nextDouble() - 0.5) * 100));
            }
            stepper = FixedStepper(1 / 60);
          },
          body: () => stepper.advance(1 / 60, w.step),
          teardown: () => w.dispose(),
        ),
      );
    }

    // WorldSnapshot capture & restore (n=5000)
    {
      const n = 5000;
      late World w;
      late WorldSnapshot snap;
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.snapshot.capture.n$n',
          suite: 'ecs',
          name: 'WorldSnapshot.capture (n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          opsPerSample: n,
          unit: 'ms/snapshot',
          setup: () {
            w = World(width: 4000, height: 4000, seed: seed);
            registerCoreComponents(w);
            final pos = w.componentsOf<Position>();
            final vel = w.componentsOf<Velocity>();
            for (var i = 0; i < n; i++) {
              final e = w.spawn();
              pos.set(e, Position(i.toDouble(), i.toDouble()));
              vel.set(e, Velocity(1, -1));
            }
          },
          body: () => snap = WorldSnapshot.capture(w),
        ),
      );
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.snapshot.restore.n$n',
          suite: 'ecs',
          name: 'WorldSnapshot.restoreInto (10% dirty, n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          opsPerSample: n,
          unit: 'ms/restore',
          body: () {
            final pos = w.componentsOf<Position>();
            for (var i = 0; i < pos.length; i += 10) {
              pos.denseAt(i).x += 1.0;
            }
            snap.restoreInto(w);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // Physics: dense collision, mixed-radius collision, A* findPath vs PathfindingJob
    setState(() => _status = 'Running on-device CPU Physics & Concurrency benchmarks...');
    await Future<void>.delayed(const Duration(milliseconds: 50));

    World makeColWorld(int n, {required double spacing, bool giant = false}) {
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
        pos.set(e, Position(32.0 + (i % cols) * spacing, 32.0 + (i ~/ cols) * spacing));
        vel.set(e, Velocity((rng.nextDouble() - 0.5) * 80, (rng.nextDouble() - 0.5) * 80));
        col.set(e, Collider(4.0));
      }
      if (giant) {
        final g = w.spawn();
        pos.set(g, Position(span / 2, span / 2));
        col.set(g, Collider(200.0, pushable: false));
      }
      return w;
    }

    for (final n in const [1000, 5000]) {
      late World w;
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.collision.dense.n$n',
          suite: 'physics',
          name: 'Movement + Collision (dense spacing=8, n=$n)',
          entityCount: n,
          seed: seed,
          warmupIterations: 5,
          measuredIterations: 15,
          ticksPerSample: 1,
          unit: 'ms/tick',
          evaluateFrameBudget: true,
          setup: () => w = makeColWorld(n, spacing: 8.0),
          body: () => w.step(1 / 60),
          teardown: () => w.dispose(),
        ),
      );
    }

    {
      late World w;
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.collision.mixed_radius.n2000',
          suite: 'physics',
          name: 'Collision mixed-radius (1x r=200 + 2000x r=4)',
          entityCount: 2001,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 6,
          ticksPerSample: 1,
          unit: 'ms/tick',
          evaluateFrameBudget: true,
          setup: () => w = makeColWorld(2000, spacing: 12.0, giant: true),
          body: () => w.step(1 / 60),
          teardown: () => w.dispose(),
        ),
      );
    }

    // Pathfinding 128x128: findPath vs PathfindingJob
    {
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      final rng = WorldRandom(seed);
      for (var r = 1; r < g - 1; r++) {
        for (var c = 1; c < g - 1; c++) {
          if (r % 2 == 1 && c % 2 == 1 && rng.nextDouble() < 0.65) {
            tiles[r * g + c] = 1;
          }
        }
      }
      final map = TileMap(
        cols: g,
        rows: g,
        tileWidth: 16,
        tileHeight: 16,
        tiles: tiles,
        solidTileIds: const {1},
      );
      final grid = [
        for (var r = 0; r < g; r++) [for (var c = 0; c < g; c++) map.tileAt(c, r)],
      ];
      final job = PathfindingJob();
      final jobInput = PathfindingInput(
        startX: 8,
        startY: 8,
        goalX: (g - 1) * 16.0 + 8,
        goalY: (g - 1) * 16.0 + 8,
        grid: grid,
        tileWidth: 16,
        tileHeight: 16,
      );

      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.pathfinding.find_path.128x128',
          suite: 'physics',
          name: 'A* findPath corner-to-corner (128x128)',
          entityCount: g * g,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/path',
          evaluateFrameBudget: true,
          body: () => findPath(map, Position(0, 0), 8, 8, (g - 1) * 16.0 + 8, (g - 1) * 16.0 + 8),
        ),
      );

      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.pathfinding.job_linear.128x128',
          suite: 'physics',
          name: 'PathfindingJob inline (linear frontier, 128x128)',
          entityCount: g * g,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 4,
          unit: 'ms/path',
          evaluateFrameBudget: true,
          body: () => job.run(jobInput),
        ),
      );
    }

    // Concurrency: PathfindingJob batch=32 (32x32) main vs 4 workers
    {
      const g = 32;
      final inputs = [
        for (var i = 0; i < 32; i++)
          () {
            final grid = [for (var r = 0; r < g; r++) List<int>.filled(g, 0)];
            final rng = WorldRandom(seed + i);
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
          }(),
      ];
      final job = PathfindingJob();
      results.add(
        runBenchmarkCase(
          id: 'mobile.concurrency.pathfinding.seq.b32',
          suite: 'concurrency',
          name: 'PathfindingJob batch=32 (main thread sequential)',
          entityCount: 32,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          opsPerSample: 32,
          unit: 'ms/batch',
          body: () {
            for (final inp in inputs) {
              job.run(inp);
            }
          },
        ),
      );
      final pool = JobSystem(workerCount: 4);
      await pool.start();
      results.add(
        await runAsyncBenchmarkCase(
          id: 'mobile.concurrency.pathfinding.par4.b32',
          suite: 'concurrency',
          name: 'PathfindingJob batch=32 (JobSystem 4 workers)',
          entityCount: 32,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          opsPerSample: 32,
          unit: 'ms/batch',
          body: () async {
            await pool.dispatchBatch(job, inputs);
          },
          teardown: () async => pool.shutdown(),
        ),
      );
    }

    // ── PART 2: Real On-Device GPU / Impeller Rendering Benchmarks ────────
    final img = await _makeAtlasImage();
    final registry = AtlasRegistry()
      ..register(
        'a',
        SpriteAtlas(img, {
          'tile0': const Rect.fromLTWH(0, 0, 16, 16),
          'tile1': const Rect.fromLTWH(16, 0, 16, 16),
        }),
      );

    // 1k and 10k visible batched sprites
    for (final n in const [1000, 10000]) {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final cols = math.sqrt(n).ceil();
      final pos = w.componentsOf<Position>();
      final spr = w.componentsOf<Sprite>();
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        pos.set(e, Position((i % cols) * 4.0 - 160, (i ~/ cols) * 4.0 - 200));
        spr.set(e, Sprite('a', i.isEven ? 'tile0' : 'tile1'));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.sprites.batched.n$n',
          name: 'Visible sprites (drawRawAtlas batched, n=$n)',
          entityCount: n,
          world: w,
          registry: registry,
        ),
      );
    }

    // Camera pan+zoom + 90% viewport culling (5k sprites)
    {
      final w = World(width: 20000, height: 20000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final pos = w.componentsOf<Position>();
      final spr = w.componentsOf<Sprite>();
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final onScreen = i % 10 == 0;
        pos.set(
          e,
          Position(
            onScreen ? (i % 50) * 8.0 - 180 : 12000.0 + (i % 100) * 10.0,
            onScreen ? (i ~/ 50) * 4.0 - 200 : 12000.0,
          ),
        );
        spr.set(e, Sprite('a', 'tile0'));
      }
      final cam = Camera();
      results.add(
        await _runRenderScene(
          id: 'mobile.render.camera_culling.5k_90pct',
          name: 'Camera pan+zoom + viewport culling (5k sprites, 90% culled)',
          entityCount: 5000,
          world: w,
          registry: registry,
          camera: cam,
          onFrame: (f) {
            cam.x = math.sin(f * 0.1) * 80.0;
            cam.y = math.cos(f * 0.1) * 60.0;
            cam.zoom = 1.0 + 0.2 * math.sin(f * 0.05);
          },
        ),
      );
    }

    // TileMap 128x128: uncached vs StaticTileMapCache
    for (final cached in const [false, true]) {
      final w = World(width: 2048, height: 2048, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final tiles = List<int>.generate(128 * 128, (i) => (i % 3 == 0) ? 0 : 1);
      final e = w.spawn();
      w.setComponent(e, Position(0, 0));
      w.setComponent(
        e,
        TileMap(
          cols: 128,
          rows: 128,
          tileWidth: 16,
          tileHeight: 16,
          tiles: tiles,
          solidTileIds: const {1},
          atlasId: 'a',
          regionByTileId: const {1: 'tile1'},
        ),
      );
      if (cached) {
        w.setComponent(e, StaticTileMapCache(chunkSizeCells: 8));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.tilemap.128x128.${cached ? 'cached' : 'uncached'}',
          name: 'TileMap 128x128 (${cached ? 'StaticTileMapCache' : 'uncached'})',
          entityCount: 128 * 128,
          world: w,
          registry: registry,
        ),
      );
    }

    // Particles (50 emitters)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(ParticleSystem());
      for (var i = 0; i < 50; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 10) * 35.0 - 150, (i ~/ 10) * 45.0 - 100));
        w.setComponent(
          e,
          ParticleEmitter(
            rate: 20,
            lifetimeMin: 0.4,
            lifetimeMax: 0.6,
            speedMin: 20,
            speedMax: 60,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.particles.50_emitters',
          name: 'Particles (50 emitters)',
          entityCount: 50,
          world: w,
          registry: registry,
        ),
      );
    }

    // Dynamic lighting: 8 lights (legacy multi-pass, singlePassLighting, CPU shadows)
    for (final cfg in const [
      (id: 'unshadowed_legacy', label: '8 lights legacy multi-pass', singlePass: false, shadows: false),
      (id: 'unshadowed_single_pass', label: '8 lights single-pass shader', singlePass: true, shadows: false),
      (id: 'shadows_48rays', label: '8 lights CPU shadows 48 rays', singlePass: false, shadows: true),
    ]) {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-200, -200));
      w.setComponent(
        mapE,
        TileMap(
          cols: 40,
          rows: 40,
          tileWidth: 16,
          tileHeight: 16,
          tiles: List<int>.generate(40 * 40, (i) => (i % 17 == 0) ? 1 : 0),
          solidTileIds: const {1},
        ),
      );
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        w.setComponent(l, Position(-140.0 + (i % 4) * 90.0, -100.0 + (i ~/ 4) * 160.0));
        w.setComponent(
          l,
          Light2D(
            radius: 160,
            castsShadows: cfg.shadows,
            shadowRayCount: cfg.shadows ? 48 : 0,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.lighting.${cfg.id}',
          name: 'Dynamic lighting (${cfg.label})',
          entityCount: 8,
          world: w,
          registry: registry,
          ambientBrightness: 0.3,
          singlePassLighting: cfg.singlePass,
        ),
      );
    }

    // UI overlays (50 HudBars + 50 Text + FPS overlay)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 50; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-160.0 + (i % 5) * 75.0, -240.0 + (i ~/ 5) * 48.0));
        w.setComponent(
          e,
          HudBar(width: 48, height: 6, value: (i % 10) / 10.0, maxValue: 1.0),
        );
        w.setComponent(e, zr.Text('Unit #$i', fontSize: 11));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.ui_overlays.50hud_50text',
          name: 'UI overlays (50 HudBars + 50 Text + FPS)',
          entityCount: 50,
          world: w,
          registry: registry,
          showFpsOverlay: true,
        ),
      );
    }

    // Post-FX scenes (400 moving sprites under ShaderPostProcessed)
    await ShaderPostProcessed.warmUp();
    for (final cfg in const [
      (id: 'bloom', label: 'Post-FX Bloom', fx: ShaderPostFx.bloomOnly(intensity: 0.5)),
      (id: 'crt', label: 'Post-FX CRT', fx: ShaderPostFx.crt()),
    ]) {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 400; i++) {
        final e = w.spawn();
        w.setComponent(
          e,
          Position(
            -180.0 + (i % 20) * 18.0,
            -320.0 + (i ~/ 20) * 32.0,
          ),
        );
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('bench', 'a', scaleX: 1.5, scaleY: 1.5));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.postfx.${cfg.id}',
          name: '${cfg.label} (400 sprites)',
          entityCount: 400,
          world: w,
          registry: registry,
          postFx: cfg.fx,
        ),
      );
    }

    // --- Deep Android Diagnostic Stages (blind spots not previously measured) ---

    // 1. WorldSnapshot.capture (20 measured iterations to avoid single-GC noise)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 1.0, (i % 100) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        w.setComponent(e, Collider(4));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.snapshot.capture_20.n5000',
          suite: 'ecs',
          name: 'WorldSnapshot.capture (n=5000, 20 runs)',
          entityCount: 5000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/snapshot',
          body: () => WorldSnapshot.capture(w),
          teardown: () => w.dispose(),
        ),
      );
    }

    // 2. WorldDeltaExporter (10k entities, 5% dirty, JSON encode)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final ids = <EntityId>[];
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.5, (i % 100) * 2.0));
        w.setComponent(e, Velocity(1.0, 0.5));
        ids.add(e);
      }
      final exporter = WorldDeltaExporter();
      exporter.export(w); // baseline
      final dirty = ids.sublist(0, 500);
      var tick = 0;
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.world_delta.10k_5pct',
          suite: 'ecs',
          name: 'WorldDeltaExporter + jsonEncode (10k, 5% dirty)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/export',
          body: () {
            tick++;
            final pos = w.componentsOf<Position>();
            for (final id in dirty) {
              pos.get(id)!.x = tick * 1.5;
            }
            w.setTick(tick);
            jsonEncode(exporter.export(w, dirtyEntities: dirty));
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // 3. SpatialHash 50k clear+insert+pairs
    {
      final hash = SpatialHash(cellSize: 32, worldWidth: 4096, expectedCapacity: 50000);
      final rng = WorldRandom(seed);
      final xs = List<double>.generate(50000, (_) => rng.nextDouble() * 4096);
      final ys = List<double>.generate(50000, (_) => rng.nextDouble() * 4096);
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.spatial_hash.n50k',
          suite: 'physics',
          name: 'SpatialHash clear+insert+pairs (n=50k)',
          entityCount: 50000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/pass',
          body: () {
            hash.clear();
            for (var i = 0; i < 50000; i++) {
              hash.insert(i, xs[i], ys[i]);
            }
            var pairs = 0;
            hash.forEachNearbyPair((_, __) => pairs++);
          },
        ),
      );
    }

    // 4. raycastEntities & findNear w/ SpatialHash (10k entities)
    {
      final w = World(width: 2048, height: 2048, seed: seed);
      registerCoreComponents(w);
      final hash = SpatialHash(cellSize: 32, worldWidth: 2048, expectedCapacity: 10000);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final x = (i % 100) * 20.0;
        final y = (i ~/ 100) * 20.0;
        w.setComponent(e, Position(x, y));
        w.setComponent(e, Collider(6));
        hash.insert(e, x, y);
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.raycast_entities.hash.n10k',
          suite: 'physics',
          name: 'raycastEntities w/ SpatialHash (50 rays, n=10k)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 15,
          unit: 'ms/50rays',
          body: () {
            for (var r = 0; r < 50; r++) {
              raycastEntities(
                w,
                fromX: r * 30.0,
                fromY: 0,
                toX: r * 30.0 + 400.0,
                toY: 800.0,
                spatialHash: hash,
                maxColliderRadius: 6,
              );
            }
          },
        ),
      );
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.find_near.hash.n10k',
          suite: 'physics',
          name: 'WorldSpatial.findNear w/ SpatialHash (20 queries, n=10k)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 15,
          unit: 'ms/20q',
          body: () {
            for (var q = 0; q < 20; q++) {
              w.findNear(q * 80.0 + 100, q * 80.0 + 100, 120, spatialHash: hash);
            }
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // 5. Mirrored sprites (5k, exercises _MirrorBatch + ImageShader + drawVertices)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-180.0 + (i % 50) * 7.2, -320.0 + (i ~/ 50) * 6.4));
        w.setComponent(e, Sprite('bench', 'a', scaleX: -1.0, scaleY: 1.0));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.sprites.mirrored.n5000',
          name: 'Mirrored sprites (5k, _MirrorBatch)',
          entityCount: 5000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 6. Non-uniform scale sprites (2k, exercises _paintSpriteIndividually fallback)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-180.0 + (i % 40) * 9.0, -320.0 + (i ~/ 40) * 12.8));
        w.setComponent(e, Sprite('bench', 'a', scaleX: 1.5, scaleY: 0.75));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.sprites.nonuniform.n2000',
          name: 'Non-uniform sprites (2k, fallback path)',
          entityCount: 2000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 7. Multi-zIndex sprites (5k across 10 layers)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-180.0 + (i % 50) * 7.2, -320.0 + (i ~/ 50) * 6.4));
        w.setComponent(e, Sprite('bench', 'a', zIndex: i % 10));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.sprites.multiz_10layers.n5000',
          name: 'Multi-zIndex sprites (5k, 10 layers)',
          entityCount: 5000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 8. Vector shapes (2k)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-180.0 + (i % 40) * 9.0, -320.0 + (i ~/ 40) * 12.8));
        w.setComponent(
          e,
          Shape(
            kind: ShapeKind.circle,
            width: 10,
            height: 10,
            colorArgb: 0xFF44AAFF,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.shapes.n2000',
          name: 'Vector shapes (2k circles)',
          entityCount: 2000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 9. GPU shadow-casting lights (8 lights on walled TileMap)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final mapEntity = w.spawn();
      final tiles = List<int>.filled(32 * 32, 0);
      for (var r = 4; r < 28; r += 4) {
        for (var c = 4; c < 28; c += 4) {
          tiles[r * 32 + c] = 1;
        }
      }
      w.setComponent(mapEntity, Position(-256, -256));
      w.setComponent(
        mapEntity,
        TileMap(cols: 32, rows: 32, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}),
      );
      await GpuLightShader.warmUp();
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        w.setComponent(l, Position(-140.0 + (i % 4) * 90.0, -100.0 + (i ~/ 4) * 160.0));
        w.setComponent(l, Light2D(radius: 160, castsShadows: true, useGpuShadows: true));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.lighting.gpu_shadows_8',
          name: 'GPU shadow lighting (8 lights)',
          entityCount: 8,
          world: w,
          registry: registry,
          ambientBrightness: 0.3,
        ),
      );
    }

    // 10. Full Post-FX "everything" preset (400 moving sprites)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 400; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(-180.0 + (i % 20) * 18.0, -320.0 + (i ~/ 20) * 32.0));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('bench', 'a', scaleX: 1.5, scaleY: 1.5));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.postfx.everything',
          name: 'Post-FX Everything (400 sprites)',
          entityCount: 400,
          world: w,
          registry: registry,
          postFx: const ShaderPostFx(
            bloom: 0.45,
            chromaticAberration: 1.5,
            scanlines: 0.35,
            curvature: 0.5,
            phosphorMask: 0.15,
            vignette: 0.45,
            grain: 0.04,
          ),
        ),
      );
    }

    final report = BenchmarkReport(
      suite: 'mobile_device',
      mode: 'profile',
      environment: BenchmarkEnvironment(
        platform: Platform.operatingSystem,
        osVersion: Platform.operatingSystemVersion,
        cpuModel: 'Android ARM64 (see adb device metadata)',
        cpuCores: Platform.numberOfProcessors,
        memoryBytes: 0,
        dartVersion: Platform.version.split(' ').first,
        compilationMode: 'flutter_profile_aot',
        rendererBackend: 'impeller_or_skia_device',
        timestampUtc: DateTime.now().toUtc().toIso8601String(),
      ),
      results: results,
    );

    final jsonStr = jsonEncode(report.toJson());
    // Chunk output so Android logcat's ~4KB per-line cap never truncates JSON.
    // ignore: avoid_print
    print('<<<ZARVAN_MOBILE_BENCH_JSON_START>>>');
    const chunkSize = 800;
    for (var i = 0; i < jsonStr.length; i += chunkSize) {
      final end = math.min(i + chunkSize, jsonStr.length);
      // ignore: avoid_print
      print('ZARVAN_JSON_CHUNK:${jsonStr.substring(i, end)}');
    }
    // ignore: avoid_print
    print('<<<ZARVAN_MOBILE_BENCH_JSON_END>>>');

    setState(() {
      _done = true;
      _status = 'Done! (${results.length} benchmarks measured)';
      _summary = report.toMarkdown();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      home: Scaffold(
        backgroundColor: const Color(0xFF10141C),
        body: SafeArea(
          child: _activeScene != null
              ? Stack(
                  children: [
                    Positioned.fill(child: _activeScene!),
                    Positioned(
                      left: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        color: const Color(0xAA000000),
                        child: Text(
                          _status,
                          style: const TextStyle(color: Colors.white, fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                )
              : Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _status,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_done)
                        Expanded(
                          child: SingleChildScrollView(
                            child: Text(
                              _summary,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 11,
                                fontFamily: 'monospace',
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
