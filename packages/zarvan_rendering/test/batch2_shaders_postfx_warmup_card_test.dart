import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

Future<ui.Image> _makeImage(int w, int h, ui.Color color) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = color,
  );
  final pic = recorder.endRecording();
  final img = await pic.toImage(w, h);
  pic.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShaderEffect & EffectShader', () {
    test('toJson / fromJson round-trip and defaults', () {
      final fx = ShaderEffect(
        kind: ShaderEffect.ornate,
        shaderAsset: 'shaders/custom.frag',
        width: 120,
        height: 80,
        rotation: 0.5,
        zIndex: 7,
        speed: 2,
        images: const ['bg'],
        blur: 0.05,
        detail: 40,
        rimGlow: 0.8,
        saturation: 0.6,
        border: 0.04,
        intensity: 0.9,
        period: 3,
        rimArgb: 0xFF112233,
        armArgb: 0xFF445566,
        coreArgb: 0xFF778899,
        params: const [1, 2, 3],
      );
      final back = ShaderEffect.fromJson(fx.toJson());
      expect(back.kind, ShaderEffect.ornate);
      expect(back.shaderAsset, 'shaders/custom.frag');
      expect(back.width, 120);
      expect(back.height, 80);
      expect(back.rotation, 0.5);
      expect(back.zIndex, 7);
      expect(back.speed, 2);
      expect(back.images, ['bg']);
      expect(back.params, [1, 2, 3]);

      final minFx = ShaderEffect.fromJson({'width': 10, 'height': 20});
      expect(minFx.kind, ShaderEffect.portal);
      expect(minFx.blur, 0.03);
    });

    test('forKind, forAnyKind, forAsset, blankShaderImage, onScreen', () {
      for (final kind in [
        ShaderEffect.portrait,
        ShaderEffect.seal,
        ShaderEffect.dust,
        ShaderEffect.mark,
        ShaderEffect.disc,
        ShaderEffect.emblem,
        ShaderEffect.cartouche,
        ShaderEffect.cloud,
        ShaderEffect.blossom,
        ShaderEffect.lapis,
      ]) {
        expect(EffectShader.forKind(kind), isNotNull);
        expect(EffectShader.forAnyKind(kind), isNotNull);
      }
      expect(EffectShader.forKind('unknown'), isNull);
      for (final kind in [
        ShaderEffect.portal,
        ShaderEffect.orb,
        ShaderEffect.glow,
        ShaderEffect.shine,
        ShaderEffect.aurora,
        ShaderEffect.ornate,
        ShaderEffect.veil,
        ShaderEffect.ink,
        ShaderEffect.kashi,
        ShaderEffect.curtain,
      ]) {
        expect(EffectShader.forAnyKind(kind), isNotNull);
      }
      expect(EffectShader.forAnyKind('unknown'), isNull);
      expect(EffectShader.forAsset('a.frag'), same(EffectShader.forAsset('a.frag')));

      final blank = blankShaderImage();
      expect(blank.width, 1);
      expect(blank.height, 1);

      expect(
        shaderEffectOnScreen(const Rect.fromLTWH(10, 10, 20, 20), const Size(100, 100)),
        isTrue,
      );
      expect(
        shaderEffectOnScreen(const Rect.fromLTWH(-50, 10, 20, 20), const Size(100, 100)),
        isFalse,
      );
      expect(shaderClock.isRunning, isTrue);
    });
  });

  group('ShaderPostFx & ShaderPostProcessed', () {
    test('presets, isIdentity, toUniforms, snapshotRatio', () {
      const id = ShaderPostFx();
      expect(id.isIdentity, isTrue);
      expect(id.toUniforms(1.5).length, 12);

      const bloom = ShaderPostFx.bloomOnly(intensity: 0.7);
      expect(bloom.isIdentity, isFalse);
      expect(bloom.bloom, 0.7);

      const crt = ShaderPostFx.crt();
      expect(crt.isIdentity, isFalse);
      expect(crt.scanlines, greaterThan(0));

      final r1 = ShaderPostProcessed.snapshotRatio(
        const Size(800, 600),
        1,
        1,
        1.6e6,
      );
      expect(r1, 1);
      final r2 = ShaderPostProcessed.snapshotRatio(
        const Size(2000, 2000),
        2,
        1,
        1.6e6,
      );
      expect(r2, lessThan(2));
      final r3 = ShaderPostProcessed.snapshotRatio(
        const Size(2000, 2000),
        2,
        0.1,
        0,
      );
      expect(r3, closeTo(0.5, 0.001));
    });

    testWidgets('ShaderPostProcessed renders child with identity and active fx', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: ShaderPostProcessed(
            fx: ShaderPostFx(),
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
      expect(find.byType(RepaintBoundary), findsWidgets);

      await tester.pumpWidget(
        const MaterialApp(
          home: ShaderPostProcessed(
            fx: ShaderPostFx.crt(),
            maxFps: 30,
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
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
      await tester.pump();
    });
  });

  group('PostProcessed', () {
    testWidgets('ColorGrade, Vignette, Scanlines and composeGrades', (
      tester,
    ) async {
      final m = composeGrades([
        const ColorGrade(brightness: 1.1, contrast: 1.2, saturation: 0.8),
        const ColorGrade(tint: Color(0xFFFFEECC)),
      ]);
      expect(m.length, 20);

      await tester.pumpWidget(
        const MaterialApp(
          home: PostProcessed(
            effects: [
              ColorGrade(saturation: 0.5),
            ],
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
      expect(find.byType(ColorFiltered), findsOneWidget);

      await tester.pumpWidget(
        const MaterialApp(
          home: PostProcessed(
            effects: [
              ColorGrade(),
              Vignette(strength: 0.6, radius: 0.4),
              Scanlines(spacing: 4, opacity: 0.2),
              Scanlines(spacing: 0, opacity: 0.2),
            ],
            child: SizedBox(width: 100, height: 100),
          ),
        ),
      );
      expect(find.byType(CustomPaint), findsWidgets);
    });
  });

  group('composeImageCardArtwork', () {
    test('cover, contain, blur overlay and validation errors', () async {
      final img = await _makeImage(64, 32, const ui.Color(0xFF336699));

      final covered = await composeImageCardArtwork(
        source: img,
        size: const ui.Size(40, 40),
        style: const ImageCardArtworkStyle(
          fit: CardImageFit.cover,
          cornerRadius: 8,
          bottomOverlayFraction: 0.4,
          bottomBlurSigma: 2,
        ),
      );
      expect(covered.width, 40);
      covered.dispose();

      final tall = await composeImageCardArtwork(
        source: img,
        size: const ui.Size(60, 20),
        sourceRect: const ui.Rect.fromLTWH(0, 0, 32, 32),
        style: const ImageCardArtworkStyle(fit: CardImageFit.contain),
      );
      expect(tall.width, 60);
      tall.dispose();

      final vertical = await composeImageCardArtwork(
        source: img,
        size: const ui.Size(20, 60),
      );
      expect(vertical.height, 60);
      vertical.dispose();

      await expectLater(
        composeImageCardArtwork(source: img, size: const ui.Size(0, 10)),
        throwsArgumentError,
      );
      await expectLater(
        composeImageCardArtwork(
          source: img,
          size: const ui.Size(10, 10),
          style: const ImageCardArtworkStyle(cornerRadius: -1),
        ),
        throwsArgumentError,
      );
      await expectLater(
        composeImageCardArtwork(
          source: img,
          size: const ui.Size(10, 10),
          style: const ImageCardArtworkStyle(
            bottomOverlayColors: [ui.Color(0xFF000000)],
            bottomOverlayStops: [0],
          ),
        ),
        throwsArgumentError,
      );
      await expectLater(
        composeImageCardArtwork(
          source: img,
          size: const ui.Size(10, 10),
          sourceRect: const ui.Rect.fromLTWH(200, 200, 10, 10),
        ),
        throwsArgumentError,
      );

      img.dispose();
    });
  });

  group('EngineWarmup', () {
    test('neededShaders and run with blur, postFx and extraEffects', () async {
      final world = World(width: 400, height: 300);
      registerRenderingComponents(world);
      final e = world.spawn();
      world.componentsOf<Light2D>().set(
        e,
        Light2D(castsShadows: true, useGpuShadows: true),
      );
      world.componentsOf<Sprite>().set(
        e,
        Sprite('a', 'r', normalAtlasId: 'n'),
      );
      world.componentsOf<ShaderEffect>().set(
        e,
        ShaderEffect(kind: ShaderEffect.portal, width: 10, height: 10),
      );
      final e2 = world.spawn();
      world.componentsOf<ShaderEffect>().set(
        e2,
        ShaderEffect(
          shaderAsset: 'packages/zarvan_rendering/shaders/missing.frag',
          width: 10,
          height: 10,
        ),
      );

      final needs = EngineWarmup.neededShaders(world);
      expect(
        needs,
        containsAll([
          'ambient',
          'gpuShadow',
          'normalMap',
          'effect:portal',
          'effect-asset:packages/zarvan_rendering/shaders/missing.frag',
        ]),
      );

      final reports = <String>[];
      final emptyWorld = World(width: 400, height: 300);
      registerRenderingComponents(emptyWorld);
      await EngineWarmup.run(
        emptyWorld,
        warmBlur: true,
        report: (f, label) => reports.add(label),
      );
      expect(reports, isNotEmpty);
    });
  });

  group('FrameStats & FrameTimingMonitor', () {
    test('FrameStats helpers and diagnostics', () {
      final s = FrameStats()
        ..collectActivityDiagnostics = true
        ..collectSpriteDiagnostics = true
        ..frameMs = 16.5
        ..stepMs = 2.0
        ..paintMs = 4.0
        ..lightingMs = 1.0
        ..followedSpeed = 120
        ..tickerCallbacks = 5
        ..processedTicks = 4
        ..scheduledSleeps = 1
        ..timerWakeups = 1
        ..explicitWakes = 2
        ..spriteCandidates = 10
        ..spritesVisible = 8
        ..spritesCulled = 2
        ..estimatedSpriteCoverageRatio = 0.5
        ..spriteDrawCalls = 3;
      expect(s.toJson()['activity'], isNotNull);
      expect(s.toJson()['spriteDrawCalls'], 3);
      expect(s.toString(), contains('speed: 120.0'));
      s.resetActivity();
      expect(s.tickerCallbacks, 0);
      expect(FrameStats.spikeThresholdFor(null), 20);
      expect(FrameStats.spikeThresholdFor(30), 50);
      expect(FrameStats.spikeThresholdFor(120), 20);
    });

    test('FrameTimingMonitor attach/detach/record/reset', () {
      final m = FrameTimingMonitor();
      m.attach();
      m.attach(); // idempotent
      expect(m.jankRatio, 0);
      double? jank;
      m.onJank = (r) => jank = r;
      m.record([
        ui.FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: 5000,
          rasterStart: 5000,
          rasterFinish: 25000,
          rasterFinishWallTime: 25000,
        ),
      ]);
      expect(jank, 20.0);
      expect(m.jankRatio, 1.0);
      expect(m.lastBuildMs, 5.0);
      expect(m.lastRasterMs, 20.0);
      expect(m.toJson()['frames'], 1);
      m.reset();
      expect(m.frames, 0);
      m.detach();
      m.detach(); // idempotent
    });
  });
}
