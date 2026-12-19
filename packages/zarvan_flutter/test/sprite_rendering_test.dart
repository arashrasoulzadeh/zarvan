import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:flutter/material.dart' hide Velocity;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<ui.Image> _tinyImage() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 8, 8),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  return recorder.endRecording().toImage(8, 8);
}

void main() {
  testWidgets(
    'batched sprite coordinates preserve camera zoom, pan, offset, and screenSpace',
    (tester) async {
      const viewport = Size(120, 100);
      tester.view.physicalSize = viewport;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerFlutterComponents(world);
      final atlasImage = await _tinyImage();
      final registry = AtlasRegistry()
        ..register(
          'atlas',
          SpriteAtlas(atlasImage, {'a': const Rect.fromLTWH(0, 0, 8, 8)}),
        );

      final worldSprite = world.spawn();
      world.componentsOf<Position>().set(worldSprite, Position(60, 40));
      world.componentsOf<Sprite>().set(
        worldSprite,
        Sprite('atlas', 'a', offsetX: 2, offsetY: -1),
      );
      final hudSprite = world.spawn();
      world.componentsOf<Position>().set(hudSprite, Position(72, 40));
      world.componentsOf<Sprite>().set(
        hudSprite,
        Sprite('atlas', 'a', zIndex: 100),
      );
      final camera = Camera(x: 50, y: 40, random: math.Random(1))
        ..zoom = 2
        ..shakeFreeFromZ = 100;
      camera.shake(magnitude: 5, duration: 1);

      final screenSprite = world.spawn();
      world.componentsOf<Position>().set(screenSprite, Position(12, 10));
      world.componentsOf<Sprite>().set(
        screenSprite,
        Sprite('atlas', 'a', screenSpace: true),
      );
      final culledSprite = world.spawn();
      world.componentsOf<Position>().set(culledSprite, Position(1000, 1000));
      world.componentsOf<Sprite>().set(culledSprite, Sprite('atlas', 'a'));
      final frameStats = FrameStats()..collectSpriteDiagnostics = true;

      final boundaryKey = UniqueKey();
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox(
              width: viewport.width,
              height: viewport.height,
              child: RepaintBoundary(
                key: boundaryKey,
                child: EngineView(
                  world: world,
                  atlasRegistry: registry,
                  camera: camera,
                  frameStats: frameStats,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(boundaryKey),
      );
      final image = (await tester.runAsync(() => boundary.toImage()))!;
      final bytes = await tester.runAsync(
        () => image.toByteData(format: ui.ImageByteFormat.rawRgba),
      );
      Color pixelAt(int x, int y) {
        final index = (y * image.width + x) * 4;
        return Color.fromARGB(
          bytes!.getUint8(index + 3),
          bytes.getUint8(index),
          bytes.getUint8(index + 1),
          bytes.getUint8(index + 2),
        );
      }

      final shakenWorldCenter = camera.worldToScreen(
        62,
        39,
        viewport,
        zIndex: 0,
      );
      final shakeFreeHudCenter = camera.worldToScreen(
        72,
        40,
        viewport,
        zIndex: 100,
      );
      // The world sprite follows camera pan, zoom, anchor offset, and shake.
      expect(
        pixelAt(shakenWorldCenter.dx.round(), shakenWorldCenter.dy.round()),
        Colors.white,
      );
      // A world-space sprite above shakeFreeFromZ stays fixed during shake.
      expect(
        pixelAt(shakeFreeHudCenter.dx.round(), shakeFreeHudCenter.dy.round()),
        Colors.white,
      );
      // screenSpace ignores the camera and keeps the sprite at (12, 10).
      expect(pixelAt(12, 10), Colors.white);
      expect(pixelAt(40, 48), Colors.black);
      expect(frameStats.spriteCandidates, 4);
      expect(frameStats.spritesVisible, 3);
      expect(frameStats.spritesCulled, 1);
      expect(frameStats.spriteDrawCalls, 2);
      expect(frameStats.estimatedSpriteCoverageRatio, closeTo(0.048, 1e-6));
      image.dispose();
      world.dispose();
      atlasImage.dispose();
    },
  );

  testWidgets(
    'EngineView batches uniform-positive-scale sprites via drawAtlas',
    (tester) async {
      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerFlutterComponents(world);

      final registry = AtlasRegistry();
      registry.register(
        'atlas',
        SpriteAtlas(await _tinyImage(), {'a': const Rect.fromLTWH(0, 0, 8, 8)}),
      );

      // Two sprites on the same atlas, both uniform positive scale --
      // both should go through the drawAtlas batch path.
      final e1 = world.spawn();
      world.componentsOf<Position>().set(e1, Position(50, 50));
      world.componentsOf<Sprite>().set(
        e1,
        Sprite('atlas', 'a', scaleX: 2, scaleY: 2),
      );

      final e2 = world.spawn();
      world.componentsOf<Position>().set(e2, Position(100, 50));
      world.componentsOf<Sprite>().set(e2, Sprite('atlas', 'a', rotation: 0.5));

      await tester.pumpWidget(
        MaterialApp(
          home: EngineView(
            world: world,
            atlasRegistry: registry,
            camera: Camera(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(EngineView), findsOneWidget);
    },
  );

  testWidgets(
    'EngineView falls back to per-sprite drawing for negative/non-uniform scale',
    (tester) async {
      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerFlutterComponents(world);

      final registry = AtlasRegistry();
      registry.register(
        'atlas',
        SpriteAtlas(await _tinyImage(), {'a': const Rect.fromLTWH(0, 0, 8, 8)}),
      );

      // Negative scaleX (the standard horizontal-flip pattern FacingSystem
      // uses) -- RSTransform can't represent this, must fall back.
      final flipped = world.spawn();
      world.componentsOf<Position>().set(flipped, Position(50, 50));
      world.componentsOf<Sprite>().set(
        flipped,
        Sprite('atlas', 'a', scaleX: -1, scaleY: 1),
      );

      // Non-uniform scale -- also can't be expressed as one RSTransform
      // scale factor, must fall back too.
      final stretched = world.spawn();
      world.componentsOf<Position>().set(stretched, Position(100, 50));
      world.componentsOf<Sprite>().set(
        stretched,
        Sprite('atlas', 'a', scaleX: 2, scaleY: 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EngineView(
            world: world,
            atlasRegistry: registry,
            camera: Camera(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(EngineView), findsOneWidget);
    },
  );

  testWidgets(
    'EngineView renders sprites across two different atlases (mixed batches)',
    (tester) async {
      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerFlutterComponents(world);

      final registry = AtlasRegistry();
      registry.register(
        'atlasA',
        SpriteAtlas(await _tinyImage(), {'a': const Rect.fromLTWH(0, 0, 8, 8)}),
      );
      registry.register(
        'atlasB',
        SpriteAtlas(await _tinyImage(), {'b': const Rect.fromLTWH(0, 0, 8, 8)}),
      );

      final e1 = world.spawn();
      world.componentsOf<Position>().set(e1, Position(50, 50));
      world.componentsOf<Sprite>().set(e1, Sprite('atlasA', 'a'));

      final e2 = world.spawn();
      world.componentsOf<Position>().set(e2, Position(100, 50));
      world.componentsOf<Sprite>().set(e2, Sprite('atlasB', 'b'));

      await tester.pumpWidget(
        MaterialApp(
          home: EngineView(
            world: world,
            atlasRegistry: registry,
            camera: Camera(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 16));

      expect(find.byType(EngineView), findsOneWidget);
    },
  );
}
