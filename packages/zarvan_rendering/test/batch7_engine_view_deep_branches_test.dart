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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('EngineView deep branches: scoped clips, mask textures, all shader kinds, rotated camera, autoSpriteLod', (
    tester,
  ) async {
    final world = World(width: 800, height: 600, seed: 3);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);
    installRenderingSystems(world);

    final reg = AtlasRegistry();
    final img = await _solidImg(64, 64, const ui.Color(0xFF22AA88));
    reg.register(
      'sheet',
      SpriteAtlas(img, {
        'r0': const ui.Rect.fromLTWH(0, 0, 32, 32),
        't1': const ui.Rect.fromLTWH(0, 0, 16, 16),
      }),
    );

    // Hero with scoped reveal + cutout + texture mask ClipShapes
    final hero = world.spawn();
    world.componentsOf<Position>().set(hero, Position(100, 100));
    world.componentsOf<Sprite>().set(
      hero,
      Sprite('sheet', 'r0', scaleX: 2, scaleY: 2, zIndex: 5),
    );
    world.componentsOf<Collider>().set(hero, Collider(16));

    final c1 = world.spawn();
    world.componentsOf<Position>().set(c1, Position(100, 100));
    world.componentsOf<ClipShape>().set(
      c1,
      ClipShape(
        isCircle: true,
        radius: 40,
        softness: 4,
        mode: ClipShapeMode.reveal,
        targetEntityId: hero,
      ),
    );
    final c2 = world.spawn();
    world.componentsOf<Position>().set(c2, Position(100, 100));
    world.componentsOf<ClipShape>().set(
      c2,
      ClipShape(
        isCircle: false,
        width: 20,
        height: 20,
        softness: 3,
        mode: ClipShapeMode.cutout,
        targetEntityId: hero,
      ),
    );
    final c3 = world.spawn();
    world.componentsOf<Position>().set(c3, Position(100, 100));
    world.componentsOf<ClipShape>().set(
      c3,
      ClipShape(
        mode: ClipShapeMode.reveal,
        maskTextureAssetId: 'sheet',
        targetEntityId: hero,
      ),
    );

    // Global ClipShape with softness
    final gc = world.spawn();
    world.componentsOf<Position>().set(gc, Position(200, 150));
    world.componentsOf<ClipShape>().set(
      gc,
      ClipShape(isCircle: true, radius: 180, softness: 5, mode: ClipShapeMode.reveal),
    );

    // Spawn all ShaderEffect kinds (on-screen and off-screen)
    for (final kind in [
      ShaderEffect.portal,
      ShaderEffect.orb,
      ShaderEffect.glow,
      ShaderEffect.shine,
      ShaderEffect.aurora,
      ShaderEffect.ornate,
      ShaderEffect.portrait,
      ShaderEffect.veil,
      ShaderEffect.ink,
      ShaderEffect.kashi,
      ShaderEffect.curtain,
      ShaderEffect.dust,
    ]) {
      final fx = world.spawn();
      world.componentsOf<Position>().set(fx, Position(120, 120));
      world.componentsOf<ShaderEffect>().set(
        fx,
        ShaderEffect(
          kind: kind,
          width: 40,
          height: 40,
          images: const ['sheet'],
          zIndex: 8,
        ),
      );
    }
    final offFx = world.spawn();
    world.componentsOf<Position>().set(offFx, Position(-2000, -2000));
    world.componentsOf<ShaderEffect>().set(
      offFx,
      ShaderEffect(kind: ShaderEffect.portal, width: 20, height: 20),
    );

    // TileMap with background & foreground layers
    final tm = world.spawn();
    world.componentsOf<Position>().set(tm, Position(0, 0));
    world.componentsOf<TileMap>().set(
      tm,
      TileMap(
        cols: 4,
        rows: 4,
        tileWidth: 16,
        tileHeight: 16,
        tiles: [for (var i = 0; i < 16; i++) (i % 3 == 0 ? 1 : 0)],
        backgroundTiles: [for (var i = 0; i < 16; i++) 1],
        foregroundTiles: [for (var i = 0; i < 16; i++) (i == 0 ? 1 : 0)],
        atlasId: 'sheet',
        regionByTileId: const {1: 't1'},
        solidTileIds: const {1},
        occludesLightTileIds: const {1},
      ),
    );

    // Textured & dashed shapes
    final shapes = [
      Shape(
        kind: ShapeKind.texturedPolygon,
        points: const [0, -20, 20, 20, -20, 20],
        uvs: const [0.5, 0, 1, 1, 0, 1],
        textureAssetId: 'sheet',
      ),
      Shape(
        kind: ShapeKind.ring,
        width: 40,
        height: 40,
        strokeWidth: 3,
        dashLength: 5,
        gapLength: 3,
      ),
      Shape(
        kind: ShapeKind.diamond,
        width: 30,
        height: 40,
        strokeWidth: 2,
        dashLength: 4,
        gapLength: 2,
      ),
      Shape(
        kind: ShapeKind.polygon,
        points: const [0, -15, 15, 0, 0, 15, -15, 0],
        strokeWidth: 2,
        dashLength: 3,
        gapLength: 2,
      ),
    ];
    for (var i = 0; i < shapes.length; i++) {
      final se = world.spawn();
      world.componentsOf<Position>().set(se, Position(100 + i * 50.0, 200));
      world.componentsOf<Shape>().set(se, shapes[i]);
    }

    // Multiple Light2D entities including spot/cone and flicker
    final l = world.spawn();
    world.componentsOf<Position>().set(l, Position(100, 100));
    world.componentsOf<Light2D>().set(
      l,
      Light2D(radius: 160, intensity: 0.9, castsShadows: true),
    );

    // Particles with trail
    final pe = world.spawn();
    world.componentsOf<Position>().set(pe, Position(150, 150));
    world.componentsOf<Particle>().set(
      pe,
      Particle(
        lifetime: 1,
        age: 0.3,
        colorArgb: 0xFFFFAA00,
        trailLength: 3,
        colorRamp: const [0xFFFF0000, 0xFFFFFF00],
      ),
    );

    final cam = Camera(x: 120, y: 120, zoom: 1.5, rotation: 0.1);
    final stats = FrameStats()..collectSpriteDiagnostics = true;

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: reg,
            camera: cam,
            autoSpriteLod: true,
            spriteRenderScale: 0.75,
            ambientBrightness: 0.3,
            autoHalfResLighting: true,
            frameStats: stats,
            showColliderDebug: true,
            showAutoTileBitmask: true,
            viewportConfig: const ViewportConfig(
              targetAspectRatio: 4 / 3,
              fit: ViewportFit.contain,
              fitWorld: true,
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(EngineView), findsOneWidget);

    img.dispose();
  });

  testWidgets('EngineView handles paused mode, scroll callback and empty world', (
    tester,
  ) async {
    final world = World(width: 400, height: 300);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);
    final reg = AtlasRegistry();
    Offset? scrolled;
    Offset? tapDown;
    Offset? tapped;

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: reg,
            camera: Camera(),
            paused: true,
            onWorldTap: (p) => tapped = p,
            onWorldPointerDown: (p) => tapDown = p,
            onWorldScroll: (d, _) => scrolled = d,
            showPerformanceOverlay: true,
          ),
        ),
      ),
    );
    await tester.pump();
    final center = tester.getCenter(find.byType(EngineView));
    await tester.tapAt(center);
    await tester.pump();
    expect(tapDown, isNotNull);
    expect(tapped, isNotNull);
    expect(scrolled, isNull);
  });
}
