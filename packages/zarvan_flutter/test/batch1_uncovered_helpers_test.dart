import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

class _FakeSceneController extends SceneController {
  int popped = 0;

  @override
  void popOverlay() => popped++;
}

class _TestCreditsScene extends CreditsScene {
  @override
  List<CreditsEntry> get credits => const [
    CreditsEntry('Title', style: CreditsStyle.title),
    CreditsEntry('Section', style: CreditsStyle.section),
    CreditsEntry('Name', style: CreditsStyle.name),
    CreditsEntry('Body', style: CreditsStyle.body),
    CreditsEntry('Plain'),
  ];
}

void main() {
  group('ReverbZone & ReverbZoneManager', () {
    test('contains, getIntensity, getParameters and blending', () {
      final zone1 = ReverbZone(
        x: 0,
        y: 0,
        width: 200,
        height: 200,
        fadeDistance: 20,
        decayTime: 3.0,
        wetLevel: 0.6,
      );
      expect(zone1.contains(100, 100), isTrue);
      expect(zone1.contains(-15, 100), isTrue);
      expect(zone1.contains(-50, 100), isFalse);

      expect(zone1.getIntensity(100, 100), 1.0);
      expect(zone1.getIntensity(-50, 100), 0.0);
      expect(zone1.getIntensity(0, 100), closeTo(0.0, 0.01));
      expect(zone1.getIntensity(10, 100), closeTo(0.5, 0.01));
      expect(zone1.getIntensity(190, 100), closeTo(0.5, 0.01));
      expect(zone1.getIntensity(100, 10), closeTo(0.5, 0.01));
      expect(zone1.getIntensity(100, 190), closeTo(0.5, 0.01));

      final mgr = ReverbZoneManager();
      final empty = mgr.getParametersAt(100, 100);
      expect(empty.wetLevel, 0);

      final zone2 = ReverbZone(
        x: 50,
        y: 50,
        width: 200,
        height: 200,
        fadeDistance: 20,
        decayTime: 1.0,
        wetLevel: 0.4,
      );
      mgr.addZone(zone1);
      mgr.addZone(zone2);
      final blended = mgr.getParametersAt(100, 100);
      expect(blended.wetLevel, greaterThan(0));
      mgr.removeZone(zone2);
      mgr.clear();
      expect(mgr.getParametersAt(100, 100).wetLevel, 0);
    });
  });

  group('ViewportScrollController', () {
    test('clamp, jumpTo, scrollTo, scrollBy, drag and smooth update', () {
      final c = ViewportScrollController(maxOffset: 100, offset: -10);
      expect(c.offset, 0);
      expect(c.maxOffset, 100);
      expect(c.dragging, isFalse);

      c.scrollTo(50);
      expect(c.offset, 50);
      c.scrollBy(30, smooth: true);
      expect(c.targetOffset, 80);
      expect(c.offset, 50);

      c.update(0.05);
      expect(c.offset, greaterThan(50));
      c.update(2.0);
      expect(c.offset, closeTo(80, 0.01));
      c.update(0);

      c.beginDrag();
      expect(c.dragging, isTrue);
      c.dragTo(20);
      expect(c.offset, 60);
      c.endDrag();
      expect(c.dragging, isFalse);

      c.dragTo(-10);
      expect(c.offset, 70);

      c.setMaxOffset(40);
      expect(c.offset, 40);
      c.jumpTo(10);
      expect(c.offset, 10);
    });
  });

  group('IndependentImageCarousel', () {
    test('validates args, nextFor, setSlot and error paths', () {
      expect(
        () => IndependentImageCarousel<String>(items: const [], initial: const ['a']),
        throwsArgumentError,
      );
      expect(
        () => IndependentImageCarousel<String>(
          items: const ['a', 'b'],
          initial: const ['a', 'a'],
        ),
        throwsArgumentError,
      );

      final c = IndependentImageCarousel<String>(
        items: const ['a', 'b', 'c'],
        initial: const ['a', 'b'],
        random: Random(1),
      );
      expect(c.current, ['a', 'b']);
      expect(c.nextFor(0), 'c');
      c.setSlot(0, 'c');
      expect(c.current, ['c', 'b']);
      expect(() => c.setSlot(0, 'b'), throwsArgumentError);
      expect(() => c.setSlot(0, 'z'), throwsArgumentError);

      final full = IndependentImageCarousel<String>(
        items: const ['a', 'b'],
        initial: const ['a', 'b'],
      );
      expect(full.nextFor(0), isNull);
    });
  });

  group('TabTransitionController', () {
    test('select short and long distances, update to completion', () {
      final c = TabTransitionController(initialIndex: 0);
      expect(c.targetIndex, 0);
      expect(c.isAnimating, isFalse);
      expect(c.blurSigma, 0);

      c.select(0); // no-op
      expect(c.isAnimating, isFalse);

      c.select(1);
      expect(c.isAnimating, isTrue);
      c.update(0);
      c.update(0.1);
      expect(c.value, greaterThan(0));
      c.update(1.0);
      expect(c.value, 1);
      expect(c.isAnimating, isFalse);

      c.select(4);
      c.update(0.1);
      expect(c.blurSigma, greaterThan(0));
      c.update(1.0);
      expect(c.blurSigma, 0);
      expect(c.targetIndex, 4);
    });
  });

  group('CreditsScene', () {
    test('populate, scroll update to completion and tap to skip', () async {
      final world = World(width: 400, height: 300);
      registerCoreComponents(world);
      registerRenderingComponents(world);
      final scenes = _FakeSceneController();
      final scene = _TestCreditsScene();
      await scene.populate(world, scenes, GameState());
      expect(scene.showOnScreenControls, isFalse);
      expect(scene.ambientBrightness, 1.0);

      scene.update(1.0, world);
      scene.update(100.0, world);
      expect(scenes.popped, 1);
      scene.update(1.0, world); // finished branch
      scene.handleTap(world, scenes, Offset.zero);
      expect(scenes.popped, 2);
    });
  });

  group('VideoPlayer, PlayVideoStep & VideoScene', () {
    test('initialize, play, pause, seek, volume, speed, loop, complete, scene & step', () async {
      var completed = false;
      final vp = VideoPlayer(assetPath: 'assets/intro.mp4', loop: false)
        ..onComplete = () => completed = true;
      vp.play(); // ignored before initialize
      expect(vp.isPlaying, isFalse);

      await vp.initialize();
      expect(vp.isInitialized, isTrue);
      vp.setVolume(2.0);
      expect(vp.volume, 1.0);
      vp.setPlaybackSpeed(10.0);
      expect(vp.playbackSpeed, 4.0);
      vp.seek(const Duration(seconds: -5));
      expect(vp.position, Duration.zero);
      vp.seek(const Duration(seconds: 999));
      expect(vp.position, vp.duration);
      vp.seek(const Duration(seconds: 5));
      expect(vp.position, const Duration(seconds: 5));

      vp.play();
      expect(vp.isPlaying, isTrue);
      vp.update(10.0);
      expect(completed, isTrue);
      expect(vp.isPlaying, isFalse);
      vp.pause();
      vp.stop();
      vp.dispose();

      final looping = VideoPlayer(assetPath: 'assets/loop.mp4', loop: true);
      final world = World(width: 200, height: 200);
      registerCoreComponents(world);
      registerRenderingComponents(world);
      final scene = VideoScene(video: looping);
      final scenes = SceneController();
      await scene.populate(world, scenes, GameState());
      expect(looping.isPlaying, isTrue);
      scene.update(40.0, world); // wraps around
      expect(looping.position, Duration.zero);
      scene.handleTap(world, scenes, Offset.zero);
      expect(looping.isPlaying, isFalse);
      scene.handleTap(world, scenes, Offset.zero);
      expect(looping.isPlaying, isTrue);

      final step = PlayVideoStep(video: VideoPlayer(assetPath: 'assets/s.mp4'));
      step.start(world);
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(step.update(world, 0.1), isFalse);
      step.skip(world);
      expect(step.update(world, 0.1), isTrue);
    });
  });
}
