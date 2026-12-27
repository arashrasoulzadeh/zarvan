import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Velocity;
import 'package:flutter/services.dart' show SystemChrome, SystemUiMode;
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
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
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
  double _defaultCamX = 0;
  double _defaultCamY = 0;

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
    DayNightCycle? dayNightCycle,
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
        camera: camera ?? Camera(x: _defaultCamX, y: _defaultCamY),
        frameStats: stats,
        ambientBrightness: ambientBrightness,
        dayNightCycle: dayNightCycle,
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
    final jank120 = rasterUs.where((u) => u > FrameBudget.fps120Ms * 1000).length;
    final jank144 = rasterUs.where((u) => u > (1000.0 / 144.0) * 1000).length;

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
        'uiBuildMaxMs': buildStats?.maxMs ?? 0,
        'gpuRasterMedianMs': rasterStats.medianMs,
        'gpuRasterP95Ms': rasterStats.p95Ms,
        'gpuRasterMaxMs': rasterStats.maxMs,
        'cpuPaintAvgMs': avgPaint,
        'cpuLightingAvgMs': avgLight,
        'jankFramesOver60fps': jank60,
        'jankFramesOver120fps': jank120,
        'jankFramesOver144fps': jank144,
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
    final viewSize = mounted ? MediaQuery.sizeOf(context) : const Size(384, 832);
    final viewW = viewSize.width;
    final viewH = viewSize.height;
    final halfW = viewW * 0.5;
    final halfH = viewH * 0.5;
    final aspect = viewH > 0 ? viewW / viewH : 0.5;
    // ignore: avoid_print
    print('ZARVAN_VIEWPORT:${viewW.toStringAsFixed(1)}x${viewH.toStringAsFixed(1)}');

    _defaultCamX = halfW;
    _defaultCamY = halfH;

    // Maps index i of n onto a uniform edge-to-edge grid covering 100% of [pad..viewW-pad] x [pad..viewH-pad].
    // Positive coordinates are MANDATORY because MovementSystem bounces entities into [radius..world.width-radius],
    // so negative coordinates collapse into the bottom-right 1/4 of a (0,0)-centered camera!
    (double, double) fullGrid(int i, int n, {double pad = 0}) {
      final cols = math.max(1, math.sqrt(n * aspect).ceil());
      final rows = math.max(1, (n + cols - 1) ~/ cols);
      final w = viewW - pad * 2;
      final h = viewH - pad * 2;
      final col = i % cols;
      final row = i ~/ cols;
      final x = pad + (cols <= 1 ? w * 0.5 : col * (w / (cols - 1)));
      final y = pad + (rows <= 1 ? h * 0.5 : row * (h / (rows - 1)));
      return (x, y);
    }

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
      final pos = w.componentsOf<Position>();
      final spr = w.componentsOf<Sprite>();
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        final (gx, gy) = fullGrid(i, n);
        pos.set(e, Position(gx, gy));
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
            onScreen ? (((i ~/ 10) % 20) * (viewW / 19)) : 12000.0 + (i % 100) * 10.0,
            onScreen ? (((i ~/ 10) ~/ 20) * (viewH / 24)) : 12000.0,
          ),
        );
        spr.set(e, Sprite('a', 'tile0'));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.render.camera_culling.5k_90pct',
          name: 'Camera pan+zoom + viewport culling (5k sprites, 90% culled)',
          entityCount: 5000,
          world: w,
          registry: registry,
          camera: cam,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.1) * 80.0;
            cam.y = halfH + math.cos(f * 0.1) * 60.0;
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
      w.setComponent(e, Position(-128 * 16 * 0.5 + halfW, -128 * 16 * 0.5 + halfH));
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
        final (px, py) = fullGrid(i, 50, pad: 16); w.setComponent(e, Position(px, py));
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
      w.setComponent(mapE, Position(-40 * 16 * 0.5 + halfW, -40 * 16 * 0.5 + halfH));
      w.setComponent(
        mapE,
        TileMap(
          cols: 40,
          rows: 40,
          tileWidth: 16,
          tileHeight: 16,
          tiles: List<int>.generate(40 * 40, (i) => (i % 17 == 0) ? 1 : 0),
          solidTileIds: const {1},
          atlasId: 'a',
          regionByTileId: const {1: 'tile1'},
        ),
      );
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 8, pad: 36); w.setComponent(l, Position(lx, ly));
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
        final (ux, uy) = fullGrid(i, 50, pad: 24); w.setComponent(e, Position(ux, uy));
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
            (i % 20) * (viewW / 19),
            (i ~/ 20) * (viewH / 19),
          ),
        );
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 1.5, scaleY: 1.5));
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
        final (sx, sy) = fullGrid(i, 5000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: -1.0, scaleY: 1.0));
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
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 1.5, scaleY: 0.75));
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
        final (sx, sy) = fullGrid(i, 5000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', zIndex: i % 10));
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
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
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
      final tiles = List<int>.filled(64 * 64, 0);
      for (var r = 4; r < 60; r += 4) {
        for (var c = 4; c < 60; c += 4) {
          tiles[r * 64 + c] = 1;
        }
      }
      w.setComponent(mapEntity, Position(-512 + halfW, -512 + halfH));
      w.setComponent(
        mapEntity,
        TileMap(cols: 64, rows: 64, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      await GpuLightShader.warmUp();
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 8, pad: 36); w.setComponent(l, Position(lx, ly));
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
        final (fx, fy) = fullGrid(i, 400); w.setComponent(e, Position(fx, fy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 1.5, scaleY: 1.5));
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

    // --- 10 Additional Android Diagnostic Stages (46 total) ---

    // 11. world.query3 (100k entities, 10% collider density)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 100000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.1, (i % 100) * 1.0));
        w.setComponent(e, Velocity(1.0, 0.5));
        if (i % 10 == 0) w.setComponent(e, Collider(4));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.query3.100k',
          suite: 'ecs',
          name: 'query3<Position,Velocity,Collider> (100k, 10% dense)',
          entityCount: 100000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/pass',
          body: () {
            var acc = 0.0;
            for (final (_, p, v, c) in w.query3<Position, Velocity, Collider>()) {
              acc += p.x + v.y + c.radius;
            }
            if (acc == -1.0) throw StateError('unreachable');
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // 12. WorldView.entitiesWith<Position> (10k entities)
    {
      final w = World(width: 2000, height: 2000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.2, (i % 50) * 2.0));
      }
      final view = WorldView(w);
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.world_view.entities_with.10k',
          suite: 'ecs',
          name: 'WorldView.entitiesWith<Position> (10k)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/pass',
          body: () {
            var count = 0;
            for (final _ in view.entitiesWith<Position>()) {
              count++;
            }
            if (count == -1) throw StateError('unreachable');
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // 13 & 14. World save/load JSON (5k entities)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 1.0, (i % 100) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        w.setComponent(e, Collider(4));
      }
      final savedJson = jsonEncode(w.save());
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.world_to_json.5k',
          suite: 'ecs',
          name: 'jsonEncode(world.toJson()) (5k)',
          entityCount: 5000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/save',
          body: () => jsonEncode(w.toJson()),
        ),
      );
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.world_load.5k',
          suite: 'ecs',
          name: 'World.load(jsonDecode(...)) (5k)',
          entityCount: 5000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/load',
          body: () {
            final loaded = World(width: 4000, height: 4000, seed: seed);
            registerCoreComponents(loaded);
            loaded.load(jsonDecode(savedJson) as Map<String, dynamic>);
            loaded.dispose();
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // 15. PushableSystem (50 pushables x 2,000 colliders)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final pushSys = PushableSystem();
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 50) * 18.0, (i ~/ 50) * 18.0));
        w.setComponent(e, Velocity(0, 0));
        w.setComponent(e, Collider(8, pushable: i < 50));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.pushable.50x2000',
          suite: 'physics',
          name: 'PushableSystem (50 pushables x 2000 colliders)',
          entityCount: 2000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () => pushSys.update(w, 1 / 60),
          teardown: () => w.dispose(),
        ),
      );
    }

    // 16. raycastTileMap (200 rays, 128x128 grid)
    {
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      final rng = WorldRandom(seed);
      for (var r = 1; r < g - 1; r++) {
        for (var c = 1; c < g - 1; c++) {
          if (r % 4 == 0 && c % 4 == 0 && rng.nextDouble() < 0.7) {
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
      final origin = Position(0, 0);
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.raycast_tilemap.128x128',
          suite: 'physics',
          name: 'raycastTileMap (200 rays, 128x128)',
          entityCount: g * g,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/200rays',
          body: () {
            for (var i = 0; i < 200; i++) {
              raycastTileMap(
                map,
                origin,
                16.0,
                (i % 120) * 16.0,
                (g - 2) * 16.0,
                ((i * 7) % 120) * 16.0,
              );
            }
          },
        ),
      );
    }

    // 17. Vector shapes: roundedRect (2k)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
        w.setComponent(
          e,
          Shape(
            kind: ShapeKind.roundedRect,
            width: 10,
            height: 10,
            cornerRadius: 3,
            colorArgb: 0xFFFFAA44,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.shapes.rounded_rect.n2000',
          name: 'Vector shapes (2k roundedRect)',
          entityCount: 2000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 18. Vector shapes: diamond (2k)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
        w.setComponent(
          e,
          Shape(
            kind: ShapeKind.diamond,
            width: 10,
            height: 10,
            colorArgb: 0xFF66FFAA,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.shapes.diamond.n2000',
          name: 'Vector shapes (2k diamond)',
          entityCount: 2000,
          world: w,
          registry: registry,
        ),
      );
    }

    // 19. Text only (100 world-space Text labels)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 100; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 100, pad: 24); w.setComponent(e, Position(tx, ty));
        w.setComponent(e, zr.Text('Label #$i', fontSize: 11));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.text.only.n100',
          name: 'Text only (100 world-space labels)',
          entityCount: 100,
          world: w,
          registry: registry,
        ),
      );
    }

    // 20. HudBars only (200 world-space HudBars)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        final (hx, hy) = fullGrid(i, 200, pad: 18); w.setComponent(e, Position(hx, hy));
        w.setComponent(e, HudBar(width: 28, height: 5, value: (i % 10) / 10.0, maxValue: 1.0));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.hudbars.only.n200',
          name: 'HudBars only (200 world-space bars)',
          entityCount: 200,
          world: w,
          registry: registry,
        ),
      );
    }

    // --- 10 EXTREME Stress Benchmarks (heavy objects + FX + physics) ---

    // E1. Bullet-hell (live 5k sprites + 2k shapes + Movement + Collision)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      final rng = WorldRandom(seed);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 5000); w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 90, (rng.nextDouble() - 0.5) * 90));
        w.setComponent(e, Collider(3));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.75, scaleY: 0.75));
      }
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 2000); w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 60, (rng.nextDouble() - 0.5) * 60));
        w.setComponent(e, Shape(kind: ShapeKind.circle, width: 5, height: 5, colorArgb: 0xFFFF5577));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.bullet_hell.7k_physics',
          name: 'EXTREME Bullet-Hell (5k sprites + 2k bullets + physics)',
          entityCount: 7000,
          world: w,
          registry: registry,
          warmupFrames: 15,
          measuredFrames: 60,
        ),
      );
    }

    // E2. Dungeon raid full stack (64x64 map + 3k sprites + 12 shadowed lights + 1k shapes + 100 emitters + 50 text + 50 hud)
    {
      final w = World(width: 1024, height: 1024, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(ParticleSystem());
      final tiles = List<int>.filled(64 * 64, 0);
      for (var r = 4; r < 60; r += 6) {
        for (var c = 4; c < 60; c += 6) {
          tiles[r * 64 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-512 + halfW, -512 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 64, rows: 64, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 3000; i++) {
        final e = w.spawn();
        final (dx, dy) = fullGrid(i, 3000); w.setComponent(e, Position(dx, dy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 20.0, (i % 3 - 1) * 15.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.9, scaleY: 0.9));
      }
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (dx, dy) = fullGrid(i, 1000); w.setComponent(e, Position(dx, dy));
        w.setComponent(e, Shape(kind: ShapeKind.diamond, width: 6, height: 6, colorArgb: 0xFF66EEFF));
      }
      for (var i = 0; i < 100; i++) {
        final e = w.spawn();
        final (dx, dy) = fullGrid(i, 100, pad: 10); w.setComponent(e, Position(dx, dy));
        w.setComponent(e, ParticleEmitter(rate: 8, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 12; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 12, pad: 30); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 150, castsShadows: true, shadowRayCount: 36));
      }
      for (var i = 0; i < 50; i++) {
        final e = w.spawn();
        final (ux, uy) = fullGrid(i, 50, pad: 24); w.setComponent(e, Position(ux, uy));
        w.setComponent(e, HudBar(width: 40, height: 5, value: 0.7, maxValue: 1.0));
        w.setComponent(e, zr.Text('Hero #$i', fontSize: 10));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.dungeon_raid.full_stack',
          name: 'EXTREME Dungeon Raid (map+3k+12lights+1ksh+100em+UI)',
          entityCount: 4150,
          world: w,
          registry: registry,
          ambientBrightness: 0.28,
          warmupFrames: 15,
          measuredFrames: 60,
        ),
      );
    }

    // E3. 16 GPU shadow lights + walled 64x64 map + 2k sprites + Post-FX Everything
    {
      final w = World(width: 1024, height: 1024, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final tiles = List<int>.filled(64 * 64, 0);
      for (var r = 4; r < 60; r += 5) {
        for (var c = 4; c < 60; c += 5) {
          tiles[r * 64 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-512 + halfW, -512 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 64, rows: 64, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1'));
      }
      await GpuLightShader.warmUp();
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 150, castsShadows: true, useGpuShadows: true));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.gpu_shadows_postfx',
          name: 'EXTREME 16 GPU Shadows + 2k sprites + PostFX All',
          entityCount: 2016,
          world: w,
          registry: registry,
          ambientBrightness: 0.25,
          postFx: const ShaderPostFx(
            bloom: 0.5,
            chromaticAberration: 1.5,
            scanlines: 0.3,
            curvature: 0.45,
            phosphorMask: 0.15,
            vignette: 0.45,
            grain: 0.04,
          ),
          warmupFrames: 15,
          measuredFrames: 60,
        ),
      );
    }

    // E4. Particle storm (200 emitters + wind + 2k sprites + Post-FX Bloom)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(ParticleSystem());
      w.addSystem(MovementSystem());
      final wind = w.spawn();
      w.setComponent(wind, Position(0, 0));
      w.setComponent(wind, ParticleForces(isWind: true, windDirection: 0.3, strength: 120));
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 200, pad: 6); w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 16, lifetimeMin: 0.4, lifetimeMax: 0.8));
      }
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1'));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.particle_storm.200_emitters',
          name: 'EXTREME Particle Storm (200 emitters + wind + Bloom)',
          entityCount: 2200,
          world: w,
          registry: registry,
          postFx: const ShaderPostFx.bloomOnly(intensity: 0.55),
          warmupFrames: 20,
          measuredFrames: 60,
        ),
      );
    }

    // E5. Mixed chaos (6k sprites: uniform + mirrored + nonuniform + tinted across 12 z-layers)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 6000; i++) {
        final e = w.spawn();
        final (mx, my) = fullGrid(i, 6000); w.setComponent(e, Position(mx, my));
        final mode = i % 6;
        final sx = mode < 2 ? 1.0 : (mode < 4 ? -1.0 : 1.4);
        final sy = mode < 4 ? 1.0 : 0.7;
        final tint = mode == 5 ? 0xFFFF8844 : null;
        w.setComponent(e, Sprite('a', 'tile1', scaleX: sx, scaleY: sy, zIndex: i % 12, tintArgb: tint));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.mixed_chaos.6k_all_paths',
          name: 'EXTREME Mixed Sprites (6k all paths, 12 z-layers)',
          entityCount: 6000,
          world: w,
          registry: registry,
          warmupFrames: 15,
          measuredFrames: 60,
        ),
      );
    }

    // E6. Shape storm (5k mixed rotated/outlined vector shapes)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 5000); w.setComponent(e, Position(shx, shy));
        w.setComponent(
          e,
          Shape(
            kind: kinds[i % 4],
            width: 8,
            height: 8,
            cornerRadius: 2,
            rotation: (i % 8) * 0.4,
            strokeWidth: i % 5 == 0 ? 1.5 : 0,
            colorArgb: i % 2 == 0 ? 0xFF44AAFF : 0xFFFF8855,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.shape_storm.5k_mixed',
          name: 'EXTREME Shape Storm (5k mixed/rotated/outlined)',
          entityCount: 5000,
          world: w,
          registry: registry,
          warmupFrames: 15,
          measuredFrames: 60,
        ),
      );
    }

    // E7. War RTS extreme CPU tick (10k units + physics + 50 raycasts + 20 findNear + 8 A* 128x128)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final hash = SpatialHash(cellSize: 32, worldWidth: 4000, expectedCapacity: 10000);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final x = (i % 100) * 32.0;
        final y = (i ~/ 100) * 32.0;
        w.setComponent(e, Position(x, y));
        w.setComponent(e, Velocity((i % 3 - 1) * 20.0, (i % 5 - 2) * 10.0));
        w.setComponent(e, Collider(6));
        hash.insert(e, x, y);
      }
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      final rng = WorldRandom(seed);
      for (var r = 1; r < g - 1; r++) {
        for (var c = 1; c < g - 1; c++) {
          if (r % 3 == 0 && c % 3 == 0 && rng.nextDouble() < 0.6) tiles[r * g + c] = 1;
        }
      }
      final map = TileMap(cols: g, rows: g, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1});
      final origin = Position(0, 0);
      results.add(
        runBenchmarkCase(
          id: 'mobile.extreme.war_rts.cpu_heavy',
          suite: 'physics',
          name: 'EXTREME RTS Tick (10k col + 50 rays + 20 near + 8 A*)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 8,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
            for (var r = 0; r < 50; r++) {
              raycastEntities(w, fromX: r * 50.0, fromY: 0, toX: r * 50.0 + 400, toY: 900, spatialHash: hash, maxColliderRadius: 6);
            }
            for (var q = 0; q < 20; q++) {
              w.findNear(q * 150.0, q * 150.0, 120, spatialHash: hash);
            }
            for (var p = 0; p < 8; p++) {
              findPath(map, origin, 8, 8 + p * 8, (g - 2) * 16.0, (g - 2 - p * 4) * 16.0);
            }
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // E8. Big world physics CPU (25k mixed-radius colliding bodies)
    {
      final w = World(width: 8000, height: 8000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final rng = WorldRandom(seed);
      for (var i = 0; i < 25000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 200) * 32.0, (i ~/ 200) * 32.0));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 40, (rng.nextDouble() - 0.5) * 40));
        w.setComponent(e, Collider(i < 20 ? 120 : 5));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.extreme.big_world_physics.25k_bodies',
          suite: 'physics',
          name: 'EXTREME Physics (25k mixed-radius bodies)',
          entityCount: 25000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 8,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // E9. Live UI dashboard (300 animated HudBars + 150 Text + 1k sprites + FPS)
    {
      final w = World(width: 800, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final bars = <HudBar>[];
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 1000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1'));
      }
      for (var i = 0; i < 300; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 300, pad: 10); w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 20, height: 4, value: (i % 10) / 10.0, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      for (var i = 0; i < 150; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 150, pad: 18); w.setComponent(e, Position(tx, ty));
        w.setComponent(e, zr.Text('HP $i', fontSize: 9));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.ui_dashboard.300hud_150text',
          name: 'EXTREME UI (300 anim HudBars + 150 Text + 1k sprites)',
          entityCount: 1450,
          world: w,
          registry: registry,
          showFpsOverlay: true,
          warmupFrames: 15,
          measuredFrames: 60,
          onFrame: (f) {
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.03) + v) % 1.0;
            }
          },
        ),
      );
    }

    // E10. Megacity TileMap 256x256 (65,536 tiles) + pan/zoom + 4k sprites + 8 lights + Post-FX CRT
    {
      final w = World(width: 4096, height: 4096, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final tiles = List<int>.filled(256 * 256, 0);
      for (var r = 0; r < 256; r++) {
        for (var c = 0; c < 256; c++) {
          tiles[r * 256 + c] = ((r + c) % 3 == 0) ? 1 : 0;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-2048 + halfW, -2048 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 256, rows: 256, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 4000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 4000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 25.0, 10.0));
        w.setComponent(e, Sprite('a', 'tile1'));
      }
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 8, pad: 36);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 180));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.extreme.megacity.256x256_zoom_crt',
          name: 'EXTREME Megacity (256x256+pan/zoom+4k+8L+CRT)',
          entityCount: 4008,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.4,
          postFx: const ShaderPostFx.crt(),
          warmupFrames: 15,
          measuredFrames: 60,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.05) * 120.0;
            cam.y = halfH + math.cos(f * 0.04) * 120.0;
            cam.zoom = 0.85 + math.sin(f * 0.06) * 0.25;
          },
        ),
      );
    }

    // --- 12 ULTRA-EXTREME (3-4x SCALED) + 4 TITAN COMBINED STAGES (72 total) ---

    // U1. 75,000 visible moving sprites (3x)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final rng = WorldRandom(seed);
      for (var i = 0; i < 75000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 75000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 20, (rng.nextDouble() - 0.5) * 20));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.45, scaleY: 0.45));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.sprites.75k',
          name: 'ULTRA 75,000 moving sprites',
          entityCount: 75000,
          world: w,
          registry: registry,
          warmupFrames: 6,
          measuredFrames: 25,
        ),
      );
    }

    // U2. 150,000 visible moving sprites (3x)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final rng = WorldRandom(seed);
      for (var i = 0; i < 150000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 150000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 15, (rng.nextDouble() - 0.5) * 15));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.35, scaleY: 0.35));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.sprites.150k',
          name: 'ULTRA 150,000 moving sprites',
          entityCount: 150000,
          world: w,
          registry: registry,
          warmupFrames: 6,
          measuredFrames: 20,
        ),
      );
    }

    // U3. 150,000 sprites across 30 zIndex layers
    {
      final w = World(width: 1200, height: 2400, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 150000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 150000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.35, scaleY: 0.35, zIndex: i % 30));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.sprites.150k_mixed_z',
          name: 'ULTRA 150,000 sprites (30 z-layers)',
          entityCount: 150000,
          world: w,
          registry: registry,
          warmupFrames: 6,
          measuredFrames: 20,
        ),
      );
    }

    // U4. 45,000 live colliding bullets (3x)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      final rng = WorldRandom(seed);
      for (var i = 0; i < 45000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 45000); w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 90, (rng.nextDouble() - 0.5) * 90));
        w.setComponent(e, Collider(2.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.4, scaleY: 0.4));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.bullet_hell.45k_physics',
          name: 'ULTRA Bullet-Hell (45k colliding bullets)',
          entityCount: 45000,
          world: w,
          registry: registry,
          warmupFrames: 4,
          measuredFrames: 15,
        ),
      );
    }

    // U5. 45,000 mixed rotated/outlined vector shapes (3x)
    {
      final w = World(width: 1200, height: 2400, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 45000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 45000); w.setComponent(e, Position(shx, shy));
        w.setComponent(
          e,
          Shape(
            kind: kinds[i % 4],
            width: 5,
            height: 5,
            cornerRadius: 1.5,
            rotation: (i % 8) * 0.4,
            strokeWidth: i % 4 == 0 ? 1.0 : 0,
            colorArgb: i % 2 == 0 ? 0xFF44AAFF : 0xFFFF7744,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.shape_hell.45k_mixed',
          name: 'ULTRA Shape Hell (45k mixed shapes)',
          entityCount: 45000,
          world: w,
          registry: registry,
          warmupFrames: 4,
          measuredFrames: 15,
        ),
      );
    }

    // U6. Particle Apocalypse (1,500 emitters + wind + 15k sprites + Post-FX Everything)
    {
      final w = World(width: 1200, height: 2400, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(ParticleSystem());
      w.addSystem(MovementSystem());
      final wind = w.spawn();
      w.setComponent(wind, Position(0, 0));
      w.setComponent(wind, ParticleForces(isWind: true, windDirection: 0.4, strength: 150));
      for (var i = 0; i < 1500; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 1500); w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 25, lifetimeMin: 0.4, lifetimeMax: 0.9));
      }
      for (var i = 0; i < 15000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 15000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.particle_apocalypse.1500_em',
          name: 'ULTRA Particle Apocalypse (1.5k em + 15k + PostFX)',
          entityCount: 16500,
          world: w,
          registry: registry,
          postFx: const ShaderPostFx(
            bloom: 0.5,
            chromaticAberration: 1.5,
            scanlines: 0.3,
            curvature: 0.45,
            phosphorMask: 0.15,
            vignette: 0.45,
            grain: 0.04,
          ),
          warmupFrames: 6,
          measuredFrames: 20,
        ),
      );
    }

    // U7. 32 CPU shadow-casting lights (128 rays each = 4,096 rays/frame + 5k sprites)
    {
      final w = World(width: 1024, height: 1024, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final tiles = List<int>.filled(64 * 64, 0);
      for (var r = 4; r < 60; r += 5) {
        for (var c = 4; c < 60; c += 5) {
          tiles[r * 64 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-512 + halfW, -512 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 64, rows: 64, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1'));
      }
      for (var i = 0; i < 32; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 32, pad: 20); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, castsShadows: true, shadowRayCount: 128));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.lighting.32_cpu_shadows_128r',
          name: 'ULTRA 32 CPU Shadow Lights (128 rays + 5k sprites)',
          entityCount: 5032,
          world: w,
          registry: registry,
          ambientBrightness: 0.25,
          warmupFrames: 5,
          measuredFrames: 15,
        ),
      );
    }

    // U8. 32 GPU shadow-casting lights + 15k sprites + Post-FX Everything
    {
      final w = World(width: 1024, height: 1024, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final tiles = List<int>.filled(64 * 64, 0);
      for (var r = 4; r < 60; r += 5) {
        for (var c = 4; c < 60; c += 5) {
          tiles[r * 64 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-512 + halfW, -512 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 64, rows: 64, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 15000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 15000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      for (var i = 0; i < 32; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 32, pad: 20); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, castsShadows: true, useGpuShadows: true));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.lighting.32_gpu_shadows_15k',
          name: 'ULTRA 32 GPU Shadows + 15k + PostFX All',
          entityCount: 15032,
          world: w,
          registry: registry,
          ambientBrightness: 0.25,
          postFx: const ShaderPostFx(
            bloom: 0.5,
            chromaticAberration: 1.5,
            scanlines: 0.3,
            curvature: 0.45,
            phosphorMask: 0.15,
            vignette: 0.45,
            grain: 0.04,
          ),
          warmupFrames: 6,
          measuredFrames: 20,
        ),
      );
    }

    // U9. 1024x1024 MegaWorld (1,048,576 tiles!) + pan/zoom + 30k moving sprites + 16 lights + CRT
    {
      final w = World(width: 16384, height: 16384, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final tiles = List<int>.filled(1024 * 1024, 0);
      for (var i = 0; i < tiles.length; i += 3) {
        tiles[i] = 1;
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-8192 + halfW, -8192 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 1024, rows: 1024, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      for (var i = 0; i < 30000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 30000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 30.0, 15.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 180));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.megaworld.1024x1024_30k',
          name: 'ULTRA MegaWorld (1M tiles + zoom + 30k + 16L + CRT)',
          entityCount: 30016,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.35,
          postFx: const ShaderPostFx.crt(),
          warmupFrames: 6,
          measuredFrames: 20,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.06) * 180.0;
            cam.y = halfH + math.cos(f * 0.05) * 180.0;
            cam.zoom = 0.7 + math.sin(f * 0.08) * 0.35;
          },
        ),
      );
    }

    // U10. UI Overload (3,000 animated HudBars + 1,500 Text + 6k sprites + FPS)
    {
      final w = World(width: 1200, height: 2400, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final bars = <HudBar>[];
      for (var i = 0; i < 6000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 6000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      for (var i = 0; i < 3000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 3000); w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 10, height: 3, value: (i % 10) / 10.0, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      for (var i = 0; i < 1500; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 1500, pad: 8); w.setComponent(e, Position(tx, ty));
        w.setComponent(e, zr.Text('$i', fontSize: 7));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.ui_overload.3000hud_1500text',
          name: 'ULTRA UI (3k anim HudBar + 1.5k Text + 6k sprites)',
          entityCount: 10500,
          world: w,
          registry: registry,
          showFpsOverlay: true,
          warmupFrames: 6,
          measuredFrames: 20,
          onFrame: (f) {
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.02) + v) % 1.0;
            }
          },
        ),
      );
    }

    // U11. Pure CPU physics ceiling (150,000 mixed-radius colliding bodies)
    {
      final w = World(width: 24000, height: 24000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final rng = WorldRandom(seed);
      for (var i = 0; i < 150000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 400) * 38.0, (i ~/ 400) * 38.0));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 40, (rng.nextDouble() - 0.5) * 40));
        w.setComponent(e, Collider(i < 80 ? 150 : 5));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.ultra.physics_cpu.150k_bodies',
          suite: 'physics',
          name: 'ULTRA Physics CPU (150k mixed-radius bodies)',
          entityCount: 150000,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 3,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // U12. Pure CPU ECS ceiling (1,000,000 entities MovementSystem step)
    {
      final w = World(width: 40000, height: 40000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      for (var i = 0; i < 1000000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.02, (i % 1000) * 1.0));
        w.setComponent(e, Velocity(1.0, 0.5));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.ultra.ecs_cpu.1M_step',
          suite: 'ecs',
          name: 'ULTRA ECS CPU (1M MovementSystem step)',
          entityCount: 1000000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 6,
          unit: 'ms/tick',
          body: () => move.update(w, 1 / 60),
          teardown: () => w.dispose(),
        ),
      );
    }

    // --- 4 TITAN COMBINED "FINAL BOSS" BENCHMARKS ---

    // T1. Everything at once: 512x512 map + 20k moving sprites + 5k bullets + 5k shapes + 300 emitters + 16 GPU shadows + 500 HudBars + 200 Text + PostFX All
    {
      final w = World(width: 8192, height: 8192, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      w.addSystem(ParticleSystem());
      final tiles = List<int>.filled(512 * 512, 0);
      for (var r = 4; r < 508; r += 8) {
        for (var c = 4; c < 508; c += 8) {
          tiles[r * 512 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-4096 + halfW, -4096 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 512, rows: 512, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      final rng = WorldRandom(seed);
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000); w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 40, (rng.nextDouble() - 0.5) * 40));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.55, scaleY: 0.55, zIndex: i % 8));
      }
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 5000); w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 80, (rng.nextDouble() - 0.5) * 80));
        w.setComponent(e, Collider(2.5));
      }
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 5000); w.setComponent(e, Position(shx, shy));
        w.setComponent(e, Shape(kind: kinds[i % 4], width: 5, height: 5, rotation: (i % 6) * 0.5, colorArgb: 0xFF66EEFF));
      }
      for (var i = 0; i < 300; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 300); w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 12, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 160, castsShadows: true, useGpuShadows: true));
      }
      final bars = <HudBar>[];
      for (var i = 0; i < 500; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 500, pad: 6); w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 14, height: 3, value: 0.5, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 200, pad: 10); w.setComponent(e, Position(tx, ty));
        w.setComponent(e, zr.Text('T$i', fontSize: 8));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.titan.everything_at_once',
          name: 'TITAN Everything (map+20k+5kcol+5ksh+300em+16G+UI+FX)',
          entityCount: 31016,
          world: w,
          registry: registry,
          ambientBrightness: 0.3,
          showFpsOverlay: true,
          postFx: const ShaderPostFx(
            bloom: 0.45,
            chromaticAberration: 1.2,
            scanlines: 0.25,
            curvature: 0.35,
            vignette: 0.4,
            grain: 0.03,
          ),
          warmupFrames: 5,
          measuredFrames: 15,
          onFrame: (f) {
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.03) + v) % 1.0;
            }
          },
        ),
      );
    }

    // T2. TITAN CPU Apocalypse (50k physics + 200 rays + 100 findNear + 24 A* 128x128 + DeltaExporter 5%)
    {
      final w = World(width: 12000, height: 12000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final hash = SpatialHash(cellSize: 32, worldWidth: 12000, expectedCapacity: 50000);
      final ids = <EntityId>[];
      for (var i = 0; i < 50000; i++) {
        final e = w.spawn();
        final x = (i % 250) * 38.0;
        final y = (i ~/ 250) * 38.0;
        w.setComponent(e, Position(x, y));
        w.setComponent(e, Velocity((i % 3 - 1) * 20.0, (i % 5 - 2) * 10.0));
        w.setComponent(e, Collider(6));
        hash.insert(e, x, y);
        ids.add(e);
      }
      final exporter = WorldDeltaExporter()..export(w);
      final dirty = ids.sublist(0, 2500);
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      final rng = WorldRandom(seed);
      for (var r = 1; r < g - 1; r++) {
        for (var c = 1; c < g - 1; c++) {
          if (r % 3 == 0 && c % 3 == 0 && rng.nextDouble() < 0.6) tiles[r * g + c] = 1;
        }
      }
      final map = TileMap(cols: g, rows: g, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1});
      final origin = Position(0, 0);
      results.add(
        runBenchmarkCase(
          id: 'mobile.titan.cpu_apocalypse',
          suite: 'physics',
          name: 'TITAN CPU (50k col+200 rays+100 near+24 A*+delta)',
          entityCount: 50000,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 4,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
            for (var r = 0; r < 200; r++) {
              raycastEntities(w, fromX: r * 40.0, fromY: 0, toX: r * 40.0 + 500, toY: 1200, spatialHash: hash, maxColliderRadius: 6);
            }
            for (var q = 0; q < 100; q++) {
              w.findNear(q * 90.0, q * 90.0, 120, spatialHash: hash);
            }
            for (var p = 0; p < 24; p++) {
              findPath(map, origin, 8, 8 + (p % 12) * 8, (g - 2) * 16.0, (g - 2 - (p % 10) * 6) * 16.0);
            }
            jsonEncode(exporter.export(w, dirtyEntities: dirty));
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // T3. TITAN Mixed Sprites + Bloom + 16 Lights (25k sprites across 20 z-layers)
    {
      final w = World(width: 1200, height: 2400, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 25000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 25000); w.setComponent(e, Position(sx, sy));
        final m = i % 6;
        final scX = m < 2 ? 0.6 : (m < 4 ? -0.6 : 0.85);
        final scY = m < 4 ? 0.6 : 0.4;
        w.setComponent(e, Sprite('a', 'tile1', scaleX: scX, scaleY: scY, zIndex: i % 20, tintArgb: m == 5 ? 0xFFFF8844 : null));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24); w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.titan.mixed_sprites_25k_fx',
          name: 'TITAN 25k mixed sprites + 20z + 16L + Bloom',
          entityCount: 25016,
          world: w,
          registry: registry,
          ambientBrightness: 0.35,
          postFx: const ShaderPostFx.bloomOnly(intensity: 0.55),
          warmupFrames: 6,
          measuredFrames: 20,
        ),
      );
    }

    // T4. TITAN Save/Load + Snapshot 20k entities
    {
      final w = World(width: 10000, height: 10000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.5, (i % 200) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        w.setComponent(e, Collider(4));
      }
      final savedJson = jsonEncode(w.save());
      results.add(
        runBenchmarkCase(
          id: 'mobile.titan.save_load_20k',
          suite: 'ecs',
          name: 'TITAN Snapshot + Save + Load (20k entities)',
          entityCount: 20000,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 3,
          unit: 'ms/cycle',
          body: () {
            WorldSnapshot.capture(w);
            jsonEncode(w.save());
            final loaded = World(width: 10000, height: 10000, seed: seed);
            registerCoreComponents(loaded);
            loaded.load(jsonDecode(savedJson) as Map<String, dynamic>);
            loaded.dispose();
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // --- 6 FULL-ENGINE COVERAGE & KITCHEN-SINK TITAN BENCHMARKS (78 total) ---

    // F1. Parallax (5 full-screen scrolling layers + camera pan)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 5; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(0, -halfH + i * (viewH * 0.15)));
        w.setComponent(
          e,
          ParallaxLayer(
            'a',
            i.isEven ? 'tile0' : 'tile1',
            scrollFactorX: 0.15 + i * 0.18,
            scrollFactorY: 0.08 + i * 0.08,
            tileX: true,
            tileY: true,
            zIndex: -10 + i,
          ),
        );
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.render.parallax.5_layers',
          name: 'Parallax (5 fullscreen tiled layers + pan)',
          entityCount: 5,
          world: w,
          registry: registry,
          camera: cam,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.08) * 200.0;
            cam.y = halfH + math.cos(f * 0.06) * 140.0;
          },
        ),
      );
    }

    // F2. NineSliceSprite (200 fullscreen screen-space UI panels)
    {
      final w = World(width: 2000, height: 2000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const cols = 10;
      const rows = 20;
      final cw = viewW / cols;
      final ch = viewH / rows;
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % cols) * cw, (i ~/ cols) * ch));
        w.setComponent(
          e,
          NineSliceSprite(
            'a',
            i.isEven ? 'tile1' : 'tile0',
            width: cw - 2,
            height: ch - 2,
            insetLeft: 4,
            insetTop: 4,
            insetRight: 4,
            insetBottom: 4,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.render.nineslice.200_panels',
          name: 'NineSliceSprite (200 fullscreen UI panels)',
          entityCount: 200,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 45,
        ),
      );
    }

    // F3. DayNightCycle + LightFlickerSystem + HitFlashSystem + ScreenTint + ClipShape
    {
      final w = World(width: 2000, height: 2000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(LightFlickerSystem());
      w.addSystem(HitFlashSystem());
      final cycle = DayNightCycle(hour: 19.5, dayLengthSeconds: 20, weather: Weather.rain, weatherIntensity: 0.7);
      final flashes = <HitFlash>[];
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.9, scaleY: 0.9));
        final hf = HitFlash(remaining: (i % 5 == 0) ? 0.2 : 0.0);
        flashes.add(hf);
        w.setComponent(e, hf);
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, flickerSpeed: 3.0 + (i % 4), flickerAmount: 0.25));
      }
      final tintE = w.spawn();
      w.setComponent(tintE, ScreenTint(0x22003366));
      final clipE = w.spawn();
      w.setComponent(clipE, Position(halfW, halfH));
      w.setComponent(clipE, ClipShape(isCircle: true, radius: math.max(halfW, halfH) * 0.95, mode: ClipShapeMode.reveal));
      results.add(
        await _runRenderScene(
          id: 'mobile.render.day_night_flicker_tint',
          name: 'DayNight+Flicker+HitFlash(2k)+ScreenTint+ClipShape',
          entityCount: 2018,
          world: w,
          registry: registry,
          ambientBrightness: 0.6,
          dayNightCycle: cycle,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            if (f % 6 == 0) {
              for (var i = f % 5; i < flashes.length; i += 5) {
                flashes[i].remaining = 0.15;
              }
            }
          },
        ),
      );
    }

    // F4. RigidBodyWorld2D (500 bodies)
    {
      final rw = RigidBodyWorld2D(
        leftBound: -halfW,
        rightBound: halfW,
        forces: [GravityForce(gy: 300), FluidDragForce()],
      );
      final rng = WorldRandom(seed);
      for (var i = 0; i < 500; i++) {
        rw.add(
          RigidBody2D(
            x: (rng.nextDouble() - 0.5) * viewW,
            y: (rng.nextDouble() - 0.5) * viewH,
            vx: (rng.nextDouble() - 0.5) * 80,
            vy: (rng.nextDouble() - 0.5) * 80,
            radius: 5.0 + (i % 5),
          ),
        );
      }
      var t = 0.0;
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.rigid_body_2d.500',
          suite: 'physics',
          name: 'RigidBodyWorld2D (500 colliding rigid bodies)',
          entityCount: 500,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () {
            t += 1 / 60;
            rw.step(1 / 60, time: t);
          },
        ),
      );
    }

    // F5. VerletRope (100 ropes x 24 nodes w/ gravity + wind + drag)
    {
      final ropes = [
        for (var i = 0; i < 100; i++)
          VerletRope(
            nodeCount: 24,
            segmentLength: 12.0,
            forces: [GravityForce(gy: 240), FluidDragForce(), WindForce()],
          ),
      ];
      var t = 0.0;
      results.add(
        runBenchmarkCase(
          id: 'mobile.physics.verlet_rope.100',
          suite: 'physics',
          name: 'VerletRope (100 ropes x 24 nodes w/ forces)',
          entityCount: 2400,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () {
            t += 1 / 60;
            for (var i = 0; i < ropes.length; i++) {
              final ax = -halfW + (i % 10) * (viewW / 9);
              final ay = -halfH + (i ~/ 10) * (viewH / 9);
              ropes[i].step(
                1 / 60,
                anchorX: ax,
                anchorY: ay,
                headX: ax + math.sin(t * 2 + i) * 60,
                headY: ay + 120,
                time: t,
              );
            }
          },
        ),
      );
    }

    // F6. TITAN Full-Engine Kitchen Sink (EVERY rendering/sim system together, 100% fullscreen)
    {
      final w = World(width: 8192, height: 8192, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      w.addSystem(ParticleSystem());
      w.addSystem(LightFlickerSystem());
      w.addSystem(HitFlashSystem());
      final cycle = DayNightCycle(hour: 20.0, dayLengthSeconds: 30, weather: Weather.rain, weatherIntensity: 0.6);
      for (var i = 0; i < 3; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(0, 0));
        w.setComponent(e, ParallaxLayer('a', 'tile0', scrollFactorX: 0.1 + i * 0.15, tileX: true, tileY: true, zIndex: -20 + i));
      }
      final tiles = List<int>.filled(512 * 512, 0);
      for (var r = 4; r < 508; r += 8) {
        for (var c = 4; c < 508; c += 8) {
          tiles[r * 512 + c] = 1;
        }
      }
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-4096 + halfW, -4096 + halfH));
      w.setComponent(mapE, TileMap(cols: 512, rows: 512, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}));
      final rng = WorldRandom(seed);
      final flashes = <HitFlash>[];
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 40, (rng.nextDouble() - 0.5) * 40));
        final m = i % 6;
        final scX = m < 2 ? 0.55 : (m < 4 ? -0.55 : 0.75);
        final scY = m < 4 ? 0.55 : 0.38;
        w.setComponent(e, Sprite('a', 'tile1', scaleX: scX, scaleY: scY, zIndex: i % 16, tintArgb: m == 5 ? 0xFFFF8844 : null));
        if (i < 2000) {
          final hf = HitFlash(remaining: (i % 4 == 0) ? 0.15 : 0.0);
          flashes.add(hf);
          w.setComponent(e, hf);
        }
      }
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 5000);
        w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 80, (rng.nextDouble() - 0.5) * 80));
        w.setComponent(e, Collider(2.5));
      }
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 5000);
        w.setComponent(e, Position(shx, shy));
        w.setComponent(e, Shape(kind: kinds[i % 4], width: 5, height: 5, rotation: (i % 6) * 0.5, colorArgb: 0xFF66EEFF));
      }
      for (var i = 0; i < 300; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 300);
        w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 12, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, castsShadows: true, useGpuShadows: true, flickerSpeed: 3.5, flickerAmount: 0.2));
      }
      final bars = <HudBar>[];
      for (var i = 0; i < 500; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 500, pad: 6);
        w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 14, height: 3, value: 0.5, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 200, pad: 10);
        w.setComponent(e, Position(tx, ty));
        w.setComponent(e, zr.Text('K$i', fontSize: 8));
      }
      for (var i = 0; i < 20; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 5) * (viewW / 5), (i ~/ 5) * (viewH / 4)));
        w.setComponent(e, NineSliceSprite('a', 'tile0', width: 32, height: 22, insetLeft: 3, insetTop: 3, insetRight: 3, insetBottom: 3, zIndex: 20));
      }
      final tintE = w.spawn();
      w.setComponent(tintE, ScreenTint(0x18002244));
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.titan.full_engine_kitchen_sink',
          name: 'TITAN Kitchen Sink (ALL engine systems fullscreen)',
          entityCount: 31040,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.55,
          dayNightCycle: cycle,
          showFpsOverlay: true,
          postFx: const ShaderPostFx(
            bloom: 0.45,
            chromaticAberration: 1.2,
            scanlines: 0.25,
            curvature: 0.35,
            vignette: 0.4,
            grain: 0.03,
          ),
          warmupFrames: 5,
          measuredFrames: 15,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.07) * 40.0;
            cam.y = halfH + math.cos(f * 0.05) * 40.0;
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.03) + v) % 1.0;
            }
            if (f % 5 == 0) {
              for (var i = f % 4; i < flashes.length; i += 4) {
                flashes[i].remaining = 0.12;
              }
            }
          },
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
        body: _activeScene != null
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
            : SafeArea(
                child: Padding(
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
