import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Action, Text, Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AnimationClip, AnimationEvent, AnimationState & AnimationSystem', () {
    test('toJson/fromJson round-trip and sequence memoization', () {
      final ev = const AnimationEvent('sfx', {'id': 'step'});
      final evBack = AnimationEvent.fromJson(ev.toJson());
      expect(evBack.type, 'sfx');
      expect(evBack.data['id'], 'step');

      final c1 = AnimationClip.sequence(
        'walk',
        'w',
        3,
        frameDurationSeconds: 0.2,
        loop: false,
        frameOffsetsX: const [0, 1, 2],
        frameOffsetsY: const [0, -1, 0],
        frameEvents: const [
          [AnimationEvent('start')],
          [],
          [AnimationEvent('end')],
        ],
      );
      final c2 = AnimationClip.sequence(
        'walk',
        'w',
        3,
        frameDurationSeconds: 0.2,
        loop: false,
        frameOffsetsX: const [0, 1, 2],
        frameOffsetsY: const [0, -1, 0],
        frameEvents: const [
          [AnimationEvent('start')],
          [],
          [AnimationEvent('end')],
        ],
      );
      expect(identical(c1, c2), isTrue);

      final s = AnimationState(c1, frameIndex: 1, elapsed: 0.05, crossfadeSeconds: 0.2);
      final sBack = AnimationState.fromJson(s.toJson());
      expect(sBack.frameIndex, 1);
      expect(sBack.crossfadeSeconds, 0.2);
      expect(sBack.clip.frameRegions, ['w_0', 'w_1', 'w_2']);
      expect(sBack.clip.frameOffsetsX, [0, 1, 2]);
      expect(sBack.clip.frameOffsetsY, [0, -1, 0]);
      expect(sBack.clip.frameEvents![0].single.type, 'start');
    });

    test('AnimationSystem advances frames, loops, stops and emits events', () {
      final world = World(width: 400, height: 300);
      registerRenderingComponents(world);
      final sys = AnimationSystem();
      expect(sys.name, 'animation');

      final events = <AnimationFrameEvent>[];
      world.events.on<AnimationFrameEvent>(events.add);

      final e = world.spawn();
      world.componentsOf<Sprite>().set(e, Sprite('a', 'f0'));
      world.componentsOf<AnimationState>().set(
        e,
        AnimationState(
          AnimationClip(
            'loopClip',
            const ['f0', 'f1'],
            frameDurationSeconds: 0.1,
            loop: true,
            frameOffsetsX: const [1, 2],
            frameOffsetsY: const [3, 4],
            frameEvents: const [
              [AnimationEvent('a')],
              [AnimationEvent('b')],
            ],
          ),
        ),
      );

      sys.update(world, 0.05);
      world.events.flush();
      expect(events.map((e) => e.type), ['a']);
      expect(world.componentsOf<Sprite>().get(e)!.offsetX, 1);

      sys.update(world, 0.1);
      world.events.flush();
      expect(world.componentsOf<Sprite>().get(e)!.region, 'f1');
      expect(events.map((e) => e.type), ['a', 'b']);

      // Loop back to frame 0
      sys.update(world, 0.1);
      world.events.flush();
      expect(world.componentsOf<Sprite>().get(e)!.region, 'f0');
      expect(events.map((e) => e.type), ['a', 'b', 'a']);

      // Non-looping clip stops on last frame
      final e2 = world.spawn();
      world.componentsOf<Sprite>().set(e2, Sprite('a', 'x0'));
      world.componentsOf<AnimationState>().set(
        e2,
        AnimationState(
          AnimationClip('once', const ['x0', 'x1'], frameDurationSeconds: 0.1, loop: false),
        ),
      );
      sys.update(world, 0.5);
      expect(world.componentsOf<Sprite>().get(e2)!.region, 'x1');
      expect(world.componentsOf<AnimationState>().get(e2)!.playing, isFalse);

      // Empty clip skipped
      final e3 = world.spawn();
      world.componentsOf<Sprite>().set(e3, Sprite('a', 'z'));
      world.componentsOf<AnimationState>().set(
        e3,
        AnimationState(AnimationClip('empty', const [])),
      );
      sys.update(world, 0.1);
    });
  });

  group('SpriteStates & SpriteStateSystem', () {
    test('toJson/fromJson, playSpriteState, finish return to restState, holdState', () {
      final world = World(width: 400, height: 300);
      registerRenderingComponents(world);
      final statesSys = SpriteStateSystem();
      final animSys = AnimationSystem();
      expect(statesSys.name, 'spriteState');

      final ss = SpriteStates({
        'idle': const SpriteClip(atlasId: 'idle_a', frames: 2, loop: true),
        'attack': const SpriteClip(
          atlasId: 'atk_a',
          frames: 2,
          loop: false,
          frameSeconds: 0.1,
          frameEvents: [
            [],
            [AnimationEvent('hit')],
          ],
        ),
        'death': const SpriteClip(atlasId: 'dead_a', frames: 1, loop: false),
      });
      final roundTrip = SpriteStates.fromJson(ss.toJson());
      expect(roundTrip.clips.keys, containsAll(['idle', 'attack', 'death']));
      expect(roundTrip.clips['attack']!.frameEvents![1].single.type, 'hit');

      final e = world.spawn();
      world.componentsOf<Sprite>().set(e, Sprite('idle_a', '0'));
      world.componentsOf<SpriteStates>().set(e, ss);

      playSpriteState(world, e, 'missing'); // ignored
      playSpriteState(world, e, 'attack');
      statesSys.update(world, 0.016);
      expect(ss.current, 'attack');
      expect(world.componentsOf<Sprite>().get(e)!.atlasId, 'atk_a');

      animSys.update(world, 0.5);
      expect(spriteStateFinished(world, e, 'attack'), isTrue);

      // Returns to restState
      statesSys.update(world, 0.016);
      expect(ss.current, 'idle');

      // Enter hold state
      playSpriteState(world, e, 'death');
      statesSys.update(world, 0.016);
      expect(ss.current, 'death');
      playSpriteState(world, e, 'attack'); // ignored in hold state
      statesSys.update(world, 0.016);
      expect(ss.current, 'death');
    });
  });

  group('SplitScreenLayout & SplitScreenView', () {
    test('rects for 1, 2 (auto/sideBySide/stacked), 3, 4 and range error', () {
      expect(() => SplitScreenLayout.rects(0, const Size(400, 200)), throwsRangeError);
      expect(() => SplitScreenLayout.rects(5, const Size(400, 200)), throwsRangeError);

      expect(SplitScreenLayout.rects(1, const Size(400, 200)).length, 1);
      final wide = SplitScreenLayout.rects(2, const Size(400, 200), gap: 4);
      expect(wide[0].width, 198);
      expect(wide[1].left, 202);

      final tall = SplitScreenLayout.rects(2, const Size(200, 400), gap: 4);
      expect(tall[0].height, 198);
      expect(tall[1].top, 202);

      final stacked = SplitScreenLayout.rects(
        2,
        const Size(400, 200),
        orientation: SplitOrientation.stacked,
      );
      expect(stacked[0].width, 400);

      final side = SplitScreenLayout.rects(
        2,
        const Size(200, 400),
        orientation: SplitOrientation.sideBySide,
      );
      expect(side[0].height, 400);

      expect(SplitScreenLayout.rects(3, const Size(400, 400)).length, 3);
      expect(SplitScreenLayout.rects(4, const Size(400, 400)).length, 4);
    });

    testWidgets('SplitScreenView renders two views', (tester) async {
      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerRenderingComponents(world);
      final reg = AtlasRegistry();
      await tester.pumpWidget(
        MaterialApp(
          home: SizedBox(
            width: 400,
            height: 200,
            child: SplitScreenView(
              world: world,
              atlasRegistry: reg,
              cameras: [Camera(), Camera()],
              followEntities: const [null, null],
            ),
          ),
        ),
      );
      expect(find.byKey(const ValueKey('split-view-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('split-view-1')), findsOneWidget);
    });
  });

  group('FrameTimingLogger & summarizeFrameTimings', () {
    test('percentile, summarizeFrameTimings, logger start/flush/stop', () {
      expect(percentile(const [], 0.5), 0);
      expect(percentile(const [1, 2, 3, 4, 5], 0.5), 3);

      final empty = summarizeFrameTimings(const [], const []);
      expect(empty.frames, 0);
      expect(empty.jankyShare, 0);

      final summary = summarizeFrameTimings(
        const [5, 10, 20],
        const [4, 18, 8],
        budgetMs: 16.7,
        windowSeconds: 0.5,
      );
      expect(summary.frames, 3);
      expect(summary.jankyShare, closeTo(2 / 3, 0.01));
      expect(summary.toString(), contains('fps=6'));

      final lines = <String>[];
      final logger = FrameTimingLogger(
        interval: Duration.zero,
        sink: lines.add,
      );
      logger.flush(); // empty noop
      logger.start();
      logger.start(); // idempotent
      logger.stop();
      logger.stop(); // idempotent
    });
  });

  group('installRenderingSystems', () {
    test('installs ParticleSystem on world', () {
      final world = World(width: 200, height: 200, seed: 7);
      registerRenderingComponents(world);
      installRenderingSystems(world);
      expect(world.debug(), contains('particle'));
    });
  });
}
