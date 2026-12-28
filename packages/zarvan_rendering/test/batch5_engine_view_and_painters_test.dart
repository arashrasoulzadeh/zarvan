import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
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

World _makeFullWorld() {
  final world = World(width: 800, height: 600, seed: 1);
  registerCoreComponents(world);
  registerPhysicsComponents(world);
  registerRenderingComponents(world);
  installRenderingSystems(world);
  return world;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('EngineView paints all renderable types in one scene', (
    tester,
  ) async {
    final world = _makeFullWorld();
    final registry = AtlasRegistry();
    final img = await _solidImg(64, 64, const ui.Color(0xFF33AAFF));
    final normalImg = await _solidImg(64, 64, const ui.Color(0xFF8080FF));
    registry.register(
      'sheet',
      SpriteAtlas(img, {
        'r0': const ui.Rect.fromLTWH(0, 0, 32, 32),
        'tile': const ui.Rect.fromLTWH(0, 0, 16, 16),
        'bg': const ui.Rect.fromLTWH(0, 0, 64, 64),
      }),
    );
    registry.register(
      'normals',
      SpriteAtlas(normalImg, {
        'r0': const ui.Rect.fromLTWH(0, 0, 32, 32),
      }),
    );

    // Camera follow entity with velocity + collider
    final hero = world.spawn();
    world.componentsOf<Position>().set(hero, Position(100, 100));
    world.componentsOf<Velocity>().set(hero, Velocity(50, 0));
    world.componentsOf<Sprite>().set(hero, Sprite('sheet', 'r0', zIndex: 5));
    world.componentsOf<Collider>().set(hero, Collider(16));
    world.componentsOf<HitFlash>().set(hero, HitFlash(remaining: 0.2));

    // Batched sprites (multiple same-atlas)
    for (var i = 0; i < 4; i++) {
      final s = world.spawn();
      world.componentsOf<Position>().set(s, Position(120 + i * 20.0, 100));
      world.componentsOf<Sprite>().set(
        s,
        Sprite('sheet', 'r0', rotation: i * 0.2, zIndex: 1),
      );
    }

    // Tinted, clipped, screenSpace, normal-mapped sprites
    final tinted = world.spawn();
    world.componentsOf<Position>().set(tinted, Position(80, 100));
    world.componentsOf<Sprite>().set(
      tinted,
      Sprite('sheet', 'r0', tintArgb: 0x80FF0000, zIndex: 2),
    );

    final clipped = world.spawn();
    world.componentsOf<Position>().set(clipped, Position(60, 100));
    world.componentsOf<Sprite>().set(
      clipped,
      Sprite('sheet', 'r0', clipTop: 0.2, clipBottom: 0.8, zIndex: 3),
    );

    final hudSprite = world.spawn();
    world.componentsOf<Position>().set(hudSprite, Position(24, 24));
    world.componentsOf<Sprite>().set(
      hudSprite,
      Sprite('sheet', 'r0', screenSpace: true, zIndex: 50),
    );

    final normSprite = world.spawn();
    world.componentsOf<Position>().set(normSprite, Position(140, 140));
    world.componentsOf<Sprite>().set(
      normSprite,
      Sprite('sheet', 'r0', normalAtlasId: 'normals', zIndex: 4),
    );

    // AnimationTransition ghost
    final trans = world.spawn();
    world.componentsOf<Position>().set(trans, Position(100, 100));
    world.componentsOf<AnimationTransition>().set(
      trans,
      AnimationTransition(
        'sheet',
        'r0',
        remainingSeconds: 0.2,
        totalSeconds: 0.4,
        zIndex: 6,
      ),
    );

    // ParallaxLayer (tiled + fitHeight + non-tiled)
    final p1 = world.spawn();
    world.componentsOf<Position>().set(p1, Position(0, 0));
    world.componentsOf<ParallaxLayer>().set(
      p1,
      ParallaxLayer(
        'sheet',
        'bg',
        scrollFactorX: 0.5,
        scrollFactorY: 0.2,
        tileX: true,
        fitHeight: true,
        zIndex: -10,
      ),
    );
    final p2 = world.spawn();
    world.componentsOf<Position>().set(p2, Position(50, 50));
    world.componentsOf<ParallaxLayer>().set(
      p2,
      ParallaxLayer('sheet', 'bg', scrollFactorX: 0.3, zIndex: -9),
    );

    // TileMap + StaticTileMapCache
    final tm = world.spawn();
    world.componentsOf<Position>().set(tm, Position(0, 0));
    world.componentsOf<TileMap>().set(
      tm,
      TileMap(
        cols: 4,
        rows: 4,
        tileWidth: 16,
        tileHeight: 16,
        tiles: [for (var i = 0; i < 16; i++) (i % 2 == 0 ? 1 : 0)],
        atlasId: 'sheet',
        regionByTileId: const {1: 'tile'},
        occludesLightTileIds: const {1},
        solidTileIds: const {1},
      ),
    );
    world.componentsOf<StaticTileMapCache>().set(tm, StaticTileMapCache());

    // Shapes (all kinds) + ClipShape
    void addShape(Shape s, double x, double y, {ClipShape? clip}) {
      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(x, y));
      world.componentsOf<Shape>().set(e, s);
      if (clip != null) world.componentsOf<ClipShape>().set(e, clip);
    }

    addShape(
      Shape(
        kind: ShapeKind.roundedRect,
        width: 40,
        height: 20,
        cornerRadius: 4,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
        colorArgb: 0xFFFF0000,
        rotation: 0.2,
      ),
      100,
      180,
      clip: ClipShape(isCircle: true, radius: 30, mode: ClipShapeMode.reveal),
    );
    addShape(
      Shape(kind: ShapeKind.circle, width: 32, height: 32, colorArgb: 0xFF00FF00),
      160,
      180,
      clip: ClipShape(isCircle: false, width: 40, height: 40, mode: ClipShapeMode.cutout),
    );
    addShape(
      Shape(kind: ShapeKind.ring, width: 28, height: 28, strokeWidth: 3, colorArgb: 0xFFFFFF00),
      200,
      180,
    );
    addShape(
      Shape(kind: ShapeKind.diamond, width: 28, height: 28, colorArgb: 0xFF00FFFF),
      240,
      180,
      clip: ClipShape(
        polygon: const [(-15, -15), (15, -15), (15, 15), (-15, 15)],
        mode: ClipShapeMode.reveal,
      ),
    );
    addShape(
      Shape(
        kind: ShapeKind.polygon,
        points: const [0, -10, 10, 10, -10, 10],
        colorArgb: 0xFFFF00FF,
      ),
      280,
      180,
    );
    addShape(
      Shape(
        kind: ShapeKind.ribbon,
        strokeWidth: 3,
        points: const [0, 0, 20, -10, 40, 10],
        colorArgb: 0xFFFFFFFF,
      ),
      300,
      180,
    );
    addShape(
      Shape(
        kind: ShapeKind.cubicBezier,
        strokeWidth: 2,
        points: const [0, 0, 10, -20, 20, 20, 30, 0],
        colorArgb: 0xFFAAAAAA,
      ),
      320,
      180,
    );
    addShape(
      Shape(
        kind: ShapeKind.roundedRect,
        width: 20,
        height: 20,
        screenSpace: true,
        colorArgb: 0xAAFFFFFF,
      ),
      30,
      80,
    );

    // Text (world + screenSpace + shadow + maxWidth + rtl)
    final tw = world.spawn();
    world.componentsOf<Position>().set(tw, Position(100, 60));
    world.componentsOf<Text>().set(
      tw,
      Text(
        'Hello World',
        fontSize: 14,
        colorArgb: 0xFFFFFFFF,
        shadowArgb: 0x80000000,
        maxWidth: 100,
        zIndex: 10,
      ),
    );
    final ts = world.spawn();
    world.componentsOf<Position>().set(ts, Position(10, 10));
    world.componentsOf<Text>().set(
      ts,
      Text('HUD', fontSize: 12, screenSpace: true, rtl: false, zIndex: 60),
    );

    // HudBar (screenSpace + worldSpace)
    final hb1 = world.spawn();
    world.componentsOf<Position>().set(hb1, Position(10, 30));
    world.componentsOf<HudBar>().set(
      hb1,
      HudBar(value: 75, maxValue: 100, width: 80, height: 10, screenSpace: true, zIndex: 60),
    );
    final hb2 = world.spawn();
    world.componentsOf<Position>().set(hb2, Position(100, 75));
    world.componentsOf<HudBar>().set(
      hb2,
      HudBar(value: 50, maxValue: 100, width: 40, height: 6, screenSpace: false, zIndex: 11),
    );

    // NineSliceSprite
    final ns = world.spawn();
    world.componentsOf<Position>().set(ns, Position(200, 20));
    world.componentsOf<NineSliceSprite>().set(
      ns,
      NineSliceSprite(
        'sheet',
        'r0',
        width: 80,
        height: 40,
        insetLeft: 6,
        insetTop: 6,
        insetRight: 6,
        insetBottom: 6,
        zIndex: 55,
      ),
    );

    // Particles
    for (var i = 0; i < 6; i++) {
      final p = world.spawn();
      world.componentsOf<Position>().set(p, Position(100 + i * 5.0, 120));
      world.componentsOf<Particle>().set(
        p,
        Particle(
          lifetime: 1,
          age: 0.2,
          startScale: 2,
          endScale: 0.5,
          startAlpha: 1,
          endAlpha: 0,
          colorArgb: 0xFFFF8800,
          zIndex: 8,
        ),
      );
    }

    // Light2D + BackdropBlur + ScreenTint + ShaderEffect
    final l1 = world.spawn();
    world.componentsOf<Position>().set(l1, Position(100, 100));
    world.componentsOf<Light2D>().set(
      l1,
      Light2D(radius: 150, intensity: 1, colorArgb: 0xFFFFEECC, castsShadows: true),
    );
    final bb = world.spawn();
    world.componentsOf<BackdropBlur>().set(bb, BackdropBlur(sigma: 3, belowZIndex: 20));
    final st = world.spawn();
    world.componentsOf<ScreenTint>().set(st, ScreenTint(0x220000FF));
    final fx = world.spawn();
    world.componentsOf<Position>().set(fx, Position(120, 120));
    world.componentsOf<ShaderEffect>().set(
      fx,
      ShaderEffect(kind: ShaderEffect.portal, width: 40, height: 40, zIndex: 12),
    );

    final stats = FrameStats()
      ..collectActivityDiagnostics = true
      ..collectSpriteDiagnostics = true;
    final camera = Camera(x: 100, y: 100, zoom: 1);
    final rig = CameraRig(deadZoneWidth: 10, deadZoneHeight: 10, lookAhead: 10);

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: registry,
            camera: camera,
            cameraFollowEntity: hero,
            cameraRig: rig,
            frameStats: stats,
            ambientBrightness: 0.4,
            showFpsOverlay: true,
            showColliderDebug: true,
            showAutoTileBitmask: true,
            showPerformanceOverlay: true,
            ySort: true,
            colorblindMode: 'deuteranopia',
            viewportConfig: const ViewportConfig.fittingWorld(400, 300),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(EngineView), findsOneWidget);
    expect(stats.entities, greaterThan(10));
    expect(stats.sprites, greaterThan(5));

    // Trigger pointer events on EngineView
    final center = tester.getCenter(find.byType(EngineView));
    await tester.tapAt(center);
    await tester.pump();
    final gesture = await tester.startGesture(center);
    await gesture.moveBy(const Offset(20, 10));
    await tester.pump();
    await gesture.up();
    await tester.pump();

    img.dispose();
    normalImg.dispose();
  });

  testWidgets('EngineView renders with DayNightCycle and singlePassLighting', (
    tester,
  ) async {
    final world = _makeFullWorld();
    final registry = AtlasRegistry();
    final cycle = DayNightCycle();
    final l = world.spawn();
    world.componentsOf<Position>().set(l, Position(50, 50));
    world.componentsOf<Light2D>().set(
      l,
      Light2D(radius: 120, intensity: 1, castsShadows: true, useGpuShadows: true),
    );
    final e = world.spawn();
    world.componentsOf<Position>().set(e, Position(50, 50));
    world.componentsOf<Shape>().set(
      e,
      Shape(kind: ShapeKind.circle, width: 30, height: 30, colorArgb: 0xFFFF00FF),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: registry,
            camera: Camera(),
            dayNightCycle: cycle,
            singlePassLighting: true,
            lightingResolutionScale: 0.5,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(EngineView), findsOneWidget);
  });
}
