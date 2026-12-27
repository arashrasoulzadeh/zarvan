import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;


import 'package:flutter/widgets.dart' hide Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_flutter/zarvan_flutter.dart' as zr show Text;
import 'package:zarvan_physics/zarvan_physics.dart';

/// P0-C Rendering Stress-Test Suite.
///
/// Exercises representative ZARVAN rendering workloads through `EngineView`:
/// - Visible sprite scaling (100, 1,000, 10,000 uniform batched sprites)
/// - Sprite batching modes (uniform drawRawAtlas vs mirrored vs non-uniform)
/// - Camera movement, zoom, and viewport culling (90% off-screen)
/// - Large tilemap (128x128 = 16,384 tiles): uncached vs StaticTileMapCache
/// - Particle effects (50 emitters / ~1,000 live particles)
/// - Dynamic lighting (8 lights: legacy multi-pass vs single-pass vs shadows)
/// - UI overlays (HudBar + TextLabel + FPS overlay)
///
/// IMPORTANT: Under `flutter test`, `FrameStats.paintMs` measures CPU-side
/// Flutter Canvas recording/submission on the test binding, NOT real GPU
/// rasterization time. Never infer GPU timings from `flutter test` CPU times.
/// For real UI + Raster thread timings, run a profile/release build on device
/// with `FrameTimingMonitor` attached.
Future<ui.Image> _makeTestAtlasImage(WidgetTester tester) async {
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
  final image = await tester.runAsync(
    () => recorder.endRecording().toImage(32, 16),
  );
  return image!;
}

Future<BenchmarkCaseResult> _measureScene(
  WidgetTester tester, {
  required String id,
  required String name,
  required int entityCount,
  required World world,
  required AtlasRegistry registry,
  Camera? camera,
  double ambientBrightness = 1.0,
  bool singlePassLighting = false,
  bool showFpsOverlay = false,
  int warmupFrames = 5,
  int measuredFrames = 30,
  void Function(int frame)? onFrame,
}) async {
  final stats = FrameStats();
  final initWatch = Stopwatch()..start();
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: EngineView(
        world: world,
        atlasRegistry: registry,
        camera: camera ?? Camera(),
        frameStats: stats,
        ambientBrightness: ambientBrightness,
        singlePassLighting: singlePassLighting,
        showFpsOverlay: showFpsOverlay,
      ),
    ),
  );
  initWatch.stop();

  for (var i = 0; i < warmupFrames; i++) {
    onFrame?.call(i);
    await tester.pump(const Duration(milliseconds: 16));
  }

  final paintSamplesUs = List<double>.filled(measuredFrames, 0);
  double lightingSumMs = 0;
  double stepSumMs = 0;
  for (var i = 0; i < measuredFrames; i++) {
    onFrame?.call(warmupFrames + i);
    await tester.pump(const Duration(milliseconds: 16));
    paintSamplesUs[i] = stats.paintMs * 1000.0;
    lightingSumMs += stats.lightingMs;
    stepSumMs += stats.stepMs;
  }

  // Unmount cleanly so textures/state don't leak across cases.
  await tester.pumpWidget(const SizedBox.shrink());
  world.dispose();

  return BenchmarkCaseResult(
    id: id,
    suite: 'rendering',
    name: name,
    entityCount: entityCount,
    seed: 42,
    warmupIterations: warmupFrames,
    measuredIterations: measuredFrames,
    initMs: initWatch.elapsedMicroseconds / 1000.0,
    stats: BenchmarkStats.fromSamplesUs(paintSamplesUs, ticksPerSample: 1),
    unit: 'ms/paint(cpu)',
    rssBytesAfter: ProcessInfo.currentRss,
    evaluateFrameBudget: true,
    extraMetrics: {
      'avgLightingMs': lightingSumMs / measuredFrames,
      'avgStepMs': stepSumMs / measuredFrames,
      'sprites': stats.sprites,
      'particles': stats.particles,
    },
  );
}

