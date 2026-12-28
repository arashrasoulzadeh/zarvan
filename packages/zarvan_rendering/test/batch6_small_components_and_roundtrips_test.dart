import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Small rendering components round-trip & helpers', () {
    test('Text toJson/fromJson all fields', () {
      final t = Text(
        'سلام',
        fontSize: 22,
        colorArgb: 0xFF112233,
        align: TextAlignment.right,
        screenSpace: true,
        zIndex: 9,
        maxWidth: 120,
        textScale: 1.5,
        alpha: 0.7,
        rtl: true,
        fontFamily: 'Custom',
        shadowArgb: 0xAA000000,
      );
      final back = Text.fromJson(t.toJson());
      expect(back.text, 'سلام');
      expect(back.fontSize, 22);
      expect(back.align, TextAlignment.right);
      expect(back.screenSpace, isTrue);
      expect(back.maxWidth, 120);
      expect(back.textScale, 1.5);
      expect(back.alpha, 0.7);
      expect(back.rtl, isTrue);
      expect(back.fontFamily, 'Custom');
      expect(back.shadowArgb, 0xAA000000);

      final minimal = Text.fromJson({'text': 'hi'});
      expect(minimal.fontSize, 16);
      expect(minimal.align, TextAlignment.center);
    });

    test('AnimationTransition toJson/fromJson & alpha edge', () {
      final tr = AnimationTransition(
        'atlas',
        'r0',
        scaleX: 2,
        scaleY: 0.5,
        rotation: 1,
        zIndex: 3,
        remainingSeconds: 0.25,
        totalSeconds: 0.5,
      );
      expect(tr.alpha, 0.5);
      final back = AnimationTransition.fromJson(tr.toJson());
      expect(back.atlasId, 'atlas');
      expect(back.scaleX, 2);
      expect(back.remainingSeconds, 0.25);

      final zero = AnimationTransition(
        'atlas',
        'r0',
        remainingSeconds: 0.1,
        totalSeconds: 0,
      );
      expect(zero.alpha, 0);
    });

    test('ParallaxLayer toJson/fromJson', () {
      final pl = ParallaxLayer(
        'bg',
        'sky',
        scrollFactorX: 0.25,
        scrollFactorY: 0.1,
        tileX: true,
        tileY: true,
        fitHeight: true,
        zIndex: -20,
      );
      final back = ParallaxLayer.fromJson(pl.toJson());
      expect(back.atlasId, 'bg');
      expect(back.region, 'sky');
      expect(back.scrollFactorX, 0.25);
      expect(back.tileX, isTrue);
      expect(back.tileY, isTrue);
      expect(back.fitHeight, isTrue);
      expect(back.zIndex, -20);
    });

    test('HitFlash, flashHit, HitFlashSystem', () {
      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      final e = world.spawn();
      world.componentsOf<Sprite>().set(e, Sprite('a', 'r'));
      world.componentsOf<HitFlash>().set(e, HitFlash());

      flashHit(world, 9999); // no-op for missing entity
      flashHit(world, e, seconds: 0.2, tintArgb: 0xFF00FF00);
      final sys = HitFlashSystem();
      expect(sys.name, 'hitFlash');
      sys.update(world, 0.1);
      expect(world.componentsOf<Sprite>().get(e)!.tintArgb, 0xFF00FF00);
      sys.update(world, 0.2);
      expect(world.componentsOf<Sprite>().get(e)!.tintArgb, isNull);
    });

    test('measureText & spriteOnScreen', () {
      final size = measureText(
        'Hello world from Zarvan',
        fontSize: 16,
        rtl: false,
        maxWidth: 100,
      );
      expect(size.width, greaterThan(0));
      expect(size.height, greaterThan(0));

      final rtlSize = measureText('سلام', fontSize: 14, rtl: true);
      expect(rtlSize.width, greaterThan(0));

      expect(
        spriteOnScreen(const ui.Offset(50, 50), 32, 32, 1, const ui.Size(100, 100), 10),
        isTrue,
      );
      expect(
        spriteOnScreen(const ui.Offset(-500, 50), 32, 32, 1, const ui.Size(100, 100), 10),
        isFalse,
      );
    });

    test('registerRenderingComponents serializes & deserializes every type', () {
      final world = World(width: 200, height: 200);
      registerRenderingComponents(world);
      final e = world.spawn();
      world.componentsOf<Particle>().set(e, Particle(lifetime: 1));
      world.componentsOf<ParticleEmitter>().set(e, ParticleEmitter());
      world.componentsOf<ParticleForces>().set(e, ParticleForces());
      world.componentsOf<Sprite>().set(e, Sprite('a', 'r'));
      world.componentsOf<AnimationState>().set(
        e,
        AnimationState(AnimationClip('c', const ['0'])),
      );
      world.componentsOf<SpriteStates>().set(
        e,
        SpriteStates({'idle': const SpriteClip(atlasId: 'a', frames: 1)}),
      );
      world.componentsOf<OneShotFx>().set(e, OneShotFx());
      world.componentsOf<ParallaxLayer>().set(e, ParallaxLayer('a', 'r'));
      world.componentsOf<Text>().set(e, Text('hi'));
      world.componentsOf<Shape>().set(e, Shape());
      world.componentsOf<HudBar>().set(e, HudBar(value: 1, maxValue: 2));
      world.componentsOf<NineSliceSprite>().set(
        e,
        NineSliceSprite(
          'a',
          'r',
          width: 10,
          height: 10,
          insetLeft: 1,
          insetTop: 1,
          insetRight: 1,
          insetBottom: 1,
        ),
      );
      world.componentsOf<AnimationTransition>().set(
        e,
        AnimationTransition('a', 'r', remainingSeconds: 0.1, totalSeconds: 0.2),
      );
      world.componentsOf<Light2D>().set(e, Light2D());
      world.componentsOf<BackdropBlur>().set(e, BackdropBlur(belowZIndex: 1));
      world.componentsOf<ShaderEffect>().set(e, ShaderEffect(width: 10, height: 10));
      world.componentsOf<ScreenTint>().set(e, ScreenTint(0x22000000));
      world.componentsOf<HitFlash>().set(e, HitFlash());
      world.componentsOf<ClipShape>().set(e, ClipShape());
      world.componentsOf<StaticTileMapCache>().set(e, StaticTileMapCache());

      final data = world.components.serializeEntity(e);
      expect(data.length, 20);
      final json = world.toJson();
      expect(json['entities'], isNotEmpty);
    });

    test('SpriteMaterial & shader accessors', () {
      final mat = SpriteMaterial(
        shaderAssetId: 'shaders/custom.frag',
        uniforms: [1.0, 2.0],
        blendModeName: 'plus',
        specularAtlasId: 'spec',
      );
      expect(mat.blendMode, ui.BlendMode.plus);
      final back = SpriteMaterial.fromJson(mat.toJson());
      expect(back.shaderAssetId, 'shaders/custom.frag');
      expect(back.uniforms, [1.0, 2.0]);
      expect(back.blendMode, ui.BlendMode.plus);
      expect(AmbientLightingShader.shader(), anyOf(isNull, isA<ui.FragmentShader>()));
      expect(NormalMappingShader.shader(), anyOf(isNull, isA<ui.FragmentShader>()));
      expect(NormalMappingCombinedShader.shader(), anyOf(isNull, isA<ui.FragmentShader>()));
      expect(GpuLightShader.shader(), anyOf(isNull, isA<ui.FragmentShader>()));
    });
  });
}
