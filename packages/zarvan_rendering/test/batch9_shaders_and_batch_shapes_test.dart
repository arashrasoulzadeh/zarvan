import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter/scheduler.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

Future<ui.Image> _solidImg(int w, int h, ui.Color color) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = color,
  );
  final pic = rec.endRecording();
  final img = await pic.toImage(w, h);
  pic.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AmbientLightingShader.resetForTesting();
    GpuLightShader.resetForTesting();
    NormalMappingShader.resetForTesting();
    NormalMappingCombinedShader.resetForTesting();
  });

  testWidgets('EngineView live built-in shaders: ambient, gpu light, normal map', (
    tester,
  ) async {
    AmbientLightingShader.resetForTesting();
    GpuLightShader.resetForTesting();
    NormalMappingShader.resetForTesting();
    NormalMappingCombinedShader.resetForTesting();

    AmbientLightingShader.setAssetKeyForTesting('shaders/ambient_lighting.frag');
    GpuLightShader.setAssetKeyForTesting('shaders/light_shadow.frag');
    NormalMappingShader.setAssetKeyForTesting('shaders/normal_mapping.frag');
    NormalMappingCombinedShader.setAssetKeyForTesting(
      'shaders/normal_mapping_combined.frag',
    );

    await tester.runAsync(() async {
      await AmbientLightingShader.warmUp();
      await GpuLightShader.warmUp();
      await NormalMappingShader.warmUp();
      await NormalMappingCombinedShader.warmUp();
    });

    expect(GpuLightShader.isReady, isTrue);
    expect(AmbientLightingShader.shader(), isNotNull);
    expect(NormalMappingShader.shader(), isNotNull);
    expect(NormalMappingCombinedShader.shader(), isNotNull);

    final world = World(width: 400, height: 300);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);

    final reg = AtlasRegistry();
    final diffuse = await _solidImg(32, 32, const ui.Color(0xFF88AAFF));
    final normal = await _solidImg(32, 32, const ui.Color(0xFF8080FF));
    reg.register('diffuse', SpriteAtlas.fromFullImage(diffuse, region: 'full'));
    reg.register('normal', SpriteAtlas.fromFullImage(normal, region: 'full'));
    reg.register(
      'sub',
      SpriteAtlas(diffuse, const {'tile': ui.Rect.fromLTWH(2, 2, 16, 16)}),
    );

    // Solid TileMap for GPU light shadow segments (interior + boundary edges)
    final mapEntity = world.spawn();
    world.componentsOf<Position>().set(mapEntity, Position(0, 0));
    final tiles = List<int>.filled(8 * 6, 0);
    tiles[2 * 8 + 2] = 1;
    tiles[2 * 8 + 3] = 1;
    tiles[3 * 8 + 2] = 1;
    tiles[2 * 8 + 5] = 1;
    final tm = TileMap(
      cols: 8,
      rows: 6,
      tileWidth: 32,
      tileHeight: 32,
      tiles: tiles,
      solidTileIds: const {1},
    );
    world.componentsOf<TileMap>().set(mapEntity, tm);

    // Normal-mapped sprite
    final nmEntity = world.spawn();
    world.componentsOf<Position>().set(nmEntity, Position(120, 120));
    world.componentsOf<Sprite>().set(
      nmEntity,
      Sprite(
        'diffuse',
        'full',
        normalAtlasId: 'normal',
        rotation: 0.3,
        scaleX: 1.5,
        scaleY: 1.5,
      ),
    );

    // Parallax layer using cropped sub-region (hits _ParallaxTileCache)
    final pxEntity = world.spawn();
    world.componentsOf<Position>().set(pxEntity, Position(0, 0));
    world.componentsOf<ParallaxLayer>().set(
      pxEntity,
      ParallaxLayer(
        'sub',
        'tile',
        scrollFactorX: 0.5,
        scrollFactorY: 0.5,
        tileX: true,
        tileY: true,
      ),
    );

    // Shadow-casting GPU light + regular light
    final l1 = world.spawn();
    world.componentsOf<Position>().set(l1, Position(110, 110));
    world.componentsOf<Light2D>().set(
      l1,
      Light2D(
        radius: 180,
        intensity: 1.0,
        colorArgb: 0xFFFFDDAA,
        castsShadows: true,
        useGpuShadows: true,
      ),
    );

    final l2 = world.spawn();
    world.componentsOf<Position>().set(l2, Position(200, 150));
    world.componentsOf<Light2D>().set(
      l2,
      Light2D(radius: 120, intensity: 0.8, colorArgb: 0xFF88CCFF),
    );

    // First pump with rotation == 0
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: reg,
            camera: Camera(x: 150, y: 120, zoom: 1),
            ambientBrightness: 0.25,
            singlePassLighting: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));

    // Second pump with rotated camera (hits hasRotation branch in _gpuLightSegmentsFor)
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: reg,
            camera: Camera(x: 150, y: 120, zoom: 1, rotation: 0.2),
            ambientBrightness: 0.25,
            singlePassLighting: true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));

    diffuse.dispose();
    normal.dispose();
  });

  testWidgets('EngineView _ShapeBatch covers small shapes of every kind', (
    tester,
  ) async {
    final world = World(width: 400, height: 300);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);

    void addShape(double x, double y, Shape shape) {
      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(x, y));
      world.componentsOf<Shape>().set(e, shape);
    }

    // Circles (diameter <= 9, <= 13, > 13) + dashed
    addShape(20, 20, Shape(kind: ShapeKind.circle, width: 6, height: 6, colorArgb: 0xFFFF0000));
    addShape(40, 20, Shape(kind: ShapeKind.circle, width: 11, height: 11, colorArgb: 0xFF00FF00));
    addShape(
      60,
      20,
      Shape(kind: ShapeKind.circle, width: 20, height: 20, colorArgb: 0xFF0000FF, alpha: 0.6),
    );
    addShape(
      85,
      20,
      Shape(
        kind: ShapeKind.circle,
        width: 20,
        height: 20,
        colorArgb: 0xFFFFFF00,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
      ),
    );

    // Rings (diameter <= 9, <= 13, > 13) + dashed
    addShape(
      20,
      50,
      Shape(kind: ShapeKind.ring, width: 8, height: 8, colorArgb: 0xFFFF8800, strokeWidth: 1.5),
    );
    addShape(
      40,
      50,
      Shape(kind: ShapeKind.ring, width: 12, height: 12, colorArgb: 0xFF00FFFF, strokeWidth: 1.5),
    );
    addShape(
      65,
      50,
      Shape(kind: ShapeKind.ring, width: 22, height: 22, colorArgb: 0xFFFF00FF, strokeWidth: 2),
    );
    addShape(
      95,
      50,
      Shape(
        kind: ShapeKind.ring,
        width: 20,
        height: 20,
        colorArgb: 0xFFAAAAAA,
        strokeWidth: 2,
        dashLength: 3,
        gapLength: 2,
      ),
    );

    // RoundedRect: filled, outlined normal, outlined thick (>= hw), dashed, rotated
    addShape(
      20,
      80,
      Shape(kind: ShapeKind.roundedRect, width: 20, height: 14, colorArgb: 0xFF33AAFF),
    );
    addShape(
      50,
      80,
      Shape(
        kind: ShapeKind.roundedRect,
        width: 20,
        height: 14,
        colorArgb: 0xFF33AAFF,
        strokeWidth: 2,
        rotation: 0.4,
      ),
    );
    addShape(
      80,
      80,
      Shape(
        kind: ShapeKind.roundedRect,
        width: 12,
        height: 12,
        colorArgb: 0xFF33AAFF,
        strokeWidth: 10,
      ),
    );
    addShape(
      110,
      80,
      Shape(
        kind: ShapeKind.roundedRect,
        width: 22,
        height: 16,
        colorArgb: 0xFFFFAA00,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
        rotation: 0.2,
      ),
    );

    // Diamond: filled, outlined normal, outlined thick (>= hw), dashed, rotated
    addShape(
      20,
      110,
      Shape(
        kind: ShapeKind.diamond,
        width: 20,
        height: 20,
        colorArgb: 0xFFAA33FF,
        rotation: 0.3,
      ),
    );
    addShape(
      50,
      110,
      Shape(
        kind: ShapeKind.diamond,
        width: 20,
        height: 20,
        colorArgb: 0xFFAA33FF,
        strokeWidth: 2,
        rotation: 0.3,
      ),
    );
    addShape(
      80,
      110,
      Shape(
        kind: ShapeKind.diamond,
        width: 10,
        height: 10,
        colorArgb: 0xFFAA33FF,
        strokeWidth: 8,
      ),
    );
    addShape(
      110,
      110,
      Shape(
        kind: ShapeKind.diamond,
        width: 22,
        height: 22,
        colorArgb: 0xFF00AA88,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
        rotation: 0.25,
      ),
    );

    // Ribbon, polygon, alpha==0, degenerate dashed
    addShape(
      20,
      140,
      Shape(
        kind: ShapeKind.ribbon,
        width: 24,
        height: 24,
        points: const [-10, -5, 0, 5, 10, -5],
        colorArgb: 0xFFFF4444,
        strokeWidth: 2,
        rotation: 0.1,
      ),
    );
    addShape(
      60,
      140,
      Shape(
        kind: ShapeKind.polygon,
        width: 24,
        height: 24,
        points: const [-8, -8, 8, -8, 0, 8],
        colorArgb: 0xFF44FF44,
        strokeWidth: 2,
        dashLength: 3,
        gapLength: 2,
      ),
    );
    addShape(
      100,
      140,
      Shape(kind: ShapeKind.circle, width: 20, height: 20, colorArgb: 0xFFFFFFFF, alpha: 0),
    );
    addShape(
      140,
      140,
      Shape(
        kind: ShapeKind.roundedRect,
        width: 2,
        height: 2,
        colorArgb: 0xFFFFFFFF,
        strokeWidth: 4,
        dashLength: 2,
        gapLength: 1,
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: AtlasRegistry(),
            camera: Camera(x: 100, y: 100, zoom: 1),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(EngineView), findsOneWidget);
  });

  test('paintShape covers texturedPolygon, cubicBezier, ribbon, polygon, dashed', () async {
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    final tex = await _solidImg(16, 16, const ui.Color(0xFFFFFFFF));

    // texturedPolygon: too few points, with texture + uvs, with texture no uvs, no texture
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [0, 0, 10, 0],
        colorArgb: 0xFFFF0000,
      ),
      const Offset(20, 20),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [-10, -10, 10, -10, 10, 10, -10, 10],
        uvs: const [0, 0, 1, 0, 1, 1, 0, 1],
        colorArgb: 0xFFFFFFFF,
        rotation: 0.2,
      ),
      const Offset(40, 40),
      1,
      texture: tex,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [-10, -10, 10, -10, 0, 10],
        colorArgb: 0xFFFFFFFF,
      ),
      const Offset(70, 40),
      1,
      texture: tex,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [-10, -10, 10, -10, 0, 10],
        colorArgb: 0xFF00FF00,
      ),
      const Offset(100, 40),
      1,
    );

    // cubicBezier: too few points, solid, dashed + texture
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.cubicBezier,
        points: const [0, 0, 1, 1],
        colorArgb: 0xFF0000FF,
      ),
      const Offset(20, 80),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.cubicBezier,
        points: const [-10, 0, -5, -15, 5, 15, 10, 0],
        colorArgb: 0xFF0000FF,
        strokeWidth: 2,
      ),
      const Offset(50, 80),
      1,
      texture: tex,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.cubicBezier,
        points: const [-10, 0, -5, -15, 5, 15, 10, 0],
        colorArgb: 0xFF0000FF,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
      ),
      const Offset(90, 80),
      1,
    );

    // ribbon: too few points, 2 points, 3 points dashed
    paintShape(
      canvas,
      Shape(kind: ShapeKind.ribbon, points: const [0, 0], colorArgb: 0xFFFF0000),
      const Offset(20, 120),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.ribbon,
        points: const [-10, 0, 10, 0],
        colorArgb: 0xFFFF0000,
        strokeWidth: 2,
      ),
      const Offset(50, 120),
      1,
      texture: tex,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.ribbon,
        points: const [-10, 0, 0, 10, 10, 0],
        colorArgb: 0xFFFF0000,
        strokeWidth: 2,
        dashLength: 3,
        gapLength: 2,
      ),
      const Offset(90, 120),
      1,
    );

    // polygon: too few, solid, dashed; diamond dashed; alpha == 0
    paintShape(
      canvas,
      Shape(kind: ShapeKind.polygon, points: const [0, 0, 1, 1], colorArgb: 0xFF00AA00),
      const Offset(20, 160),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.polygon,
        points: const [-10, -10, 10, -10, 0, 10],
        colorArgb: 0xFF00AA00,
      ),
      const Offset(50, 160),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.polygon,
        points: const [-10, -10, 10, -10, 0, 10],
        colorArgb: 0xFF00AA00,
        strokeWidth: 2,
        dashLength: 3,
        gapLength: 2,
      ),
      const Offset(90, 160),
      1,
    );
    paintShape(
      canvas,
      Shape(
        kind: ShapeKind.diamond,
        width: 24,
        height: 24,
        colorArgb: 0xFFAA00AA,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
      ),
      const Offset(130, 160),
      1,
    );
    paintShape(
      canvas,
      Shape(kind: ShapeKind.circle, width: 20, height: 20, colorArgb: 0xFFFFFFFF, alpha: 0),
      const Offset(160, 160),
      1,
    );

    final pic = rec.endRecording();
    pic.dispose();
    tex.dispose();
  });

  testWidgets('ShaderPostProcessed lifecycle with maxFps, paused, idle callback', (
    tester,
  ) async {
    expect(ShaderPostProcessed.snapshotRatio(const Size(1000, 1000), 2, 1, 1e5), lessThan(2));
    var keepTicking = true;
    await tester.pumpWidget(
      MaterialApp(
        home: ShaderPostProcessed(
          fx: const ShaderPostFx.crt(),
          maxFps: 30,
          shouldContinueTicking: () => keepTicking,
          child: const SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    keepTicking = false;
    await tester.pump(const Duration(milliseconds: 50));

    await tester.pumpWidget(
      const MaterialApp(
        home: ShaderPostProcessed(
          fx: ShaderPostFx.crt(),
          paused: true,
          child: SizedBox(width: 100, height: 100),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.byType(ShaderPostProcessed), findsOneWidget);
  });

  test('FrameTimingLogger summarizeFrameTimings & percentile edge cases', () {
    expect(percentile(const [], 0.5), 0);
    final summary = summarizeFrameTimings(
      [5, 10, 20],
      [4, 18, 8],
      budgetMs: 16.7,
      windowSeconds: 1.0,
    );
    expect(summary.frames, 3);
    expect(summary.fps, 3);
    expect(summary.toString(), contains('fps=3'));
    expect(SchedulerBinding.instance, isNotNull);
  });
}