void main() {
  final collected = <BenchmarkCaseResult>[];
  final isSmoke = Platform.environment['ZARVAN_BENCH_MODE'] == 'smoke';
  final jsonOut = Platform.environment['ZARVAN_BENCH_JSON_OUT'];
  final measuredFrames = isSmoke ? 15 : 30;

  tearDownAll(() {
    if (collected.isEmpty) return;
    final report = BenchmarkReport(
      suite: 'rendering',
      mode: isSmoke ? 'smoke' : 'full',
      environment: BenchmarkEnvironment(
        platform: Platform.operatingSystem,
        osVersion: Platform.operatingSystemVersion,
        cpuModel: Platform.isMacOS ? 'Apple Silicon / macOS' : Platform.operatingSystem,
        cpuCores: Platform.numberOfProcessors,
        memoryBytes: 0,
        dartVersion: Platform.version.split(' ').first,
        compilationMode: 'flutter_test_jit',
        rendererBackend: 'flutter_test_canvas_cpu_only',
        timestampUtc: DateTime.now().toUtc().toIso8601String(),
        extra: const {
          'note':
              'CPU-side CustomPainter.paint time under flutter test; GPU raster time is not measured here.',
        },
      ),
      results: collected,
    );
    if (jsonOut != null && jsonOut.isNotEmpty) {
      final f = File(jsonOut)..parent.createSync(recursive: true);
      f.writeAsStringSync('${report.toPrettyJson()}\n');
    }
    // ignore: avoid_print
    print(report.toMarkdown());
  });

  // 1. Sprite count scaling (100, 1,000, 10,000 visible batched sprites)
  for (final n in isSmoke ? const [100, 1000] : const [100, 1000, 10000]) {
    testWidgets('sprites scaling: $n visible uniform batched', (tester) async {
      final img = await _makeTestAtlasImage(tester);
      final registry = AtlasRegistry()
        ..register(
          'a',
          SpriteAtlas(img, {
            'tile0': const Rect.fromLTWH(0, 0, 16, 16),
            'tile1': const Rect.fromLTWH(16, 0, 16, 16),
          }),
        );
      final w = World(width: 800, height: 600, seed: 42);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final cols = math.sqrt(n).ceil();
      final pos = w.componentsOf<Position>();
      final spr = w.componentsOf<Sprite>();
      for (var i = 0; i < n; i++) {
        final e = w.spawn();
        pos.set(e, Position((i % cols) * 6.0 - 200, (i ~/ cols) * 6.0 - 150));
        spr.set(e, Sprite('a', i.isEven ? 'tile0' : 'tile1'));
      }
      final res = await _measureScene(
        tester,
        id: 'render.sprites.batched.n$n',
        name: 'Visible sprites (drawRawAtlas batched, n=$n)',
        entityCount: n,
        world: w,
        registry: registry,
        measuredFrames: measuredFrames,
      );
      collected.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  for (final n in isSmoke ? const [1000] : const [1000, 10000]) {
    testWidgets('mirrored sprites: $n', (tester) async {
      final img = await _makeTestAtlasImage(tester);
      final registry = AtlasRegistry()
        ..register('a', SpriteAtlas(img, {'t': const Rect.fromLTWH(0, 0, 16, 16)}));
      final w = World(width: 800, height: 600, seed: 42);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final positions = w.componentsOf<Position>();
      final sprites = w.componentsOf<Sprite>();
      final cols = math.sqrt(n).ceil();
      for (var i = 0; i < n; i++) {
        final id = w.spawn();
        positions.set(id, Position((i % cols) * 6.0 - 200, (i ~/ cols) * 6.0 - 150));
        sprites.set(id, Sprite('a', 't', scaleX: -1));
      }
      final res = await _measureScene(
        tester,
        id: 'render.sprites.mirrored.n$n',
        name: 'Visible mirrored sprites (n=$n)',
        entityCount: n,
        world: w,
        registry: registry,
        measuredFrames: measuredFrames,
      );
      collected.add(res);
      img.dispose();
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 2. Camera movement + zoom + viewport culling (5,000 sprites, 90% off-screen)
  testWidgets('viewport culling + moving/zooming camera (5k sprites)', (tester) async {
    final img = await _makeTestAtlasImage(tester);
    final registry = AtlasRegistry()
      ..register('a', SpriteAtlas(img, {'t': const Rect.fromLTWH(0, 0, 16, 16)}));
    final w = World(width: 20000, height: 20000, seed: 42);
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
          onScreen ? (i % 50) * 10.0 : 12000.0 + (i % 100) * 10.0,
          onScreen ? (i ~/ 50) * 4.0 : 12000.0,
        ),
      );
      spr.set(e, Sprite('a', 't'));
    }
    final cam = Camera();
    final res = await _measureScene(
      tester,
      id: 'render.camera_culling.5k_90pct_offscreen',
      name: 'Camera pan+zoom + viewport culling (5k sprites, 90% culled)',
      entityCount: 5000,
      world: w,
      registry: registry,
      camera: cam,
      measuredFrames: measuredFrames,
      onFrame: (f) {
        cam.x = math.sin(f * 0.1) * 120.0;
        cam.y = math.cos(f * 0.1) * 80.0;
        cam.zoom = 1.0 + 0.25 * math.sin(f * 0.05);
      },
    );
    collected.add(res);
    expect(res.stats.medianMs, greaterThanOrEqualTo(0));
  });

  // 3. Large TileMap (128x128): uncached vs StaticTileMapCache
  for (final cached in const [false, true]) {
    testWidgets('large tilemap 128x128 (cached=$cached)', (tester) async {
      final img = await _makeTestAtlasImage(tester);
      final registry = AtlasRegistry()
        ..register(
          'tiles',
          SpriteAtlas(img, {'1': const Rect.fromLTWH(0, 0, 16, 16)}),
        );
      final w = World(width: 2048, height: 2048, seed: 42);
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
          atlasId: 'tiles',
          regionByTileId: const {1: '1'},
        ),
      );
      if (cached) {
        w.setComponent(e, StaticTileMapCache(chunkSizeCells: 8));
      }
      final res = await _measureScene(
        tester,
        id: 'render.tilemap.128x128.${cached ? 'cached' : 'uncached'}',
        name: 'TileMap 128x128 (${cached ? 'StaticTileMapCache' : 'uncached'})',
        entityCount: 128 * 128,
        world: w,
        registry: registry,
        measuredFrames: measuredFrames,
      );
      collected.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 4. Particle effects (50 emitters)
  testWidgets('particles: 50 active emitters', (tester) async {
    final img = await _makeTestAtlasImage(tester);
    final registry = AtlasRegistry()
      ..register('a', SpriteAtlas(img, {'t': const Rect.fromLTWH(0, 0, 16, 16)}));
    final w = World(width: 800, height: 600, seed: 42);
    registerCoreComponents(w);
    registerFlutterComponents(w);
    w.addSystem(MovementSystem());
    w.addSystem(ParticleSystem());
    for (var i = 0; i < 50; i++) {
      final e = w.spawn();
      w.setComponent(e, Position((i % 10) * 60.0 + 50, (i ~/ 10) * 60.0 + 50));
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
    for (var i = 0; i < 20; i++) {
      w.step(0.016);
    }
    final res = await _measureScene(
      tester,
      id: 'render.particles.50_emitters',
      name: 'Particles (50 emitters, ~500 live particles)',
      entityCount: w.entities.count,
      world: w,
      registry: registry,
      measuredFrames: measuredFrames,
    );
    collected.add(res);
    expect(res.stats.medianMs, greaterThanOrEqualTo(0));
  });

  // 5. Dynamic lighting: 8 point lights (legacy multi-pass vs shadow-casting)
  for (final shadows in const [false, true]) {
    testWidgets('dynamic lighting: 8 lights (shadows=$shadows)', (tester) async {
      final img = await _makeTestAtlasImage(tester);
      final registry = AtlasRegistry()
        ..register('a', SpriteAtlas(img, {'t': const Rect.fromLTWH(0, 0, 16, 16)}));
      final w = World(width: 800, height: 600, seed: 42);
      registerCoreComponents(w);
      registerFlutterComponents(w);
      final mapEntity = w.spawn();
      w.setComponent(mapEntity, Position(0, 0));
      w.setComponent(
        mapEntity,
        TileMap(
          cols: 40,
          rows: 30,
          tileWidth: 16,
          tileHeight: 16,
          tiles: List<int>.generate(40 * 30, (i) => (i % 17 == 0) ? 1 : 0),
          solidTileIds: const {1},
        ),
      );
      for (var i = 0; i < 8; i++) {
        final l = w.spawn();
        w.setComponent(l, Position(80.0 + i * 75.0, 200.0 + (i % 2) * 120.0));
        w.setComponent(
          l,
          Light2D(
            radius: 160,
            castsShadows: shadows,
            shadowRayCount: shadows ? 48 : 0,
          ),
        );
      }
      final res = await _measureScene(
        tester,
        id: 'render.lighting.8lights.${shadows ? 'shadows' : 'unshadowed'}',
        name: 'Dynamic lighting (8 lights, ${shadows ? 'CPU shadows 48 rays' : 'unshadowed'})',
        entityCount: 8,
        world: w,
        registry: registry,
        ambientBrightness: 0.3,
        measuredFrames: measuredFrames,
      );
      collected.add(res);
      expect(res.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // Measure draw ordering with many individual items, including an unsorted case.
  for (final mixedZ in [false, true]) {
    testWidgets('10k shapes: mixed zIndex=$mixedZ', (tester) async {
      final world = World(width: 800, height: 600, seed: 42);
      registerCoreComponents(world);
      registerFlutterComponents(world);
      final positions = world.componentsOf<Position>();
      final shapes = world.componentsOf<Shape>();
      for (var i = 0; i < 10000; i++) {
        final id = world.spawn();
        positions.set(id, Position((i % 100) * 6.0 - 300, (i ~/ 100) * 4.0 - 200));
        shapes.set(id, Shape(width: 2, height: 2, zIndex: mixedZ ? i % 3 : 0));
      }
      final result = await _measureScene(
        tester,
        id: 'render.shapes.10k.${mixedZ ? 'mixed' : 'ordered'}',
        name: 'Individual shapes (10k, mixed zIndex=$mixedZ)',
        entityCount: 10000,
        world: world,
        registry: AtlasRegistry(),
        measuredFrames: measuredFrames,
      );
      collected.add(result);
      expect(result.stats.medianMs, greaterThanOrEqualTo(0));
    });
  }

  // 6. UI overlays (50 HudBars + 50 TextLabels + FPS overlay)
  testWidgets('UI overlays: 50 HudBars + 50 TextLabels + FPS overlay', (tester) async {
    final img = await _makeTestAtlasImage(tester);
    final registry = AtlasRegistry()
      ..register('a', SpriteAtlas(img, {'t': const Rect.fromLTWH(0, 0, 16, 16)}));
    final w = World(width: 800, height: 600, seed: 42);
    registerCoreComponents(w);
    registerFlutterComponents(w);
    for (var i = 0; i < 50; i++) {
      final e = w.spawn();
      w.setComponent(e, Position((i % 10) * 70.0 + 20, (i ~/ 10) * 60.0 + 20));
      w.setComponent(
        e,
        HudBar(width: 48, height: 6, value: (i % 10) / 10.0, maxValue: 1.0),
      );
      w.setComponent(e, zr.Text('Unit #$i', fontSize: 11));
    }
    final res = await _measureScene(
      tester,
      id: 'render.ui_overlays.50hud_50text',
      name: 'UI overlays (50 HudBars + 50 TextLabels + FPS overlay)',
      entityCount: 50,
      world: w,
      registry: registry,
      showFpsOverlay: true,
      measuredFrames: measuredFrames,
    );
    collected.add(res);
    expect(res.stats.medianMs, greaterThanOrEqualTo(0));
  });
}
