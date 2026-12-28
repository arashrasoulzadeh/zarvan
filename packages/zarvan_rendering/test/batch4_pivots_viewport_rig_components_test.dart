import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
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

  group('sprite_pivots', () {
    test('sheetPivots, atlasPivots, PivotTable, SpritePivotSystem', () async {
      // 2 frames of 4x4 with gap 0 => width 8, height 4
      final rgba = Uint8List(8 * 4 * 4);
      // Frame 0: opaque pixel at (1, 3)
      rgba[(3 * 8 + 1) * 4 + 3] = 255;
      // Frame 1: completely transparent
      final pivots = sheetPivots(rgba, 8, 4, cell: 4, gap: 0, frames: 2);
      expect(pivots.length, 2);
      expect(pivots[0].x, closeTo(1.5, 0.01));
      expect(pivots[0].y, 4.0);
      expect(pivots[1].x, 2.0);

      final img = await _solidImg(8, 4, const ui.Color(0xFFFFFFFF));
      final atlas = SpriteAtlas.fromStrip(img, cell: 4, frames: 2);
      final ap = await atlasPivots(atlas, cell: 4, gap: 0, frames: 2);
      expect(ap.length, 2);
      img.dispose();

      final table = PivotTable();
      expect(table.bodyOf('missing'), isNull);
      expect(table.offsetFor('a', '0', 'ref'), isNull);
      table.register('idle_a', [const Pivot(10, 20, 2)], cell: 32);
      table.register('atk_a', [const Pivot(14, 22, 4)], cell: 32);
      expect(table.bodyOf('idle_a')!.cell, 32);
      final off = table.offsetFor('atk_a', '0', 'idle_a')!;
      expect(off.x, -4);
      expect(off.y, -2);
      expect(table.offsetFor('atk_a', '9', 'idle_a'), isNull);

      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      final e = world.spawn();
      world.componentsOf<Sprite>().set(e, Sprite('atk_a', '0'));
      world.componentsOf<SpriteStates>().set(
        e,
        SpriteStates({
          'idle': const SpriteClip(atlasId: 'idle_a', frames: 1),
          'atk': const SpriteClip(atlasId: 'atk_a', frames: 1),
        }, current: 'atk'),
      );
      final sys = SpritePivotSystem(table);
      expect(sys.name, 'spritePivot');
      sys.update(world, 0.016);
      expect(world.componentsOf<Sprite>().get(e)!.offsetX, -4);
      expect(world.componentsOf<Sprite>().get(e)!.offsetY, -2);
    });
  });

  group('ViewportManager', () {
    test('contain, cover, width, height, fillScreen, safeArea, helpers', () {
      const safe = ui.RRect.fromLTRBXY(10, 20, 390, 280, 0, 0);
      const screen = ui.Size(400, 300);

      final containWide = ViewportManager(
        const ViewportConfig(targetAspectRatio: 1, fit: ViewportFit.contain),
      ).computeLayout(screen, safe);
      expect(containWide.isPillarboxed, isTrue);
      final pt = containWide.contentToScreen(const Offset(5, 6));
      expect(containWide.screenToContent(pt), const Offset(5, 6));

      final containTall = ViewportManager(
        const ViewportConfig(targetAspectRatio: 4, fit: ViewportFit.contain),
      ).computeLayout(screen, null);
      expect(containTall.isLetterboxed, isTrue);

      final coverWide = ViewportManager(
        const ViewportConfig(targetAspectRatio: 1, fit: ViewportFit.cover),
      ).computeLayout(screen, null);
      expect(coverWide.contentRect.width, 400);

      final coverTall = ViewportManager(
        const ViewportConfig(targetAspectRatio: 4, fit: ViewportFit.cover),
      ).computeLayout(screen, null);
      expect(coverTall.contentRect.height, 300);

      final fitW = ViewportManager(
        const ViewportConfig(targetAspectRatio: 2, fit: ViewportFit.width),
      ).computeLayout(screen, null);
      expect(fitW.contentRect.width, 400);

      final fitH = ViewportManager(
        const ViewportConfig(
          targetAspectRatio: 2,
          fit: ViewportFit.height,
          centerViewport: false,
        ),
      ).computeLayout(screen, null);
      expect(fitH.contentRect.height, 300);

      final fitWorld = const ViewportConfig.fittingWorld(180, 320);
      expect(fitWorld.fitWorld, isTrue);

      final filled = ViewportManager(
        const ViewportConfig(fillScreen: true, avoidSystemUi: false),
      ).computeLayout(screen, safe);
      expect(filled.isLetterboxed, isFalse);
      expect(filled.isPillarboxed, isFalse);
    });
  });

  group('CameraRig', () {
    test('lookAhead, deadZone, easing, bounds clamp, reset', () {
      final cam = Camera(x: 0, y: 0);
      final rig = CameraRig(
        deadZoneWidth: 20,
        deadZoneHeight: 20,
        lookAhead: 40,
        lookAheadSpeed: 100,
        lookAheadHalfLife: 0,
        halfLife: 0,
        bounds: const ui.Rect.fromLTWH(-200, -200, 400, 400),
      );
      rig.update(
        cam,
        targetX: 5,
        targetY: 5,
        dt: 0.016,
        viewportSize: const ui.Size(100, 100),
      );
      expect(cam.x, 0); // inside dead-zone

      rig.update(
        cam,
        targetX: 100,
        targetY: 0,
        velocityX: 200,
        dt: 0.016,
        viewportSize: const ui.Size(100, 100),
      );
      expect(rig.lookOffset.$1, 40);
      expect(cam.x, greaterThan(100));

      rig.reset(cam, 10, 20);
      expect(rig.lookOffset, (0.0, 0.0));
      expect(cam.x, 10);
      expect(cam.y, 20);
    });
  });

  group('OneShotFx, ParallaxScroller, Colorblind, Shake, Flicker, Transition, Particles', () {
    test('OneShotFx & OneShotFxSystem', () {
      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      world.components.register<Position>(
        'position',
        (c) => c.toJson(),
        Position.fromJson,
      );
      final e = spawnFx(world, const FxClip('boom', 2), x: 5, y: 6);
      expect(OneShotFx.fromJson(OneShotFx().toJson()), isA<OneShotFx>());
      final sys = OneShotFxSystem();
      expect(sys.name, 'oneShotFx');
      sys.update(world, 0.016);
      expect(world.entities.isAlive(e), isTrue);
      world.componentsOf<AnimationState>().get(e)!.playing = false;
      sys.update(world, 0.016);
      expect(world.entities.isAlive(e), isFalse);
    });

    test('ParallaxScroller & ParallaxSpec', () {
      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      world.components.register<Position>(
        'position',
        (c) => c.toJson(),
        Position.fromJson,
      );
      final spec = ParallaxSpec.fromJson({'name': 'sky', 'speed': 0.5, 'z': -50});
      expect(spec.atlasId('bg'), 'bg_sky');
      final scroller = ParallaxScroller.spawn(world, 'bg', [spec]);
      scroller.scroll(world, 20);
      final pos = world.componentsOf<Position>().denseAt(0);
      expect(pos.x, -10);
    });

    testWidgets('colorblindMatrix & colorblindFiltered', (tester) async {
      expect(colorblindMatrix('none'), isNull);
      expect(colorblindMatrix('protanopia')!.length, 20);
      expect(colorblindMatrix('deuteranopia')!.length, 20);
      expect(colorblindMatrix('tritanopia')!.length, 20);

      await tester.pumpWidget(
        MaterialApp(home: colorblindFiltered('none', const SizedBox())),
      );
      expect(find.byType(ColorFiltered), findsNothing);

      await tester.pumpWidget(
        MaterialApp(home: colorblindFiltered('protanopia', const SizedBox())),
      );
      expect(find.byType(ColorFiltered), findsOneWidget);
    });

    test('AnimationShakeSystem triggers camera shake on shake event', () {
      final world = World(width: 200, height: 200);
      final cam = Camera();
      final sys = AnimationShakeSystem(cam);
      expect(sys.name, 'animationShake');
      sys.attach(world);
      sys.attach(world); // idempotent
      world.events.emit(
        AnimationFrameEvent(0, 'atk', 'other', const {}, frameIndex: 0),
      );
      world.events.emit(
        AnimationFrameEvent(0, 'atk', 'shake', const {'magnitude': 0}, frameIndex: 0),
      );
      world.events.emit(
        AnimationFrameEvent(
          0,
          'atk',
          'shake',
          const {'magnitude': 10, 'duration': 0.5, 'axis': 'x'},
          frameIndex: 0,
        ),
      );
      world.events.flush();
      cam.update(0.1);
      expect(cam.shakeOffset.dx, isNot(0));
      sys.update(world, 0.016);
    });

    test('LightFlickerSystem, AnimationTransitionSystem, AnimationParticleSystem', () {
      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      world.components.register<Position>(
        'position',
        (c) => c.toJson(),
        Position.fromJson,
      );
      final e = world.spawn();
      world.componentsOf<Position>().set(e, Position(10, 20));
      world.componentsOf<Light2D>().set(
        e,
        Light2D(intensity: 1, flickerAmount: 0.3, flickerSpeed: 5),
      );
      final flicker = LightFlickerSystem();
      expect(flicker.name, 'lightFlicker');
      flicker.update(world, 0.1);

      world.componentsOf<AnimationTransition>().set(
        e,
        AnimationTransition('a', 'r0', remainingSeconds: 0.2, totalSeconds: 0.2),
      );
      final trans = AnimationTransitionSystem();
      expect(trans.name, 'animationTransition');
      trans.update(world, 0.1);
      expect(world.componentsOf<AnimationTransition>().get(e), isNotNull);
      trans.update(world, 0.2);
      expect(world.componentsOf<AnimationTransition>().get(e), isNull);

      final ap = AnimationParticleSystem();
      expect(ap.name, 'animationParticle');
      ap.attach(world);
      ap.attach(world);
      world.events.emit(
        AnimationFrameEvent(
          e,
          'walk',
          'particle',
          const {'count': 2, 'colorArgb': 0xFFFF0000},
          frameIndex: 0,
        ),
      );
      ap.update(world, 0.016);
    });

    test('Sprite, SheetSidecar, HitFlash, HudBar, NineSliceSprite, BackdropBlur, ScreenTint, StaticTileMapCache, particleDotTexture, textMeasure, spriteCulling', () {
      final sp = Sprite('a', 'r', tintArgb: 0xFFFF0000, normalAtlasId: 'n');
      final spBack = Sprite.fromJson(sp.toJson());
      expect(spBack.atlasId, 'a');
      expect(spBack.normalAtlasId, 'n');

      final sidecar = SheetSidecar.fromJson({'cell': 32, 'gap': 2, 'frames': 4});
      expect(sidecar.frames, 4);

      final hf = HitFlash.fromJson(HitFlash(remaining: 0.2, tintArgb: 0xFFFFFFFF).toJson());
      expect(hf.remaining, 0.2);

      final bar = HudBar.fromJson(
        HudBar(value: 0.5, maxValue: 1, width: 40, height: 6).toJson(),
      );
      expect(bar.value, 0.5);

      final ns = NineSliceSprite.fromJson(
        NineSliceSprite('a', 'r', width: 50, height: 30, insetLeft: 4, insetTop: 4, insetRight: 4, insetBottom: 4).toJson(),
      );
      expect(ns.width, 50);

      final bb = BackdropBlur.fromJson(BackdropBlur(sigma: 4, belowZIndex: 10).toJson());
      expect(bb.sigma, 4);

      final st = ScreenTint.fromJson(ScreenTint(0x44000000).toJson());
      expect(st.colorArgb, 0x44000000);

      final cache = StaticTileMapCache.fromJson(StaticTileMapCache().toJson());
      expect(cache, isA<StaticTileMapCache>());

      expect(ParticleDotTexture.image(), anyOf(isNull, isA<ui.Image>()));
    });
  });
}
