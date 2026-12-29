import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart' hide Text;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

class _Palette implements UiColors {
  @override
  int get background => 0xFF101010;
  @override
  int get ink => 0xFFFFFFFF;
  @override
  int get soft => 0xFF666666;
}

class _TestDialogueScene extends DialogueBoxScene {
  _TestDialogueScene(DialogueRunner r) {
    runner = r;
  }

  @override
  String? get dialogueBoxAtlasId => 'ui';
  @override
  String? get dialogueBoxRegion => 'box';
  @override
  List<String> get requiredAtlasIds => const ['missing_atlas'];
}

Future<ui.Image> _solidImage(int w, int h) async {
  final rec = ui.PictureRecorder();
  ui.Canvas(rec).drawRect(
    ui.Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    ui.Paint()..color = const ui.Color(0xFF4488FF),
  );
  final pic = rec.endRecording();
  final img = await pic.toImage(w, h);
  pic.dispose();
  return img;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('SnapshotTransitionPainter covers all transition types & SnapshotTransition', (
    tester,
  ) async {
    final img = await _solidImage(32, 32);
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    for (final type in SceneTransitionType.values) {
      final painter = SnapshotTransitionPainter(
        snapshot: img,
        type: type,
        progress: 0.4,
        pixelSize: 8,
        seed: 7,
        portalReverse: type == SceneTransitionType.portal,
      );
      painter.paint(canvas, const Size(64, 64));
      expect(
        painter.shouldRepaint(
          SnapshotTransitionPainter(
            snapshot: img,
            type: type,
            progress: 0.5,
          ),
        ),
        isTrue,
      );
    }
    // Non-reversed portal
    SnapshotTransitionPainter(
      snapshot: img,
      type: SceneTransitionType.portal,
      progress: 0.5,
      portalReverse: false,
    ).paint(canvas, const Size(64, 64));
    rec.endRecording().dispose();

    var done = false;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: SizedBox(
          width: 64,
          height: 64,
          child: SnapshotTransition(
            snapshot: img,
            config: const SceneTransitionConfig(
              type: SceneTransitionType.crossfade,
              duration: 0.05,
            ),
            onDone: () => done = true,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 30));
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, isTrue);
    img.dispose();
  });

  test('AudioBusGraph & DSP effects (LowPass, Eq, Compressor, Limiter, Delay, Pitch, Reverb)', () {
    final samples = Float32List.fromList([0.1, 0.8, -0.9, 0.5, -0.3, 0.2, 0.7, -0.6]);
    const sr = 44100;

    final lp = LowPassFilterEffect(cutoffHz: 800)..process(samples, sampleRate: sr);
    lp.reset();

    final eq = EqEffect(lowGain: 1.2, midGain: 0.9, highGain: 1.1)
      ..process(samples, sampleRate: sr);
    eq.reset();

    final comp = CompressorEffect(thresholdDb: -12, ratio: 4)
      ..process(samples, sampleRate: sr);
    comp.reset();

    final lim = LimiterEffect(ceilingDb: -1.0)..process(samples, sampleRate: sr);
    lim.reset();

    final delay = DelayEffect(delayMs: 1, feedback: 0.3, wetMix: 0.4)
      ..process(samples, sampleRate: sr);
    delay.reset();

    final pitch = PitchShiftEffect(pitchFactor: 1.5)..process(samples, sampleRate: sr);
    pitch.reset();

    final rParams = ReverbParameters(
      decayTime: 1.2,
      preDelay: 0.02,
      wetLevel: 0.3,
      damping: 0.4,
      roomSize: 0.7,
    );
    final rev = ReverbEffect.fromParameters(rParams)
      ..applyParameters(rParams)
      ..process(samples, sampleRate: sr);
    rev.reset();

    final graph = AudioBusGraph();
    expect(graph.busNames, contains('master'));
    expect(graph['master'], isNotNull);
    graph.addBus('sfx_sub', parentName: 'effects', volume: 0.5);
    graph.addEffect('sfx_sub', lp);
    graph.setVolume('sfx_sub', 0.8);
    expect(graph.effectiveGain('sfx_sub'), closeTo(0.8, 1e-6));
    expect(graph.effectiveGain('unknown'), 0.0);

    final buf = Float32List.fromList([0.5, -0.5, 0.25]);
    graph.processBus('sfx_sub', buf, sampleRate: sr);

    graph.setSolo('voice', true);
    expect(graph.effectiveGain('sfx_sub'), 0.0);
    expect(graph.effectiveGain('voice'), 1.0);
    graph.processBus('sfx_sub', buf, sampleRate: sr);
    expect(buf.every((v) => v == 0.0), isTrue);

    graph.setSolo('voice', false);
    graph.setMuted('sfx_sub', true);
    expect(graph.effectiveGain('sfx_sub'), 0.0);

    expect(graph.removeBus('master'), isFalse);
    expect(graph.removeBus('sfx_sub'), isTrue);
  });

  test('DialogueBoxScene populate, buttons, choice advance, loadAssets fallback', () async {
    final table = StringTable(const {
      'en': {
        'n1': 'Hello hero',
        'c1': 'Next',
        'n2': 'Goodbye',
      },
    });
    final graph = DialogueGraph(
      startNodeId: 'n1',
      nodes: {
        'n1': DialogueNode(
          id: 'n1',
          speaker: 'NPC',
          textKey: 'n1',
          choices: [
            DialogueChoice(
              textKey: 'c1',
              onSelectEvent: 'pick_next',
              nextNodeId: 'n2',
            ),
          ],
        ),
        'n2': DialogueNode(
          id: 'n2',
          speaker: 'NPC',
          textKey: 'n2',
          choices: const [],
        ),
      },
    );
    final runner = DialogueRunner(graph: graph, stringTable: table);
    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerRenderingComponents(world);
    final scenes = SceneController();
    final scene = _TestDialogueScene(runner);
    await scene.populate(world, scenes, GameState());

    final buttons = scene.buttons();
    expect(buttons.length, 1);
    expect(buttons.first.label, isNotEmpty);

    final reg = await scene.loadAssets();
    expect(reg, isNotNull);

    scene.onButtonPressed('c1', scenes);
    expect(runner.currentNode?.id, 'n2');
    // Calling with unknown actionId is safe
    scene.onButtonPressed('missing', scenes);
  });

  test('UiBuilder & UiButton & UiNode helpers', () async {
    final world = World(width: 400, height: 600);
    registerCoreComponents(world);
    registerRenderingComponents(world);
    final builder = UiBuilder(world, _Palette(), width: 400, height: 600, dy: 10);

    final bg = builder.background();
    expect(bg.isHidden, isFalse);
    bg.hide();
    expect(bg.isHidden, isTrue);
    bg.show(10, 20);

    builder.circle(20, 20, 12, 0xFFFF0000);
    builder.ring(50, 50, 20, 0xFF00FF00);
    builder.diamond(80, 80, 16, 16, 0xFF0000FF);

    var tapped = false;
    var pressed = false;
    builder.onPress = () => pressed = true;
    final btn = builder.add(
      builder.button(
        const UiRect(10, 100, 120, 40),
        'Play',
        () => tapped = true,
        filled: true,
      ),
    );
    btn.setText('Start');
    expect(builder.tap(50, 120), isTrue);
    expect(tapped, isTrue);
    expect(pressed, isTrue);
    btn.setVisible(false);
    expect(builder.tap(50, 120), isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 110));
  });
}
