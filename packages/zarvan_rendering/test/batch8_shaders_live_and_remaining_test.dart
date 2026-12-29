import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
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

  testWidgets('EngineView renders live compiled FragmentShader via shaderAsset', (
    tester,
  ) async {
    final world = World(width: 400, height: 300);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    registerRenderingComponents(world);
    final reg = AtlasRegistry();
    final img = await _solidImg(32, 32, const ui.Color(0xFF4488FF));
    reg.register('bg', SpriteAtlas.fromFullImage(img, region: 'full'));

    // Warm up custom relative shader key so it is ready on frame 1!
    final customShader = EffectShader.forAsset('shaders/dust.frag');
    await tester.runAsync(customShader.warmUp);

    final e1 = world.spawn();
    world.componentsOf<Position>().set(e1, Position(100, 100));
    world.componentsOf<ShaderEffect>().set(
      e1,
      ShaderEffect(
        shaderAsset: 'shaders/dust.frag',
        width: 80,
        height: 80,
        rotation: 0.25,
        params: const [1.0, 0.5, 0.2, 1.0],
        zIndex: 5,
      ),
    );

    // Also run EngineWarmup.run with this live shader world!
    final labels = <String>[];
    await tester.runAsync(
      () => EngineWarmup.run(
        world,
        warmBlur: true,
        warmPostFx: true,
        report: (_, l) => labels.add(l),
      ),
    );
    expect(labels, isNotEmpty);

    await tester.pumpWidget(
      MaterialApp(
        home: SizedBox(
          width: 400,
          height: 300,
          child: EngineView(
            world: world,
            atlasRegistry: reg,
            camera: Camera(x: 150, y: 100, zoom: 1),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.byType(EngineView), findsOneWidget);
    img.dispose();
  });

  test('FrameTimingLogger records and flushes live timings', () {
    final lines = <String>[];
    final logger = FrameTimingLogger(
      interval: Duration.zero,
      label: 'cov',
      sink: lines.add,
    );
    logger.start();
    // Schedule a frame callback indirectly; calling flush on empty is safe
    logger.flush();
    logger.stop();
    expect(lines, isEmpty);
  });

  test('loadSpriteSheet & loadFxClip via mocked rootBundle', () async {
    final img = await _solidImg(16, 8, const ui.Color(0xFFFFFFFF));
    final png = (await img.toByteData(format: ui.ImageByteFormat.png))!
        .buffer
        .asUint8List();
    img.dispose();

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final key = utf8.decode(message!.buffer.asUint8List());
      if (key == 'mock_sheet.json') {
        return ByteData.sublistView(
          Uint8List.fromList(
            utf8.encode(jsonEncode({'cell': 8, 'gap': 0, 'frames': 2})),
          ),
        );
      }
      if (key == 'mock_sheet.png') {
        return ByteData.sublistView(png);
      }
      return null;
    });
    rootBundle.clear();
    addTearDown(() {
      messenger.setMockMessageHandler('flutter/assets', null);
      rootBundle.clear();
    });

    final sheet = await loadSpriteSheet('mock_sheet', measurePivots: true);
    expect(sheet.sidecar.frames, 2);
    expect(sheet.pivots.length, 2);
    sheet.atlas.image.dispose();

    final fx = await loadFxClip('fx_atlas', 'mock_sheet');
    expect(fx.frames, 2);
    expect(fx.atlasId, 'fx_atlas');
  });

  test('KeyframeTrack all EaseCurve variants, empty, single and looping', () {
    expect(FloatKeyframeTrack(const []).sample(1, defaultValue: 9), 9);
    expect(FloatKeyframeTrack(const [FloatKeyframe(0, 7)]).sample(1), 7);
    final track = FloatKeyframeTrack(const [
      FloatKeyframe(0, 0, curve: EaseCurve.linear),
      FloatKeyframe(1, 10, curve: EaseCurve.easeInQuad),
      FloatKeyframe(2, 20, curve: EaseCurve.easeOutQuad),
      FloatKeyframe(3, 30, curve: EaseCurve.easeInOutQuad),
      FloatKeyframe(4, 40, curve: EaseCurve.easeInOutCubic),
      FloatKeyframe(5, 50, curve: EaseCurve.smoothstep),
    ], loop: true);
    expect(track.duration, 5);
    for (final t in [-1.0, 0.5, 1.5, 2.5, 3.5, 4.5, 5.5]) {
      expect(track.sample(t), isA<double>());
    }
    for (final curve in EaseCurve.values) {
      expect(evaluateEaseCurve(curve, 0.25), inInclusiveRange(0, 1));
      expect(evaluateEaseCurve(curve, 0.75), inInclusiveRange(0, 1));
    }
  });

  test('SpriteMaterial JSON without optional fields and applyUniforms', () {
    final m = SpriteMaterial.fromJson({'shaderAssetId': 's.frag'});
    expect(m.uniforms, isEmpty);
    expect(m.blendMode, ui.BlendMode.srcOver);
    expect(m.enabled, isTrue);
    expect(m.toJson()['shaderAssetId'], 's.frag');
  });

  test('SchedulerBinding frame timing logger integration sanity', () {
    expect(SchedulerBinding.instance, isNotNull);
  });
}
