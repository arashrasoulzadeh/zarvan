import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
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
    double lightingResolutionScale = 1.0,
    bool showFpsOverlay = false,
    ShaderPostFx? postFx,
    int warmupFrames = 30,
    int measuredFrames = 135,
    void Function(int frame)? onFrame,
  }) async {
    // Longer warmup & sample windows reduce thermal/GC noise in medians & P95s.
    final effWarmup = warmupFrames < 30 ? 30 : warmupFrames;
    final effMeasured = (measuredFrames * 1.5).round().clamp(36, 240);
    final stats = FrameStats();
    final monitor = FrameTimingMonitor()..jankThresholdMs = FrameBudget.fps60Ms;
    final buildUs = <double>[];
    final rasterUs = <double>[];
    final paintMsList = <double>[];
    final lightMsList = <double>[];
    final totalFrames = effWarmup + effMeasured;
    var tickCount = 0;
    final doneCompleter = Completer<void>();

    void onTimings(List<ui.FrameTiming> timings) {
      for (final t in timings) {
        if (tickCount >= effWarmup && buildUs.length < effMeasured) {
          buildUs.add(t.buildDuration.inMicroseconds.toDouble());
          rasterUs.add(t.rasterDuration.inMicroseconds.toDouble());
        }
      }
      monitor.record(timings);
    }

    WidgetsBinding.instance.addTimingsCallback(onTimings);
    final rssBefore = ProcessInfo.currentRss;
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
        lightingResolutionScale: lightingResolutionScale,
        showFpsOverlay: showFpsOverlay,
        onPostTick: (_, __) {
          onFrame?.call(tickCount);
          if (tickCount >= effWarmup && paintMsList.length < effMeasured) {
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
      const Duration(seconds: 45),
      onTimeout: () {},
    );
    // Allow final FrameTiming callback batch to flush.
    await Future<void>.delayed(const Duration(milliseconds: 140));
    WidgetsBinding.instance.removeTimingsCallback(onTimings);

    setState(() => _activeScene = null);
    world.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 120));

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
    final maxPaint = paintMsList.isEmpty ? 0.0 : paintMsList.reduce(math.max);
    final maxLight = lightMsList.isEmpty ? 0.0 : lightMsList.reduce(math.max);
    final rssAfter = ProcessInfo.currentRss;
    final rssDeltaMb = (rssAfter - rssBefore) / (1024.0 * 1024.0);
    final uiMed = buildStats?.medianMs ?? 0.0;
    final uiP95 = buildStats?.p95Ms ?? 0.0;
    final uiP99 = buildStats?.p99Ms ?? 0.0;
    final gpuMed = rasterStats.medianMs;
    final gpuP95 = rasterStats.p95Ms;
    final gpuP99 = rasterStats.p99Ms;
    final worstP95 = math.max(uiP95, gpuP95);
    final worstMed = math.max(uiMed, gpuMed);
    double stdDev(List<double> us) {
      if (us.length < 2) return 0;
      final mean = us.reduce((a, b) => a + b) / us.length;
      var sum = 0.0;
      for (final x in us) {
        final d = x - mean;
        sum += d * d;
      }
      return math.sqrt(sum / us.length) / 1000.0;
    }
    final uiStdMs = stdDev(buildUs);
    final gpuStdMs = stdDev(rasterUs);
    final (grade, gradeCode) = worstP95 <= (1000.0 / 144.0) && jank144 == 0 && rssDeltaMb < 25.0
        ? ('144FPS_LOCK', 144)
        : (worstP95 <= FrameBudget.fps120Ms && jank120 == 0
              ? ('120FPS_LOCK', 120)
              : (worstP95 <= FrameBudget.fps60Ms && jank60 == 0
                    ? ('60FPS_LOCK', 60)
                    : (worstMed <= 33.33
                          ? ('OVER_60_JANK', 30)
                          : ('CRITICAL_DROP', 0))));
    // ignore: avoid_print
    print(
      'ZARVAN_SCENE:$id|UI=${uiMed.toStringAsFixed(2)}|GPU=${gpuMed.toStringAsFixed(2)}|P95=${gpuP95.toStringAsFixed(2)}|j60=$jank60/${rasterStats.count}|grade=$grade|dRSS=${rssDeltaMb.toStringAsFixed(1)}MB',
    );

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
      rssBytesAfter: rssAfter,
      evaluateFrameBudget: true,
      extraMetrics: {
        'uiBuildMedianMs': uiMed,
        'uiBuildP95Ms': uiP95,
        'uiBuildP99Ms': uiP99,
        'uiBuildMaxMs': buildStats?.maxMs ?? 0,
        'gpuRasterMedianMs': gpuMed,
        'gpuRasterP95Ms': gpuP95,
        'gpuRasterP99Ms': gpuP99,
        'gpuRasterMaxMs': rasterStats.maxMs,
        'cpuPaintAvgMs': avgPaint,
        'cpuPaintMaxMs': maxPaint,
        'cpuLightingAvgMs': avgLight,
        'cpuLightingMaxMs': maxLight,
        'jankFramesOver60fps': jank60,
        'jankFramesOver120fps': jank120,
        'jankFramesOver144fps': jank144,
        'totalMeasuredFrames': rasterStats.count,
        'uiBuildStdDevMs': uiStdMs,
        'gpuRasterStdDevMs': gpuStdMs,
        'rssDeltaMb': rssDeltaMb,
        'gradeCode': gradeCode,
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
    for (final n in const [10000]) {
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

    // WorldSnapshot restore (n=5000, 10% dirty)
    {
      const n = 5000;
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final posStore = w.componentsOf<Position>();
      final velStore = w.componentsOf<Velocity>();
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        posStore.set(e, Position(i.toDouble(), i.toDouble()));
        velStore.set(e, Velocity(1, -1));
      }
      final snap = WorldSnapshot.capture(w);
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

    for (final n in const [5000]) {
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
    for (final n in const [10000]) {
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 24,
          measuredFrames: 75,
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
          warmupFrames: 10,
          measuredFrames: 45,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 10,
          measuredFrames: 36,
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
          warmupFrames: 16,
          measuredFrames: 75,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.08) * 200.0;
            cam.y = halfH + math.cos(f * 0.06) * 140.0;
          },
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
          warmupFrames: 16,
          measuredFrames: 75,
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
          warmupFrames: 10,
          measuredFrames: 36,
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

    // --- 12 AGGRESSIVE BLIND-SPOT & PROFESSIONAL STRESS BENCHMARKS (90 total) ---

    // Pre-build 8 distinct atlas images for multi-atlas texture-bind thrash testing.
    final extraAtlases = <String>[];
    for (var k = 0; k < 8; k++) {
      final aid = 'thrash_$k';
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      final col = Color.fromARGB(
        255,
        (60 + k * 27) % 255,
        (110 + k * 43) % 255,
        (200 - k * 21).clamp(40, 255),
      );
      c.drawRect(const Rect.fromLTWH(0, 0, 16, 16), Paint()..color = col);
      final aImg = await rec.endRecording().toImage(16, 16);
      registry.register(aid, SpriteAtlas(aImg, const {'t': Rect.fromLTWH(0, 0, 16, 16)}));
      extraAtlases.add(aid);
    }

    // A1. Per-frame GC / allocator churn: spawn 1,000 + destroy 1,000 entities every rendered frame!
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 35.0, (i % 3 - 1) * 25.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      final transient = <EntityId>[];
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.gc_churn.spawn_despawn_live_5k',
          name: 'STRESS GC Churn (spawn+destroy 1k/frame + 5k live)',
          entityCount: 6000,
          world: w,
          registry: registry,
          warmupFrames: 16,
          measuredFrames: 75,
          onFrame: (f) {
            for (final id in transient) {
              w.destroy(id);
            }
            transient.clear();
            for (var i = 0; i < 1000; i++) {
              final id = w.spawn();
              final (sx, sy) = fullGrid((i + f * 13) % 1000, 1000);
              w.setComponent(id, Position(sx, sy));
              w.setComponent(id, Velocity(25.0, -20.0));
              w.setComponent(id, Sprite('a', 'tile0', scaleX: 0.5, scaleY: 0.5));
              transient.add(id);
            }
          },
        ),
      );
    }

    // A2. Multi-atlas texture-bind thrash (10k sprites across 8 separate ui.Images & 8 z-layers)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 10000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite(extraAtlases[i % 8], 't', scaleX: 0.6, scaleY: 0.6, zIndex: i % 8));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.multi_atlas_thrash.8_atlases',
          name: 'STRESS Multi-Atlas Thrash (10k sprites, 8 images x 8z)',
          entityCount: 10000,
          world: w,
          registry: registry,
          warmupFrames: 16,
          measuredFrames: 75,
        ),
      );
    }

    // A3. Alpha Overdraw Torture (10x full-screen translucent layers + 5k semi-transparent bullets)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 10; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(
          e,
          Sprite(
            extraAtlases[i % 8],
            't',
            scaleX: (viewW / 16.0) + 1.0,
            scaleY: (viewH / 16.0) + 1.0,
            tintArgb: 0x38FFFFFF,
            zIndex: i,
          ),
        );
      }
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 1.5, scaleY: 1.5, tintArgb: 0x59FFFFFF, zIndex: 10));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.alpha_overdraw.10x_fullscreen',
          name: 'STRESS Alpha Overdraw (10x fullscreen + 5k translucent)',
          entityCount: 5010,
          world: w,
          registry: registry,
          warmupFrames: 16,
          measuredFrames: 45,
        ),
      );
    }

    // A4. Rotation Chaos (20,000 rotating + mixed scale + tinted sprites updated EVERY frame)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final sprites = <Sprite>[];
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000);
        w.setComponent(e, Position(sx, sy));
        final sp = Sprite(
          'a',
          'tile1',
          scaleX: i.isEven ? 0.65 : -0.65,
          scaleY: i % 3 == 0 ? 0.9 : 0.45,
          rotation: i * 0.1,
          tintArgb: i % 4 == 0 ? 0xFFFF9944 : null,
        );
        sprites.add(sp);
        w.setComponent(e, sp);
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.rotation_chaos.20k_sprites',
          name: 'STRESS Rotation Chaos (20k rotating/mixed sprites)',
          entityCount: 20000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            final d = f * 0.08;
            for (var i = 0; i < sprites.length; i++) {
              sprites[i].rotation = d + (i & 63) * 0.1;
            }
          },
        ),
      );
    }

    // A5. ClipShape soft cutout/reveal storm (16 reveal + 16 cutout w/ softness=6 over 5k moving sprites)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 30.0, (i % 3 - 1) * 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.8, scaleY: 0.8));
      }
      for (var i = 0; i < 32; i++) {
        final c = w.spawn();
        final (cx, cy) = fullGrid(i, 32, pad: 24);
        w.setComponent(c, Position(cx, cy));
        w.setComponent(
          c,
          ClipShape(
            isCircle: i.isEven,
            radius: i < 16 ? 70 : 28,
            width: i < 16 ? 120 : 52,
            height: i < 16 ? 120 : 52,
            mode: i < 16 ? ClipShapeMode.reveal : ClipShapeMode.cutout,
            softness: 6.0,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.clip_cutout_storm.32_soft',
          name: 'STRESS ClipShape Storm (16 reveal + 16 soft cutout)',
          entityCount: 5032,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 45,
        ),
      );
    }

    // A6. Full Shader Post-FX + 32 flickering lights + DayNight + ScreenTint + zoom/shake
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(LightFlickerSystem());
      final cycle = DayNightCycle(hour: 21.0, dayLengthSeconds: 18, weather: Weather.rain, weatherIntensity: 0.85);
      for (var i = 0; i < 15000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 15000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.6, scaleY: 0.6));
      }
      for (var i = 0; i < 32; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 32, pad: 16);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, flickerSpeed: 4.0 + (i % 5), flickerAmount: 0.3));
      }
      final tintE = w.spawn();
      w.setComponent(tintE, ScreenTint(0x28001833));
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.shader_fx_multi.postfx_chain',
          name: 'STRESS PostFX Chain (15k+32flicker+DayNight+zoom)',
          entityCount: 15033,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.5,
          dayNightCycle: cycle,
          postFx: const ShaderPostFx(
            bloom: 0.55,
            chromaticAberration: 2.0,
            scanlines: 0.4,
            curvature: 0.5,
            phosphorMask: 0.2,
            vignette: 0.5,
            grain: 0.05,
          ),
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.25) * 18.0;
            cam.y = halfH + math.cos(f * 0.31) * 18.0;
            cam.zoom = 0.9 + math.sin(f * 0.12) * 0.2;
          },
        ),
      );
    }

    // A7. Dynamic Text Mutation (500 labels changing string EVERY frame — TextPainterCache torture!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final labels = <zr.Text>[];
      for (var i = 0; i < 500; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 500, pad: 12);
        w.setComponent(e, Position(tx, ty));
        final t = zr.Text('D$i', fontSize: 9);
        labels.add(t);
        w.setComponent(e, t);
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.text_mutation.dynamic_500',
          name: 'STRESS Dynamic Text (500 mutating labels/frame)',
          entityCount: 500,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            for (var i = 0; i < labels.length; i++) {
              labels[i].text = '${f * 7 + i}';
            }
          },
        ),
      );
    }

    // A8. StaticTileMapCache under rapid pan + zoom (512x512 map + 5k moving sprites)
    {
      final w = World(width: 8192, height: 8192, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final tiles = List<int>.generate(512 * 512, (i) => ((i * 7 + i ~/ 512) % 3 == 0) ? 1 : 0);
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-4096 + halfW, -4096 + halfH));
      w.setComponent(
        mapE,
        TileMap(cols: 512, rows: 512, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}),
      );
      w.setComponent(mapE, StaticTileMapCache(chunkSizeCells: 8));
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.65, scaleY: 0.65));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.tilemap_cache_zoom.512x512',
          name: 'STRESS StaticTileMapCache (512x512 pan+zoom+5k)',
          entityCount: 5001,
          world: w,
          registry: registry,
          camera: cam,
          warmupFrames: 16,
          measuredFrames: 45,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.1) * 450.0;
            cam.y = halfH + math.cos(f * 0.08) * 450.0;
            cam.zoom = 0.45 + 0.85 * (0.5 + 0.5 * math.sin(f * 0.12));
          },
        ),
      );
    }

    // A9. Physics worst-case: 10k bodies packed densely into one brawl zone (CPU)
    {
      final w = World(width: 2000, height: 2000, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final rng = WorldRandom(seed);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(1000.0 + (i % 100) * 6.0, 1000.0 + (i ~/ 100) * 6.0));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 60, (rng.nextDouble() - 0.5) * 60));
        w.setComponent(e, Collider(3.2));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.stress.physics_worst_case.10k_dense',
          suite: 'physics',
          name: 'STRESS Physics Worst-Case (10k tight cluster)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 6,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // A10. PackedBroadphaseJob on 50,000 bodies
    {
      const n = 50000;
      final ids = Int32List(n);
      final positions = Float64List(n * 2);
      final rng = WorldRandom(seed);
      for (var i = 0; i < n; i++) {
        ids[i] = i;
        positions[i * 2] = rng.nextDouble() * 4096.0;
        positions[i * 2 + 1] = rng.nextDouble() * 4096.0;
      }
      final job = PackedBroadphaseJob();
      results.add(
        runBenchmarkCase(
          id: 'mobile.stress.physics_isolate_broadphase.50k',
          suite: 'physics',
          name: 'STRESS PackedBroadphaseJob (50k packed bodies)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          unit: 'ms/pass',
          body: () {
            final inp = PackedBroadphaseInput.pack(
              cellSize: 32,
              worldWidth: 4096,
              ids: ids,
              positions: positions,
            );
            job.run(inp);
          },
        ),
      );
    }

    // A11. ECS sparse query3 + EventBus dispatch (200k entities)
    {
      final w = World(width: 10000, height: 10000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < 200000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.05, (i % 500) * 1.0));
        if (i % 5 == 0) w.setComponent(e, Velocity(1.0, 0.5));
        if (i % 20 == 0) w.setComponent(e, Collider(4));
      }
      final bus = EventBus();
      var received = 0;
      bus.on<int>((_) => received++);
      results.add(
        runBenchmarkCase(
          id: 'mobile.stress.ecs_query_churn.200k_sparse',
          suite: 'ecs',
          name: 'STRESS ECS query3 (200k sparse) + 10k EventBus',
          entityCount: 200000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/pass',
          body: () {
            var acc = 0.0;
            for (final (id, p, v, c) in w.query3<Position, Velocity, Collider>()) {
              acc += p.x + v.y + c.radius;
              bus.emit(id);
            }
            bus.flush();
            if (acc == -1.0 || received < 0) throw StateError('unreachable');
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // A12. TITAN Apocalypse v2 (the absolute final boss — 100% fullscreen)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      w.addSystem(ParticleSystem());
      w.addSystem(LightFlickerSystem());
      w.addSystem(HitFlashSystem());
      final cycle = DayNightCycle(hour: 21.5, dayLengthSeconds: 20, weather: Weather.rain, weatherIntensity: 0.75);
      for (var i = 0; i < 3; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(e, ParallaxLayer('a', 'tile0', scrollFactorX: 0.1 + i * 0.15, tileX: true, tileY: true, zIndex: -20 + i));
      }
      final rng = WorldRandom(seed);
      final rotSprites = <Sprite>[];
      final flashes = <HitFlash>[];
      for (var i = 0; i < 30000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 30000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 35, (rng.nextDouble() - 0.5) * 35));
        final m = i % 6;
        final sp = Sprite(
          extraAtlases[i % 4],
          't',
          scaleX: m < 2 ? 0.5 : (m < 4 ? -0.5 : 0.7),
          scaleY: m < 4 ? 0.5 : 0.35,
          zIndex: i % 24,
          tintArgb: m == 5 ? 0xFFFF8844 : null,
        );
        if (i < 6000) rotSprites.add(sp);
        w.setComponent(e, sp);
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
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 90, (rng.nextDouble() - 0.5) * 90));
        w.setComponent(e, Collider(2.0));
      }
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 8000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 8000);
        w.setComponent(e, Position(shx, shy));
        w.setComponent(e, Shape(kind: kinds[i % 4], width: 5, height: 5, rotation: (i % 6) * 0.5, colorArgb: 0xFF66EEFF));
      }
      for (var i = 0; i < 400; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 400);
        w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 12, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 24; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 24, pad: 18);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, castsShadows: true, useGpuShadows: true, flickerSpeed: 4.0, flickerAmount: 0.25));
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
      final dynTexts = <zr.Text>[];
      for (var i = 0; i < 200; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 200, pad: 10);
        w.setComponent(e, Position(tx, ty));
        final t = zr.Text('A$i', fontSize: 8);
        dynTexts.add(t);
        w.setComponent(e, t);
      }
      for (var i = 0; i < 30; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 6) * (viewW / 6), (i ~/ 6) * (viewH / 5)));
        w.setComponent(e, NineSliceSprite('a', 'tile0', width: 28, height: 18, insetLeft: 3, insetTop: 3, insetRight: 3, insetBottom: 3, zIndex: 25));
      }
      final tintE = w.spawn();
      w.setComponent(tintE, ScreenTint(0x20001833));
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.titan.apocalypse_v2.90k',
          name: 'TITAN Apocalypse v2 (30k+4atlas+5kcol+8ksh+24G+FX)',
          entityCount: 44158,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.5,
          dayNightCycle: cycle,
          showFpsOverlay: true,
          postFx: const ShaderPostFx(
            bloom: 0.5,
            chromaticAberration: 1.5,
            scanlines: 0.3,
            curvature: 0.4,
            vignette: 0.45,
            grain: 0.04,
          ),
          warmupFrames: 10,
          measuredFrames: 24,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.14) * 28.0;
            cam.y = halfH + math.cos(f * 0.19) * 28.0;
            final v = (f % 100) / 100.0;
            for (var i = 0; i < rotSprites.length; i++) {
              rotSprites[i].rotation = f * 0.08 + (i & 31) * 0.2;
            }
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.03) + v) % 1.0;
            }
            for (var i = 0; i < dynTexts.length; i++) {
              dynTexts[i].text = '${f * 3 + i}';
            }
            if (f % 4 == 0) {
              for (var i = f % 4; i < flashes.length; i += 4) {
                flashes[i].remaining = 0.12;
              }
            }
          },
        ),
      );
    }

    // --- 10 BRUTAL UN-TESTED SLOW-PATH & CEILING BENCHMARKS (100 total) ---

    // B1. 10,000 animated HudBars updating every frame fullscreen
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final bars = <HudBar>[];
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 10000);
        w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 6, height: 2, value: (i % 10) / 10.0, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.hudbar_hell.10k_anim',
          name: 'BRUTAL HudBar Hell (10k animated bars)',
          entityCount: 10000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.01) + v) % 1.0;
            }
          },
        ),
      );
    }

    // B2. 1,000 NineSliceSprite panels fullscreen
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const cols = 20;
      const rows = 50;
      final cw = viewW / cols;
      final ch = viewH / rows;
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % cols) * cw, (i ~/ cols) * ch));
        w.setComponent(
          e,
          NineSliceSprite(
            'a',
            i.isEven ? 'tile1' : 'tile0',
            width: cw - 1,
            height: ch - 1,
            insetLeft: 3,
            insetTop: 3,
            insetRight: 3,
            insetBottom: 3,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.nineslice_storm.1k_panels',
          name: 'BRUTAL NineSlice Storm (1k fullscreen UI panels)',
          entityCount: 1000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B3. 5,000 dashed Shapes (unbatched computeMetrics().extractPath slow path!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond];
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(
          e,
          Shape(
            kind: kinds[i % 3],
            width: 10,
            height: 10,
            strokeWidth: 1.5,
            dashLength: 3,
            gapLength: 2,
            colorArgb: 0xFFFFAA33,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.shape_dashed_5k',
          name: 'BRUTAL Dashed Shapes (5k computeMetrics paths)',
          entityCount: 5000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B4. 1,000 ShapeKind.ribbon trails (32 pts each, quadratic Bezier!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final pts = <double>[
        for (var k = 0; k < 16; k++) ...[k * 2.5 - 18.0, math.sin(k * 0.7) * 6.0],
      ];
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 1000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(
          e,
          Shape(
            kind: ShapeKind.ribbon,
            width: 40,
            height: 16,
            strokeWidth: 2.0,
            points: pts,
            colorArgb: 0xFF44FFEE,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.ribbon_trails.1k_x16',
          name: 'BRUTAL Ribbon Trails (1k x 16-pt Bezier paths)',
          entityCount: 1000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B5. 64 unshadowed lights with singlePassLighting: true fullscreen
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.8, scaleY: 0.8));
      }
      for (var i = 0; i < 64; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 64, pad: 12);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 130));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.lighting_64_single_pass',
          name: 'BRUTAL 64 Lights (singlePassLighting + 5k sprites)',
          entityCount: 5064,
          world: w,
          registry: registry,
          ambientBrightness: 0.25,
          singlePassLighting: true,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B6. 64 GPU shadow-casting lights + walled 64x64 map + 5k sprites
    {
      final w = World(width: viewW, height: viewH, seed: seed);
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
        final (sx, sy) = fullGrid(i, 5000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.75, scaleY: 0.75));
      }
      for (var i = 0; i < 64; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 64, pad: 12);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 140, castsShadows: true, useGpuShadows: true));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.lighting_64_gpu_shadows',
          name: 'BRUTAL 64 GPU Shadow Lights + 5k sprites',
          entityCount: 5064,
          world: w,
          registry: registry,
          ambientBrightness: 0.25,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B7. 3,000 ParticleEmitters + wind + 10k sprites
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(ParticleSystem());
      w.addSystem(MovementSystem());
      final wind = w.spawn();
      w.setComponent(wind, Position(halfW, halfH));
      w.setComponent(wind, ParticleForces(isWind: true, windDirection: 0.6, strength: 180));
      for (var i = 0; i < 3000; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 3000);
        w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 20, lifetimeMin: 0.3, lifetimeMax: 0.7));
      }
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 10000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.55, scaleY: 0.55));
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.particle_hell_3k_em',
          name: 'BRUTAL Particle Hell (3k emitters + wind + 10k)',
          entityCount: 13000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // B8. Animated TileMap 256x256 (bypasses StaticTileMapCache) + rapid pan/zoom
    {
      final w = World(width: 4096, height: 4096, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(TileAnimationSystem());
      final tiles = List<int>.generate(256 * 256, (i) => (i % 2 == 0) ? 1 : 0);
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-2048 + halfW, -2048 + halfH));
      w.setComponent(
        mapE,
        TileMap(
          cols: 256,
          rows: 256,
          tileWidth: 16,
          tileHeight: 16,
          tiles: tiles,
          solidTileIds: const {1},
          atlasId: 'a',
          regionByTileId: const {0: 'tile0', 1: 'tile1'},
          tileAnimations: const {1: [1, 0, 1]},
        ),
      );
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'mobile.brutal.tilemap_animated_256',
          name: 'BRUTAL Animated TileMap 256x256 (pan+zoom)',
          entityCount: 256 * 256,
          world: w,
          registry: registry,
          camera: cam,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.12) * 260.0;
            cam.y = halfH + math.cos(f * 0.09) * 260.0;
            cam.zoom = 0.6 + 0.55 * (0.5 + 0.5 * math.sin(f * 0.15));
          },
        ),
      );
    }

    // B9. WorldSnapshot capture + 100% dirty restoreInto (10k entities)
    {
      const n = 10000;
      final w = World(width: 8000, height: 8000, seed: seed);
      registerCoreComponents(w);
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.5, (i % 200) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        w.setComponent(e, Collider(4));
      }
      final snap = WorldSnapshot.capture(w);
      results.add(
        runBenchmarkCase(
          id: 'mobile.brutal.snapshot_restore_100pct.10k',
          suite: 'ecs',
          name: 'BRUTAL WorldSnapshot.restoreInto (100% dirty, 10k)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          unit: 'ms/restore',
          body: () {
            final pos = w.componentsOf<Position>();
            for (var i = 0; i < pos.length; i++) {
              pos.denseAt(i).x += 1.0;
            }
            snap.restoreInto(w);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // B10. WorldDeltaExporter + jsonEncode (25k entities, 50% dirty)
    {
      const n = 25000;
      final w = World(width: 12000, height: 12000, seed: seed);
      registerCoreComponents(w);
      final ids = <EntityId>[];
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.3, (i % 250) * 2.0));
        w.setComponent(e, Velocity(1.0, 0.5));
        ids.add(e);
      }
      final exporter = WorldDeltaExporter()..export(w);
      final dirty = ids.sublist(0, n ~/ 2);
      var tick = 0;
      results.add(
        runBenchmarkCase(
          id: 'mobile.brutal.world_delta_heavy.25k_50pct',
          suite: 'ecs',
          name: 'BRUTAL WorldDeltaExporter + jsonEncode (25k, 50% dirty)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 4,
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

    // --- 20 UNITY-2D-COMPETITIVE PRO BENCHMARKS (110 total!) ---

    // U2D-1. Vampire Survivors Swarm (25k moving enemies + HitFlash + XP gems + HudBars + collision)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      w.addSystem(HitFlashSystem());
      final rng = WorldRandom(seed);
      final flashes = <HitFlash>[];
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 45, (rng.nextDouble() - 0.5) * 45));
        w.setComponent(e, Sprite(extraAtlases[i % 4], 't', scaleX: 0.5, scaleY: 0.5));
        if (i < 2000) {
          final hf = HitFlash(remaining: (i % 6 == 0) ? 0.14 : 0.0);
          flashes.add(hf);
          w.setComponent(e, hf);
        }
        if (i < 3000) {
          w.setComponent(e, Collider(2.0));
        }
      }
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (gx, gy) = fullGrid(i, 5000);
        w.setComponent(e, Position(gx, gy));
        w.setComponent(e, Shape(kind: ShapeKind.diamond, width: 4, height: 4, colorArgb: 0xFF44FFAA));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'unity2d.vampire_survivors.25k_swarm',
          name: 'UNITY2D Vampire Survivors (20k+3kcol+2kflash+5kXP)',
          entityCount: 25000,
          world: w,
          registry: registry,
          camera: cam,
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.08) * 20.0;
            cam.y = halfH + math.cos(f * 0.07) * 20.0;
            if (f % 5 == 0) {
              for (var i = f % 4; i < flashes.length; i += 4) {
                flashes[i].remaining = 0.12;
              }
            }
          },
        ),
      );
    }

    // U2D-2. Bullet Hell 60k spiraling bullets + PostFX Bloom
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final vels = <Velocity>[];
      for (var i = 0; i < 60000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 60000);
        w.setComponent(e, Position(bx, by));
        final a = (i % 360) * 0.0174533;
        final v = Velocity(math.cos(a) * 60.0, math.sin(a) * 60.0);
        if (i < 10000) vels.add(v);
        w.setComponent(e, v);
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.35, scaleY: 0.35, tintArgb: i.isEven ? 0xFFFF4488 : 0xFF44DDFF));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.bullet_hell.60k_ring_spiral',
          name: 'UNITY2D Bullet Hell (60k spiral bullets + Bloom)',
          entityCount: 60000,
          world: w,
          registry: registry,
          postFx: const ShaderPostFx.bloomOnly(intensity: 0.45),
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            final d = f * 0.06;
            for (var i = 0; i < vels.length; i++) {
              final a = d + (i & 63) * 0.1;
              vels[i].x = math.cos(a) * 65.0;
              vels[i].y = math.sin(a) * 65.0;
            }
          },
        ),
      );
    }

    // U2D-3. Platformer Huge Level (1024x1024 StaticTileMapCache + 5 Parallax + 1k enemies + 16L + DayNight)
    {
      final w = World(width: 16384, height: 16384, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(LightFlickerSystem());
      final cycle = DayNightCycle(hour: 18.5, dayLengthSeconds: 30, weather: Weather.fog, weatherIntensity: 0.4);
      for (var i = 0; i < 5; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(e, ParallaxLayer('a', i.isEven ? 'tile0' : 'tile1', scrollFactorX: 0.1 + i * 0.15, tileX: true, tileY: true, zIndex: -20 + i));
      }
      final tiles = List<int>.generate(1024 * 1024, (i) => (i % 7 == 0) ? 1 : 0);
      final mapE = w.spawn();
      w.setComponent(mapE, Position(-8192 + halfW, -8192 + halfH));
      w.setComponent(mapE, TileMap(cols: 1024, rows: 1024, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1}, atlasId: 'a', regionByTileId: const {1: 'tile1'}));
      w.setComponent(mapE, StaticTileMapCache(chunkSizeCells: 8));
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 1000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 40.0, 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.9, scaleY: 0.9));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 170, flickerSpeed: 2.5, flickerAmount: 0.2));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'unity2d.platformer.huge_level_1024',
          name: 'UNITY2D Platformer (1M map+5 parallax+1k+16L)',
          entityCount: 1022,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.65,
          dayNightCycle: cycle,
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.09) * 320.0;
            cam.y = halfH + math.cos(f * 0.07) * 200.0;
            cam.zoom = 0.75 + 0.35 * math.sin(f * 0.1);
          },
        ),
      );
    }

    // U2D-4. RTS Army (20k units across 4 atlases + 2k HudBars + 1k selection rings + collision)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      final rng = WorldRandom(seed);
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 30, (rng.nextDouble() - 0.5) * 30));
        w.setComponent(e, Sprite(extraAtlases[i % 4], 't', scaleX: 0.45, scaleY: 0.45));
        if (i < 2000) {
          w.setComponent(e, Collider(2.0));
          w.setComponent(e, HudBar(width: 8, height: 2, value: 0.7, maxValue: 1.0));
        }
        if (i < 1000) {
          w.setComponent(e, Shape(kind: ShapeKind.ring, width: 10, height: 10, strokeWidth: 1.2, colorArgb: 0xFF44FF44));
        }
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.rts_army.20k_units_selection',
          name: 'UNITY2D RTS Army (20k+4 team+2k bars+1k rings)',
          entityCount: 20000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // U2D-5. Sprite Animation System (10k entities running AnimationSystem)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(AnimationSystem());
      final clip = AnimationClip('run', const ['tile0', 'tile1'], frameDurationSeconds: 0.08);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 10000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile0', scaleX: 0.55, scaleY: 0.55));
        w.setComponent(e, AnimationState(clip, elapsed: (i % 8) * 0.02));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.sprite_animation.10k_animated',
          name: 'UNITY2D Sprite Animation (10k AnimationSystem)',
          entityCount: 10000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // U2D-6. Tower Defense CPU (64 A* 128x128 + 200 raycasts + 100 findNear)
    {
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      final rng = WorldRandom(seed);
      for (var r = 1; r < g - 1; r++) {
        for (var c = 1; c < g - 1; c++) {
          if (r % 3 == 0 && c % 3 == 0 && rng.nextDouble() < 0.65) tiles[r * g + c] = 1;
        }
      }
      final map = TileMap(cols: g, rows: g, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1});
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final hash = SpatialHash(cellSize: 32, worldWidth: 4000, expectedCapacity: 10000);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final x = (i % 100) * 32.0;
        final y = (i ~/ 100) * 32.0;
        w.setComponent(e, Position(x, y));
        w.setComponent(e, Collider(6));
        hash.insert(e, x, y);
      }
      final origin = Position(0, 0);
      results.add(
        runBenchmarkCase(
          id: 'unity2d.tower_defense.64_astar_200_rays',
          suite: 'physics',
          name: 'UNITY2D TowerDefense (64 A* + 200 rays + 100 near)',
          entityCount: 10000,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 4,
          unit: 'ms/wave',
          body: () {
            for (var p = 0; p < 64; p++) {
              findPath(map, origin, 8, 8 + (p % 16) * 6, (g - 2) * 16.0, (g - 2 - (p % 12) * 6) * 16.0);
            }
            for (var r = 0; r < 200; r++) {
              raycastEntities(w, fromX: r * 18.0, fromY: 0, toX: r * 18.0 + 400, toY: 900, spatialHash: hash, maxColliderRadius: 6);
            }
            for (var q = 0; q < 100; q++) {
              w.findNear(q * 35.0, q * 35.0, 140, spatialHash: hash);
            }
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // U2D-7. RigidBodyWorld2D Box2D-style stress (2,000 colliding rigid bodies)
    {
      final rw = RigidBodyWorld2D(
        leftBound: -halfW,
        rightBound: halfW,
        forces: [GravityForce(gy: 300), FluidDragForce()],
      );
      final rng = WorldRandom(seed);
      for (var i = 0; i < 2000; i++) {
        rw.add(
          RigidBody2D(
            x: (rng.nextDouble() - 0.5) * viewW,
            y: (rng.nextDouble() - 0.5) * viewH,
            vx: (rng.nextDouble() - 0.5) * 90,
            vy: (rng.nextDouble() - 0.5) * 90,
            radius: 4.0 + (i % 4),
          ),
        );
      }
      var t = 0.0;
      results.add(
        runBenchmarkCase(
          id: 'unity2d.physics_box2d_stress.2k_rigid',
          suite: 'physics',
          name: 'UNITY2D RigidBody2D (2k colliding rigid bodies)',
          entityCount: 2000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 6,
          unit: 'ms/tick',
          body: () {
            t += 1 / 60;
            rw.step(1 / 60, time: t);
          },
        ),
      );
    }

    // U2D-8. Cloth/Rope Sim (250 VerletRopes x 32 nodes = 8,000 nodes w/ forces)
    {
      final ropes = [
        for (var i = 0; i < 250; i++)
          VerletRope(
            nodeCount: 32,
            segmentLength: 10.0,
            forces: [GravityForce(gy: 240), FluidDragForce(), WindForce()],
          ),
      ];
      var t = 0.0;
      results.add(
        runBenchmarkCase(
          id: 'unity2d.cloth_rope_sim.250_ropes',
          suite: 'physics',
          name: 'UNITY2D Cloth/Rope (250 x 32 = 8k nodes)',
          entityCount: 8000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 8,
          unit: 'ms/tick',
          body: () {
            t += 1 / 60;
            for (var i = 0; i < ropes.length; i++) {
              final ax = (i % 15) * (viewW / 14);
              final ay = (i ~/ 15) * (viewH / 16);
              ropes[i].step(1 / 60, anchorX: ax, anchorY: ay, headX: ax + math.sin(t * 2 + i) * 55, headY: ay + 110, time: t);
            }
          },
        ),
      );
    }

    // U2D-9. Lighting Night City (128 dynamic flickering lights single-pass + 15k sprites + Bloom)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(LightFlickerSystem());
      final cycle = DayNightCycle(hour: 22.0, dayLengthSeconds: 20, weather: Weather.rain, weatherIntensity: 0.7);
      for (var i = 0; i < 15000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 15000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.55, scaleY: 0.55));
      }
      for (var i = 0; i < 128; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 128, pad: 8);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 100, flickerSpeed: 3.0 + (i % 4), flickerAmount: 0.25));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.lighting_night_city.128_lights',
          name: 'UNITY2D Night City (128 flickering L + 15k + Bloom)',
          entityCount: 15128,
          world: w,
          registry: registry,
          ambientBrightness: 0.45,
          dayNightCycle: cycle,
          singlePassLighting: true,
          postFx: const ShaderPostFx.bloomOnly(intensity: 0.45),
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // U2D-10. Particles Galaxy (5,000 emitters + wind + 10k sprites)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(ParticleSystem());
      w.addSystem(MovementSystem());
      final wind = w.spawn();
      w.setComponent(wind, Position(halfW, halfH));
      w.setComponent(wind, ParticleForces(isWind: true, windDirection: 0.9, strength: 200));
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 5000);
        w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 18, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 10000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.5, scaleY: 0.5));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.particles_galaxy.5k_emitters',
          name: 'UNITY2D Particle Galaxy (5k emitters + 10k)',
          entityCount: 15000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 24,
        ),
      );
    }

    // U2D-11. Overdraw TBDR Wall (20x fullscreen translucent layers + 10k translucent sprites)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 20; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(
          e,
          Sprite(extraAtlases[i % 8], 't', scaleX: (viewW / 16.0) + 1.0, scaleY: (viewH / 16.0) + 1.0, tintArgb: 0x24FFFFFF, zIndex: i),
        );
      }
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 10000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 1.4, scaleY: 1.4, tintArgb: 0x44FFFFFF, zIndex: 20));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.overdraw_particles.20x_fullscreen',
          name: 'UNITY2D Overdraw Wall (20x fullscreen + 10k alpha)',
          entityCount: 10020,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // U2D-12. Shader Heavy (30k mixed sprites + full 7-effect PostFX + zoom/shake)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 30000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 30000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite(extraAtlases[i % 4], 't', scaleX: i.isEven ? 0.5 : -0.5, scaleY: 0.45, zIndex: i % 8));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'unity2d.shader_heavy.all_fx_30k',
          name: 'UNITY2D Shader Heavy (30k + 4 atlas + PostFX All)',
          entityCount: 30000,
          world: w,
          registry: registry,
          camera: cam,
          postFx: const ShaderPostFx(
            bloom: 0.55,
            chromaticAberration: 2.0,
            scanlines: 0.4,
            curvature: 0.5,
            phosphorMask: 0.2,
            vignette: 0.5,
            grain: 0.05,
          ),
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.2) * 14.0;
            cam.y = halfH + math.cos(f * 0.25) * 14.0;
            cam.zoom = 0.92 + math.sin(f * 0.14) * 0.16;
          },
        ),
      );
    }

    // U2D-13. RPG Inventory UI (2,000 NineSlice + 1,000 HudBars + 1,000 dynamic mutating Text)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const cols = 40;
      const rows = 50;
      final cw = viewW / cols;
      final ch = viewH / rows;
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % cols) * cw, (i ~/ cols) * ch));
        w.setComponent(e, NineSliceSprite('a', i.isEven ? 'tile1' : 'tile0', width: cw - 1, height: ch - 1, insetLeft: 2, insetTop: 2, insetRight: 2, insetBottom: 2));
      }
      final bars = <HudBar>[];
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 1000, pad: 4);
        w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 10, height: 2, value: 0.5, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      final labels = <zr.Text>[];
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 1000, pad: 6);
        w.setComponent(e, Position(tx, ty));
        final t = zr.Text('I$i', fontSize: 7);
        labels.add(t);
        w.setComponent(e, t);
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.ui_rpg_inventory.2k_9s_1k_txt',
          name: 'UNITY2D RPG UI (2k NineSlice + 1k bar + 1k dynText)',
          entityCount: 4000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            final v = (f % 100) / 100.0;
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.02) + v) % 1.0;
            }
            for (var i = 0; i < labels.length; i++) {
              labels[i].text = '${f * 5 + i}';
            }
          },
        ),
      );
    }

    // U2D-14. Ribbon Bullet Trails (2,500 x 16-pt Bezier ribbons)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final pts = <double>[
        for (var k = 0; k < 16; k++) ...[k * 2.0 - 15.0, math.sin(k * 0.8) * 5.0],
      ];
      for (var i = 0; i < 2500; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 2500);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Shape(kind: ShapeKind.ribbon, width: 32, height: 12, strokeWidth: 1.5, points: pts, colorArgb: 0xFF44FFEE));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.ribbon_bullet_trails.2500_x16',
          name: 'UNITY2D Ribbon Trails (2.5k x 16-pt Bezier)',
          entityCount: 2500,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // U2D-15. ECS Live Destroy Churn (50k live + spawn/destroy 5k EVERY frame!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      for (var i = 0; i < 50000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 50000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 20.0, (i % 3 - 1) * 15.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.35, scaleY: 0.35));
      }
      final transient = <EntityId>[];
      results.add(
        await _runRenderScene(
          id: 'unity2d.ecs_destroy_churn.50k_5k_per_frame',
          name: 'UNITY2D ECS Churn (50k live + 5k spawn/del per frame)',
          entityCount: 55000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
          onFrame: (f) {
            for (final id in transient) {
              w.destroy(id);
            }
            transient.clear();
            for (var i = 0; i < 5000; i++) {
              final id = w.spawn();
              final (sx, sy) = fullGrid((i + f * 37) % 5000, 5000);
              w.setComponent(id, Position(sx, sy));
              w.setComponent(id, Velocity(25.0, -20.0));
              w.setComponent(id, Sprite('a', 'tile0', scaleX: 0.35, scaleY: 0.35));
              transient.add(id);
            }
          },
        ),
      );
    }

    // U2D-16. Quarter-Million Static Sprites (250,000!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 250000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 250000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.25, scaleY: 0.25));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.sprites_250k_static',
          name: 'UNITY2D 250,000 static sprites (fullscreen)',
          entityCount: 250000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 24,
        ),
      );
    }

    // U2D-17. Quarter-Million Moving Sprites (250,000!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      for (var i = 0; i < 250000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 250000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 15.0, (i % 3 - 1) * 12.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.25, scaleY: 0.25));
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.sprites_250k_moving',
          name: 'UNITY2D 250,000 moving sprites (fullscreen)',
          entityCount: 250000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 24,
        ),
      );
    }

    // U2D-18. 100,000 mixed filled + stroked + dashed Shapes fullscreen
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 100000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 100000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(
          e,
          Shape(
            kind: kinds[i % 4],
            width: 4,
            height: 4,
            strokeWidth: i % 3 == 0 ? 1.0 : 0,
            dashLength: i % 10 == 0 ? 2 : 0,
            gapLength: i % 10 == 0 ? 1 : 0,
            colorArgb: i.isEven ? 0xFF44AAFF : 0xFFFF7744,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'unity2d.shapes_100k_mixed',
          name: 'UNITY2D 100,000 mixed/stroked/dashed shapes',
          entityCount: 100000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 24,
        ),
      );
    }

    // U2D-19. Net Sync Burst (50k entities, 25% dirty WorldDeltaExporter + jsonEncode)
    {
      const n = 50000;
      final w = World(width: 20000, height: 20000, seed: seed);
      registerCoreComponents(w);
      final ids = <EntityId>[];
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.2, (i % 400) * 2.0));
        w.setComponent(e, Velocity(1.0, 0.5));
        ids.add(e);
      }
      final exporter = WorldDeltaExporter()..export(w);
      final dirty = ids.sublist(0, n ~/ 4);
      var tick = 0;
      results.add(
        runBenchmarkCase(
          id: 'unity2d.net_sync_burst.50k_delta_25pct',
          suite: 'ecs',
          name: 'UNITY2D Net Sync (50k, 25% dirty delta JSON)',
          entityCount: n,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 3,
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

    // U2D-20. Unity-2D Grand Finale (ALL systems simultaneously, 60k+ entities fullscreen!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(CollisionSystem());
      w.addSystem(ParticleSystem());
      w.addSystem(LightFlickerSystem());
      w.addSystem(HitFlashSystem());
      final cycle = DayNightCycle(hour: 21.0, dayLengthSeconds: 20, weather: Weather.rain, weatherIntensity: 0.75);
      for (var i = 0; i < 3; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(e, ParallaxLayer('a', 'tile0', scrollFactorX: 0.1 + i * 0.15, tileX: true, tileY: true, zIndex: -20 + i));
      }
      final rng = WorldRandom(seed);
      final rotSprites = <Sprite>[];
      final flashes = <HitFlash>[];
      for (var i = 0; i < 40000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 40000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 35, (rng.nextDouble() - 0.5) * 35));
        final m = i % 6;
        final sp = Sprite(extraAtlases[i % 4], 't', scaleX: m < 2 ? 0.45 : (m < 4 ? -0.45 : 0.65), scaleY: m < 4 ? 0.45 : 0.3, zIndex: i % 24, tintArgb: m == 5 ? 0xFFFF8844 : null);
        if (i < 8000) rotSprites.add(sp);
        w.setComponent(e, sp);
        if (i < 2500) {
          final hf = HitFlash(remaining: (i % 4 == 0) ? 0.15 : 0.0);
          flashes.add(hf);
          w.setComponent(e, hf);
        }
      }
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 10000);
        w.setComponent(e, Position(bx, by));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 90, (rng.nextDouble() - 0.5) * 90));
        w.setComponent(e, Collider(2.0));
      }
      const kinds = [ShapeKind.circle, ShapeKind.roundedRect, ShapeKind.diamond, ShapeKind.ring];
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final (shx, shy) = fullGrid(i, 10000);
        w.setComponent(e, Position(shx, shy));
        w.setComponent(e, Shape(kind: kinds[i % 4], width: 4, height: 4, rotation: (i % 6) * 0.5, colorArgb: 0xFF66EEFF));
      }
      for (var i = 0; i < 500; i++) {
        final e = w.spawn();
        final (px, py) = fullGrid(i, 500);
        w.setComponent(e, Position(px, py));
        w.setComponent(e, ParticleEmitter(rate: 12, lifetimeMin: 0.3, lifetimeMax: 0.6));
      }
      for (var i = 0; i < 32; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 32, pad: 14);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 160, castsShadows: true, useGpuShadows: true, flickerSpeed: 4.0, flickerAmount: 0.25));
      }
      final bars = <HudBar>[];
      for (var i = 0; i < 1000; i++) {
        final e = w.spawn();
        final (bx, by) = fullGrid(i, 1000, pad: 4);
        w.setComponent(e, Position(bx, by));
        final b = HudBar(width: 12, height: 2, value: 0.5, maxValue: 1.0);
        bars.add(b);
        w.setComponent(e, b);
      }
      final dynTexts = <zr.Text>[];
      for (var i = 0; i < 300; i++) {
        final e = w.spawn();
        final (tx, ty) = fullGrid(i, 300, pad: 8);
        w.setComponent(e, Position(tx, ty));
        final t = zr.Text('G$i', fontSize: 7);
        dynTexts.add(t);
        w.setComponent(e, t);
      }
      for (var i = 0; i < 50; i++) {
        final e = w.spawn();
        w.setComponent(e, Position((i % 10) * (viewW / 10), (i ~/ 10) * (viewH / 5)));
        w.setComponent(e, NineSliceSprite('a', 'tile0', width: 26, height: 16, insetLeft: 3, insetTop: 3, insetRight: 3, insetBottom: 3, zIndex: 25));
      }
      final tintE = w.spawn();
      w.setComponent(tintE, ScreenTint(0x20001833));
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'unity2d.grand_finale.all_systems_60k',
          name: 'UNITY2D GRAND FINALE (40k+10kcol+10ksh+32G+FX)',
          entityCount: 61886,
          world: w,
          registry: registry,
          camera: cam,
          ambientBrightness: 0.5,
          dayNightCycle: cycle,
          showFpsOverlay: true,
          postFx: const ShaderPostFx(
            bloom: 0.5,
            chromaticAberration: 1.5,
            scanlines: 0.3,
            curvature: 0.4,
            vignette: 0.45,
            grain: 0.04,
          ),
          warmupFrames: 10,
          measuredFrames: 24,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.16) * 26.0;
            cam.y = halfH + math.cos(f * 0.21) * 26.0;
            final v = (f % 100) / 100.0;
            for (var i = 0; i < rotSprites.length; i++) {
              rotSprites[i].rotation = f * 0.08 + (i & 31) * 0.2;
            }
            for (var i = 0; i < bars.length; i++) {
              bars[i].value = ((i * 0.03) + v) % 1.0;
            }
            for (var i = 0; i < dynTexts.length; i++) {
              dynTexts[i].text = '${f * 3 + i}';
            }
            if (f % 4 == 0) {
              for (var i = f % 4; i < flashes.length; i += 4) {
                flashes[i].remaining = 0.12;
              }
            }
          },
        ),
      );
    }

    // --- 20 INDUSTRY-STANDARD 2D ENGINE BENCHMARK ALGORITHMS (130 total!) ---

    // ALGO-1. Classic Bunnymark (gravity + bounce + live spawning 10k -> 30k)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      final rng = WorldRandom(seed);
      final vels = <Velocity>[];
      void spawnBatch(int count) {
        for (var i = 0; i < count; i++) {
          final e = w.spawn();
          w.setComponent(e, Position(rng.nextDouble() * viewW, rng.nextDouble() * (viewH * 0.4)));
          final v = Velocity((rng.nextDouble() - 0.5) * 200, (rng.nextDouble() - 0.5) * 120);
          vels.add(v);
          w.setComponent(e, v);
          w.setComponent(e, Sprite('a', i.isEven ? 'tile0' : 'tile1', scaleX: 0.45, scaleY: 0.45));
        }
      }
      spawnBatch(10000);
      results.add(
        await _runRenderScene(
          id: 'algo.bunnymark.ramp_10k_to_30k',
          name: 'ALGO Bunnymark (gravity + bounce, 10k->30k ramp)',
          entityCount: 30000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 45,
          onFrame: (f) {
            if (vels.length < 30000) spawnBatch(450);
            for (var i = 0; i < vels.length; i++) {
              vels[i].y += 12.0; // gravity
            }
          },
        ),
      );
    }

    // ALGO-2. ECS DOD Archetype Iteration (500k contiguous Position+Velocity)
    {
      const n = 500000;
      final w = World(width: 20000, height: 20000, seed: seed);
      registerCoreComponents(w);
      final pos = w.componentsOf<Position>();
      final vel = w.componentsOf<Velocity>();
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        pos.set(e, Position(i * 0.04, (i % 1000) * 1.0));
        vel.set(e, Velocity(1.0, -0.5));
      }
      results.add(
        runBenchmarkCase(
          id: 'algo.ecs.archetype_iter.500k',
          suite: 'ecs',
          name: 'ALGO ECS Contiguous Iteration (500k Pos+Vel)',
          entityCount: n,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/pass',
          body: () {
            var acc = 0.0;
            for (var i = 0; i < pos.length; i++) {
              final p = pos.denseAt(i);
              acc += p.x + p.y;
            }
            if (acc == -1.0) throw StateError('unreachable');
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // ALGO-3. ECS Structural Churn (20k component add/remove per pass)
    {
      const n = 20000;
      final w = World(width: 10000, height: 10000, seed: seed);
      registerCoreComponents(w);
      final ids = [for (var i = 0; i < n; i++) w.spawn()];
      final pos = w.componentsOf<Position>();
      final vel = w.componentsOf<Velocity>();
      for (final id in ids) {
        pos.set(id, Position(1.0, 2.0));
      }
      results.add(
        runBenchmarkCase(
          id: 'algo.ecs.structural_churn.20k',
          suite: 'ecs',
          name: 'ALGO ECS Structural Churn (20k add+remove comp)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/pass',
          body: () {
            for (final id in ids) {
              vel.set(id, Velocity(1.0, 1.0));
            }
            for (final id in ids) {
              vel.remove(id);
            }
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // ALGO-4. EventBus Typed Dispatch (100k events)
    {
      final bus = EventBus();
      var total = 0;
      bus.on<int>((e) => total += e);
      results.add(
        runBenchmarkCase(
          id: 'algo.ecs.event_dispatch.100k_typed',
          suite: 'ecs',
          name: 'ALGO EventBus Typed Dispatch (100k emit+flush)',
          entityCount: 100000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/100k',
          body: () {
            for (var i = 0; i < 100000; i++) {
              bus.emit(i);
            }
            bus.flush();
            if (total == -1) throw StateError('unreachable');
          },
        ),
      );
    }

    // ALGO-5. SpatialHash Pure Broadphase Scaling (100k bodies)
    {
      const n = 100000;
      final hash = SpatialHash(cellSize: 32, worldWidth: 8192, expectedCapacity: n);
      final rng = WorldRandom(seed);
      final xs = Float64List.fromList([for (var i = 0; i < n; i++) rng.nextDouble() * 8192]);
      final ys = Float64List.fromList([for (var i = 0; i < n; i++) rng.nextDouble() * 8192]);
      results.add(
        runBenchmarkCase(
          id: 'algo.physics.broadphase_hash.100k',
          suite: 'physics',
          name: 'ALGO SpatialHash Broadphase (100k bodies)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 8,
          unit: 'ms/pass',
          body: () {
            hash.clear();
            for (var i = 0; i < n; i++) {
              hash.insert(i, xs[i], ys[i]);
            }
            var pairs = 0;
            hash.forEachNearbyPair((_, __) => pairs++);
            if (pairs == -1) throw StateError('unreachable');
          },
        ),
      );
    }

    // ALGO-6. Narrowphase Circle Stack (5k tight colliding circles)
    {
      final w = World(width: 1200, height: 1200, seed: seed);
      registerCoreComponents(w);
      final move = MovementSystem();
      final col = CollisionSystem();
      final rng = WorldRandom(seed);
      for (var i = 0; i < 5000; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(300.0 + (i % 70) * 7.5, 300.0 + (i ~/ 70) * 7.5));
        w.setComponent(e, Velocity((rng.nextDouble() - 0.5) * 30, 20.0));
        w.setComponent(e, Collider(4.0));
      }
      results.add(
        runBenchmarkCase(
          id: 'algo.physics.narrowphase_stack.5k',
          suite: 'physics',
          name: 'ALGO Narrowphase Dense Stack (5k circles)',
          entityCount: 5000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () {
            move.update(w, 1 / 60);
            col.update(w, 1 / 60);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // ALGO-7. CCD High-Speed Sweep Raycasts (2,000 bullets vs 10k targets)
    {
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final hash = SpatialHash(cellSize: 32, worldWidth: 4000, expectedCapacity: 10000);
      for (var i = 0; i < 10000; i++) {
        final e = w.spawn();
        final x = (i % 100) * 36.0;
        final y = (i ~/ 100) * 36.0;
        w.setComponent(e, Position(x, y));
        w.setComponent(e, Collider(6));
        hash.insert(e, x, y);
      }
      results.add(
        runBenchmarkCase(
          id: 'algo.physics.ccd_sweep.2k_bullets',
          suite: 'physics',
          name: 'ALGO CCD Swept Raycasts (2k bullets vs 10k)',
          entityCount: 12000,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 10,
          unit: 'ms/2k_sweeps',
          body: () {
            for (var r = 0; r < 2000; r++) {
              final x = (r * 19.0) % 3600.0;
              final y = (r * 31.0) % 3600.0;
              raycastEntities(w, fromX: x, fromY: y, toX: x + 180.0, toY: y + 120.0, spatialHash: hash, maxColliderRadius: 6);
            }
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // ALGO-8. RigidBodyWorld2D Settled Stack (500 bodies, 4 solver iterations)
    {
      final rw = RigidBodyWorld2D(leftBound: 0, rightBound: viewW, forces: [GravityForce(gy: 400), FluidDragForce()]);
      for (var i = 0; i < 500; i++) {
        rw.add(RigidBody2D(x: 10.0 + (i % 25) * 14.0, y: 10.0 + (i ~/ 25) * 14.0, radius: 6.0));
      }
      results.add(
        runBenchmarkCase(
          id: 'algo.physics.rigid_stack.500_4iter',
          suite: 'physics',
          name: 'ALGO RigidBody Stack (500 bodies, 4 solver iters)',
          entityCount: 500,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () => rw.step(1 / 60, velocityIterations: 4),
        ),
      );
    }

    // P2-1. CollisionSystem with opt-in PackedBroadphaseJob (2k colliders)
    {
      final w = World(width: 2000, height: 2000);
      registerCoreComponents(w);
      w.addSystem(
        CollisionSystem(usePackedBroadphaseJob: true, packedJobThreshold: 256),
      );
      for (var i = 0; i < 2000; i++) {
        final e = w.spawn();
        w.componentsOf<Position>().set(
          e,
          Position((i % 50) * 16.0, (i ~/ 50) * 16.0),
        );
        w.componentsOf<Collider>().set(e, Collider(6));
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.collision_packed_job.2k',
          suite: 'physics',
          name: 'P2 CollisionSystem PackedBroadphaseJob (n=2000)',
          entityCount: 2000,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () => w.step(1 / 60),
        ),
      );
    }

    // P2-2. Extended Joints (hinge, prismatic, weld, wheel, gear, pulley)
    {
      final w = World(width: 2000, height: 2000);
      registerCoreComponents(w);
      registerJointComponents(w);
      w.addSystem(JointSystem());
      final kinds = [
        JointKind.hinge,
        JointKind.prismatic,
        JointKind.weld,
        JointKind.wheel,
        JointKind.gear,
        JointKind.pulley,
      ];
      for (var i = 0; i < 200; i++) {
        final a = w.spawn();
        final b = w.spawn();
        w.componentsOf<Position>().set(a, Position(i * 10.0, 20.0));
        w.componentsOf<Position>().set(b, Position(i * 10.0 + 40.0, 20.0));
        w.componentsOf<Velocity>().set(a, Velocity(10, 0));
        w.componentsOf<Velocity>().set(b, Velocity(0, 0));
        w.componentsOf<Joint>().set(
          a,
          Joint(
            kind: kinds[i % kinds.length],
            other: b,
            length: 40,
            minAngle: -1.0,
            maxAngle: 1.0,
            minTranslation: -20,
            maxTranslation: 20,
            motorSpeed: 2.0,
            maxMotorForce: 50,
            gearRatio: 1.5,
            pulleyAnchorAX: i * 10.0,
            pulleyAnchorAY: 0,
            pulleyTotalLength: 100,
          ),
        );
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.joints_extended.200',
          suite: 'physics',
          name: 'P2 Extended Joints (200 mixed constraints)',
          entityCount: 200,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () => w.step(1 / 60),
        ),
      );
    }

    // P2-3. NavMesh2D A* across 8x8 polygon grid (64 convex quads)
    {
      final polys = <NavPolygon2D>[];
      for (var r = 0; r < 8; r++) {
        for (var c = 0; c < 8; c++) {
          final id = r * 8 + c;
          final x0 = c * 20.0;
          final y0 = r * 20.0;
          polys.add(
            NavPolygon2D(
              id: id,
              vertices: [(x0, y0), (x0 + 20, y0), (x0 + 20, y0 + 20), (x0, y0 + 20)],
              neighbors: [
                if (c > 0) id - 1,
                if (c < 7) id + 1,
                if (r > 0) id - 8,
                if (r < 7) id + 8,
              ],
            ),
          );
        }
      }
      final mesh = NavMesh2D(polys);
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.navmesh_astar.64',
          suite: 'physics',
          name: 'P2 NavMesh2D A* (64 polygons, corner-to-corner)',
          entityCount: 64,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 25,
          unit: 'ms/query',
          body: () => mesh.findPath(fromX: 5, fromY: 5, toX: 155, toY: 155),
        ),
      );
    }

    // P2-4. RVO Multi-Agent Avoidance (64 agents)
    {
      final agents = [
        for (var i = 0; i < 64; i++)
          RvoAgent(
            x: (i % 8) * 28.0,
            y: (i ~/ 8) * 28.0,
            vx: 40.0,
            vy: 0.0,
            radius: 10.0,
          ),
      ];
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.rvo_avoidance.64',
          suite: 'physics',
          name: 'P2 RVO Avoidance (64 agents, 12 radial samples)',
          entityCount: 64,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/tick',
          body: () {
            for (var i = 0; i < agents.length; i++) {
              computeRvoVelocity(
                agent: agents[i],
                neighbors: agents,
                preferredVx: 40.0,
                preferredVy: 0.0,
              );
            }
          },
        ),
      );
    }

    // P2-5. Shape cubicBezier & texturedPolygon raster recording (100 shapes)
    {
      final bezier = Shape(
        kind: ShapeKind.cubicBezier,
        strokeWidth: 2.5,
        points: const [-20, 0, -10, -18, 10, 18, 20, 0],
        colorArgb: 0xFF00FFAA,
      );
      final texPoly = Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [-12, -12, 12, -12, 12, 12, -12, 12],
        uvs: const [0, 0, 1, 0, 1, 1, 0, 1],
      );
      final texImg = await _makeAtlasImage();
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.bezier_textured_shapes.100',
          suite: 'physics',
          name: 'P2 Shapes cubicBezier + texturedPolygon (100 draws)',
          entityCount: 100,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 15,
          unit: 'ms/pass',
          body: () {
            final rec = ui.PictureRecorder();
            final canvas = Canvas(rec);
            for (var i = 0; i < 50; i++) {
              final off = Offset((i % 10) * 32.0, (i ~/ 10) * 32.0);
              paintShape(canvas, bezier, off, 1.0);
              paintShape(canvas, texPoly, off, 1.0, texture: texImg);
            }
            rec.endRecording().dispose();
          },
        ),
      );
      texImg.dispose();
    }

    // P2-6. 8-bit Autotile + Blob47 + Isometric/Hex coord conversion (32x32)
    {
      final map = TileMap(
        cols: 32,
        rows: 32,
        tileWidth: 32,
        tileHeight: 16,
        tiles: [for (var i = 0; i < 1024; i++) (i % 3 == 0 ? 0 : 1)],
        solidTileIds: const {1},
      );
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.autotile_8bit_iso.32x32',
          suite: 'physics',
          name: 'P2 Autotile8 + Blob47 + Iso/Hex coords (32x32)',
          entityCount: 1024,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/grid',
          body: () {
            for (var r = 0; r < 32; r++) {
              for (var c = 0; c < 32; c++) {
                final m = autotileBitmask8(map, c, r, const {1});
                autotileBlob47Index(m);
                final (wx, wy) = tileToWorldCoords(
                  c,
                  r,
                  tileWidth: 32,
                  tileHeight: 16,
                  layout: TileMapLayout.isometric,
                );
                worldToTileCoords(
                  wx,
                  wy,
                  tileWidth: 32,
                  tileHeight: 16,
                  layout: TileMapLayout.isometric,
                );
              }
            }
          },
        ),
      );
    }

    // P2-7. ParticleSystem with colorRamp + trails (500 live particles)
    {
      final w = World(width: 1000, height: 1000);
      registerCoreComponents(w);
      registerRenderingComponents(w);
      w.addSystem(ParticleSystem());
      for (var i = 0; i < 500; i++) {
        final e = w.spawn();
        w.componentsOf<Position>().set(e, Position(i * 1.0, i * 0.5));
        w.componentsOf<Velocity>().set(e, Velocity(10, -5));
        w.componentsOf<Particle>().set(
          e,
          Particle(
            lifetime: 100.0,
            colorRamp: const [0xFFFFAA00, 0xFFFF0044, 0x00000000],
            trailEnabled: true,
            trailLength: 6,
            trailPoints: <(double, double)>[],
          ),
        );
      }
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.particles_ramps_trails.500',
          suite: 'physics',
          name: 'P2 Particles colorRamp + trails (500 particles)',
          entityCount: 500,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 20,
          unit: 'ms/tick',
          body: () {
            w.step(1 / 60);
            final ps = w.componentsOf<Particle>();
            for (var i = 0; i < ps.length; i++) {
              ps.denseAt(i).resolvedColorArgb;
            }
          },
        ),
      );
    }

    // P2-8. LightOccluder2D segment extraction + Light2D/SpriteMaterial (64)
    {
      final occluders = [
        for (var i = 0; i < 64; i++)
          LightOccluder2D(
            vertices: const [(-10, -10), (10, -10), (10, 10), (-10, 10)],
          ),
      ];
      final mat = SpriteMaterial(
        shaderAssetId: 'shaders/outline.frag',
        uniforms: [1.0, 0.5, 0.25],
        specularAtlasId: 'spec_hero',
      );
      results.add(
        runBenchmarkCase(
          id: 'mobile.p2.light_occluders_material.64',
          suite: 'physics',
          name: 'P2 LightOccluder2D + SpriteMaterial (64 entities)',
          entityCount: 64,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 25,
          unit: 'ms/pass',
          body: () {
            for (var i = 0; i < occluders.length; i++) {
              occluders[i].toWorldSegments(i * 20.0, i * 10.0);
              SpriteMaterial.fromJson(mat.toJson());
            }
          },
        ),
      );
    }

    // ALGO-9. Verlet Cloth/Chain Network (50 coupled long ropes x 48 nodes)
    {
      final ropes = [
        for (var i = 0; i < 50; i++)
          VerletRope(nodeCount: 48, segmentLength: 8.0, forces: [GravityForce(gy: 300), FluidDragForce(), WindForce()]),
      ];
      var t = 0.0;
      results.add(
        runBenchmarkCase(
          id: 'algo.physics.verlet_long.50x48',
          suite: 'physics',
          name: 'ALGO Verlet Long Chains (50 x 48 = 2.4k nodes)',
          entityCount: 2400,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 12,
          unit: 'ms/tick',
          body: () {
            t += 1 / 60;
            for (var i = 0; i < ropes.length; i++) {
              final ax = (i % 10) * (viewW / 9);
              ropes[i].step(1 / 60, anchorX: ax, anchorY: 20, headX: ax + math.sin(t + i) * 80, headY: 380, time: t);
            }
          },
        ),
      );
    }

    // ALGO-10. A* Worst-Case Spiral Maze (128x128)
    {
      const g = 128;
      final tiles = List<int>.filled(g * g, 0);
      for (var r = 2; r < g - 2; r += 4) {
        final gap = (r % 8 == 2) ? g - 3 : 2;
        for (var c = 1; c < g - 1; c++) {
          if (c != gap) tiles[r * g + c] = 1;
        }
      }
      final map = TileMap(cols: g, rows: g, tileWidth: 16, tileHeight: 16, tiles: tiles, solidTileIds: const {1});
      final origin = Position(0, 0);
      results.add(
        runBenchmarkCase(
          id: 'algo.pathfinding.maze_astar.128x128_worst',
          suite: 'physics',
          name: 'ALGO A* Worst-Case Backtrack Maze (128x128)',
          entityCount: g * g,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 6,
          unit: 'ms/path',
          body: () => findPath(map, origin, 24, 24, (g - 2) * 16.0, (g - 2) * 16.0),
        ),
      );
    }

    // ALGO-11. Concurrent Pathfinding Batch=64 (4 workers)
    {
      const g = 32;
      final inputs = [
        for (var i = 0; i < 64; i++)
          () {
            final grid = [for (var r = 0; r < g; r++) List<int>.filled(g, 0)];
            final rng = WorldRandom(seed + i);
            for (var r = 1; r < g - 1; r++) {
              for (var c = 1; c < g - 1; c++) {
                if (r % 2 == 1 && c % 2 == 1 && rng.nextDouble() < 0.65) grid[r][c] = 1;
              }
            }
            return PathfindingInput(startX: 8, startY: 8, goalX: (g - 1) * 16.0 + 8, goalY: (g - 1) * 16.0 + 8, grid: grid, tileWidth: 16, tileHeight: 16);
          }(),
      ];
      final job = PathfindingJob();
      final pool = JobSystem(workerCount: 4);
      await pool.start();
      results.add(
        await runAsyncBenchmarkCase(
          id: 'algo.pathfinding.batch64_par4',
          suite: 'concurrency',
          name: 'ALGO JobSystem Pathfinding (batch=64, 4 workers)',
          entityCount: 64,
          seed: seed,
          warmupIterations: 1,
          measuredIterations: 5,
          opsPerSample: 64,
          unit: 'ms/batch',
          body: () async => pool.dispatchBatch(job, inputs),
          teardown: () async => pool.shutdown(),
        ),
      );
    }

    // ALGO-12. Draw-Call Batch-Breaking Torture (4k sprites across 8 atlases x 16 z-layers)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 4000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 4000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite(extraAtlases[i % 8], 't', scaleX: 0.7, scaleY: 0.7, zIndex: i % 16));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.batch_break.4k_8atlas_16z',
          name: 'ALGO Batch-Break Torture (4k, 8 atlas x 16z)',
          entityCount: 4000,
          world: w,
          registry: registry,
          warmupFrames: 12,
          measuredFrames: 45,
        ),
      );
    }

    // ALGO-13. Pure TBDR Fill-Rate Overdraw (16x full-screen alpha layers)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 16; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(halfW, halfH));
        w.setComponent(e, Sprite(extraAtlases[i % 8], 't', scaleX: (viewW / 16.0) + 1.0, scaleY: (viewH / 16.0) + 1.0, tintArgb: 0x20FFFFFF, zIndex: i));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.fillrate_overdraw.16x',
          name: 'ALGO Pure Fill-Rate Overdraw (16x fullscreen)',
          entityCount: 16,
          world: w,
          registry: registry,
          warmupFrames: 12,
          measuredFrames: 45,
        ),
      );
    }

    // ALGO-14. Pure Vertex Throughput (40k diamonds = 80k triangles via _ShapeBatch)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 40000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 40000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Shape(kind: ShapeKind.diamond, width: 4, height: 4, colorArgb: i.isEven ? 0xFF44AAFF : 0xFFFFAA44));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.vertex_throughput.80k_tris',
          name: 'ALGO Vertex Throughput (40k diamonds = 80k tris)',
          entityCount: 40000,
          world: w,
          registry: registry,
          warmupFrames: 10,
          measuredFrames: 36,
        ),
      );
    }

    // ALGO-15. Z-Index Sort Stress (40k sprites across 1,000 random z-layers)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final rng = WorldRandom(seed);
      for (var i = 0; i < 40000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 40000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.4, scaleY: 0.4, zIndex: rng.nextInt(1000)));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.z_sort_stress.40k_1000z',
          name: 'ALGO Z-Sort Stress (40k sprites, 1000 random z)',
          entityCount: 40000,
          world: w,
          registry: registry,
          warmupFrames: 8,
          measuredFrames: 30,
        ),
      );
    }

    // ALGO-16. Frustum Culling Efficiency (50k sprites, 98% off-screen!)
    {
      final w = World(width: 40000, height: 40000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      for (var i = 0; i < 50000; i++) {
        final e = w.spawn();
        final onScreen = (i % 50) == 0;
        final (sx, sy) = onScreen ? fullGrid(i ~/ 50, 1000) : (15000.0 + (i % 500) * 20.0, 15000.0 + (i ~/ 500) * 20.0);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.7, scaleY: 0.7));
      }
      final cam = Camera(x: halfW, y: halfH);
      results.add(
        await _runRenderScene(
          id: 'algo.render.frustum_cull.50k_98pct',
          name: 'ALGO Frustum Cull (50k sprites, 98% culled)',
          entityCount: 50000,
          world: w,
          registry: registry,
          camera: cam,
          warmupFrames: 12,
          measuredFrames: 45,
          onFrame: (f) {
            cam.x = halfW + math.sin(f * 0.1) * 50.0;
            cam.y = halfH + math.cos(f * 0.1) * 40.0;
          },
        ),
      );
    }

    // ALGO-17. Fixed-Timestep Accumulator + Interpolation Jitter (20k moving sprites)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      for (var i = 0; i < 20000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 20000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 45.0, (i % 3 - 1) * 35.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.45, scaleY: 0.45));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.fixed_step_interp.20k',
          name: 'ALGO Fixed-Step Interp Pacing (20k sprites)',
          entityCount: 20000,
          world: w,
          registry: registry,
          warmupFrames: 12,
          measuredFrames: 60,
        ),
      );
    }

    // ALGO-18. GC Soak Churn (spawn/destroy 10k entities per pass)
    {
      const n = 10000;
      results.add(
        runBenchmarkCase(
          id: 'algo.memory.gc_soak_churn.10k',
          suite: 'ecs',
          name: 'ALGO GC Soak Churn (10k spawn+comp+json+destroy)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 8,
          unit: 'ms/batch',
          body: () {
            final w = World(width: 4000, height: 4000, seed: seed);
            registerCoreComponents(w);
            final ids = List<EntityId>.filled(n, 0);
            for (var i = 0; i < n; i++) {
              final id = w.spawn();
              ids[i] = id;
              w.setComponent(id, Position(i * 0.5, 1.0));
              w.setComponent(id, Velocity(1.0, -1.0));
            }
            for (var i = 0; i < n; i++) {
              w.destroy(ids[i]);
            }
            w.dispose();
          },
        ),
      );
    }

    // ALGO-19. Sustained Thermal & Frame-Pacing Soak Test (180 frames, 15k sprites + 16 lights + Bloom!)
    {
      final w = World(width: viewW, height: viewH, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      w.addSystem(MovementSystem());
      w.addSystem(LightFlickerSystem());
      for (var i = 0; i < 15000; i++) {
        final e = w.spawn();
        final (sx, sy) = fullGrid(i, 15000);
        w.setComponent(e, Position(sx, sy));
        w.setComponent(e, Velocity((i % 2 == 0 ? 1 : -1) * 30.0, (i % 3 - 1) * 20.0));
        w.setComponent(e, Sprite('a', 'tile1', scaleX: 0.5, scaleY: 0.5));
      }
      for (var i = 0; i < 16; i++) {
        final l = w.spawn();
        final (lx, ly) = fullGrid(i, 16, pad: 24);
        w.setComponent(l, Position(lx, ly));
        w.setComponent(l, Light2D(radius: 150, flickerSpeed: 3.0, flickerAmount: 0.2));
      }
      results.add(
        await _runRenderScene(
          id: 'algo.render.frame_pacing_soak.180f',
          name: 'ALGO Pacing Soak (180 frames, 15k+16L+Bloom)',
          entityCount: 15016,
          world: w,
          registry: registry,
          ambientBrightness: 0.4,
          singlePassLighting: true,
          postFx: const ShaderPostFx.bloomOnly(intensity: 0.4),
          warmupFrames: 30,
          measuredFrames: 180,
        ),
      );
    }

    // ALGO-20. Multiplayer Snapshot + Delta + JSON Round-Trip (10k entities)
    {
      const n = 10000;
      final w = World(width: 8000, height: 8000, seed: seed);
      registerCoreComponents(w);
      final ids = <EntityId>[];
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.5, (i % 200) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        ids.add(e);
      }
      final exporter = WorldDeltaExporter()..export(w);
      final dirty = ids.sublist(0, 1000);
      var tick = 0;
      results.add(
        runBenchmarkCase(
          id: 'algo.net.snapshot_delta_roundtrip.10k',
          suite: 'ecs',
          name: 'ALGO Net Round-Trip (10k snap+10% delta JSON)',
          entityCount: n,
          seed: seed,
          warmupIterations: 2,
          measuredIterations: 6,
          unit: 'ms/cycle',
          body: () {
            tick++;
            final pos = w.componentsOf<Position>();
            for (final id in dirty) {
              pos.get(id)!.x = tick * 1.25;
            }
            w.setTick(tick);
            final raw = jsonEncode(exporter.export(w, dirtyEntities: dirty));
            jsonDecode(raw);
            WorldSnapshot.capture(w);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // Harder case: Binary WorldSnapshot + WorldDelta round-trip at 20k entities.
    {
      const n = 20000;
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      final ids = <EntityId>[];
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(e, Position(i * 0.5, (i % 200) * 2.0));
        w.setComponent(e, Velocity(1.0, -0.5));
        ids.add(e);
      }
      final base = WorldSnapshot.capture(w);
      final pos = w.componentsOf<Position>();
      for (var i = 0; i < 2000; i++) {
        pos.get(ids[i])!.x += 3.0;
      }
      w.setTick(1);
      final next = WorldSnapshot.capture(w);
      final delta = WorldDelta.between(base, next);
      results.add(
        runBenchmarkCase(
          id: 'mobile.ecs.binary_snapshot_delta.20k',
          suite: 'ecs',
          name: 'Binary Snapshot+Delta Round-Trip (20k, 10% delta)',
          entityCount: n,
          seed: seed,
          warmupIterations: 3,
          measuredIterations: 8,
          unit: 'ms/cycle',
          body: () {
            final snapBytes = base.toBytes();
            final restored = WorldSnapshot.fromBytes(snapBytes);
            final dBytes = delta.toBytes();
            WorldDelta.fromBytes(dBytes).applyTo(restored);
          },
          teardown: () => w.dispose(),
        ),
      );
    }

    // Harder case: 64 GPU-shadowed lights with lightingResolutionScale: 0.5.
    {
      final w = World(width: 1200, height: 1200, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final mapEntity = w.spawn();
      w.setComponent(mapEntity, Position(0, 0));
      final map = TileMap(
        cols: 36,
        rows: 36,
        tileWidth: 32,
        tileHeight: 32,
        tiles: List.generate(
          36 * 36,
          (i) => ((i ~/ 36) % 6 == 2 && (i % 36) % 6 == 2) ? 1 : 0,
        ),
        solidTileIds: const {1},
      );
      w.setComponent(mapEntity, map);
      for (var i = 0; i < 64; i++) {
        final e = w.spawn();
        w.setComponent(
          e,
          Position((i % 8) * 140.0 + 60, (i ~/ 8) * 140.0 + 60),
        );
        w.setComponent(
          e,
          Light2D(
            radius: 170,
            intensity: 0.85,
            castsShadows: true,
            useGpuShadows: true,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.stress.lighting_64_halfres',
          name: 'STRESS Lighting 64 GPU Shadows (0.5x res)',
          entityCount: 64,
          world: w,
          registry: registry,
          camera: Camera(x: 560, y: 560, zoom: 0.65),
          ambientBrightness: 0.15,
          lightingResolutionScale: 0.5,
          warmupFrames: 30,
          measuredFrames: 40,
        ),
      );
    }

    // Harder case: 150,000 mixed shapes (50% heavier than shapes_100k_mixed).
    {
      const n = 150000;
      final w = World(width: 4000, height: 4000, seed: seed);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final rng = math.Random(seed);
      final kinds = [
        ShapeKind.circle,
        ShapeKind.roundedRect,
        ShapeKind.diamond,
        ShapeKind.ring,
      ];
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        w.setComponent(
          e,
          Position(rng.nextDouble() * 384.0, rng.nextDouble() * 832.0),
        );
        w.setComponent(
          e,
          Shape(
            kind: kinds[i & 3],
            width: 4.0 + (i % 6),
            height: 4.0 + (i % 6),
            colorArgb: 0xCC000000 | (rng.nextInt(0xFFFFFF)),
            screenSpace: true,
          ),
        );
      }
      results.add(
        await _runRenderScene(
          id: 'mobile.ultra.shapes_150k_mixed',
          name: 'ULTRA Shapes 150k Mixed (indexed batch)',
          entityCount: n,
          world: w,
          registry: registry,
          warmupFrames: 30,
          measuredFrames: 36,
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
