import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('VerletRope', () {
    test('initializes evenly between anchor and head', () {
      final rope = VerletRope(nodeCount: 11, segmentLength: 10)
        ..reset(100, 200, 100, 100);

      expect(rope.nodeCount, 11);
      expect(rope.xs[0], 100);
      expect(rope.ys[0], 200);
      expect(rope.xs[10], 100);
      expect(rope.ys[10], 100);
      expect(rope.ys[5], closeTo(150, 1e-6));
    });

    test('stays stable under sharp circular sweeps', () {
      final rope = VerletRope(
        nodeCount: 30,
        segmentLength: 12,
        substeps: 3,
        constraintIterations: 12,
        bendStiffness: 0.14,
        forces: [
          GravityForce(gy: 24),
          FluidDragForce(linear: 1.8),
          WindForce(gustStrength: 20),
        ],
      )..reset(200, 500, 200, 240);

      for (var i = 0; i < 180; i++) {
        final angle = i * 0.14;
        final headX = 200 + math.cos(angle) * 110;
        final headY = 260 + math.sin(angle) * 90 - i * 0.6;
        final res = rope.step(
          1 / 60,
          anchorX: 200,
          anchorY: 500,
          headX: headX,
          headY: headY,
          time: i / 60,
        );

        expect(rope.xs[0], closeTo(200, 1e-6));
        expect(rope.ys[0], closeTo(500, 1e-6));
        expect(rope.xs[rope.nodeCount - 1], closeTo(headX, 1e-6));
        expect(rope.ys[rope.nodeCount - 1], closeTo(headY, 1e-6));
        expect(res.totalLength.isFinite, isTrue);
        expect(res.tension.isFinite, isTrue);
      }
    });

    test('computes damped restoring pull when taut and zero when slack', () {
      final rope = VerletRope(nodeCount: 11, segmentLength: 10)
        ..reset(0, 100, 0, 50);

      final slack = rope.step(
        1 / 60,
        anchorX: 0,
        anchorY: 100,
        headX: 0,
        headY: 50,
      );
      expect(slack.isTaut, isFalse);
      expect(slack.tension, closeTo(0.5, 1e-6));
      expect(slack.pullY, 0);

      final taut = rope.step(
        1 / 60,
        anchorX: 0,
        anchorY: 100,
        headX: 0,
        headY: -20,
        headVy: -100,
      );
      expect(taut.isTaut, isTrue);
      expect(taut.tension, greaterThan(1.0));
      expect(taut.pullY, greaterThan(0));
    });

    test('detects VortexForce deflection and radial impulse', () {
      final vortex = VortexForce(
        centerX: 100,
        centerY: 150,
        radius: 120,
        pullStrength: 200,
        swirlStrength: 400,
      );
      final rope = VerletRope(
        nodeCount: 15,
        segmentLength: 12,
        forces: [FluidDragForce(linear: 1.0), vortex],
      )..reset(60, 220, 60, 80);

      final before = rope.xs[7];
      for (var i = 0; i < 30; i++) {
        rope.step(1 / 60, anchorX: 60, anchorY: 220, headX: 60, headY: 80);
      }
      expect((rope.xs[7] - before).abs(), greaterThan(2.0));

      final impRope = VerletRope(nodeCount: 15, segmentLength: 12)
        ..reset(0, 160, 0, 0);
      final beforeImp = impRope.xs[7];
      impRope.applyRadialImpulse(
        cx: -20,
        cy: impRope.ys[7],
        radius: 100,
        strength: 5000,
        dt: 1 / 60,
      );
      impRope.step(1 / 60, anchorX: 0, anchorY: 160, headX: 0, headY: 0);
      expect(impRope.xs[7], greaterThan(beforeImp + 0.5));
    });

    test('detects self-intersection loop and point-in-loop test', () {
      final rope = VerletRope(nodeCount: 12, segmentLength: 10);
      final pts = [
        (0.0, 100.0),
        (0.0, 70.0),
        (0.0, 40.0),
        (25.0, 25.0),
        (45.0, 40.0),
        (45.0, 65.0),
        (20.0, 75.0),
        (-15.0, 55.0),
        (-25.0, 40.0),
        (-30.0, 25.0),
        (-35.0, 10.0),
        (-40.0, -5.0),
      ];
      for (var i = 0; i < pts.length; i++) {
        rope.xs[i] = pts[i].$1;
        rope.ys[i] = pts[i].$2;
        rope.oldXs[i] = pts[i].$1;
        rope.oldYs[i] = pts[i].$2;
      }

      final loop = rope.findLatestLoop();
      expect(loop, isNotNull);
      expect(loop!.crossX, closeTo(0.0, 1e-4));
      expect(rope.isPointInLoop(25.0, 50.0, loop), isTrue);
      expect(rope.isPointInLoop(200.0, 200.0, loop), isFalse);
    });

    test('resolveFloor, resolveCircleObstacle, and splitAt work cleanly', () {
      final rope = VerletRope(nodeCount: 8, segmentLength: 10)
        ..reset(0, 0, 0, 70);
      rope.ys[4] = 100;
      rope.resolveFloor(50);
      expect(rope.ys[4], 50);

      rope.xs[2] = 5;
      rope.ys[2] = 0;
      rope.resolveCircleObstacle(0, 0, 20);
      expect(rope.xs[2], closeTo(20, 1e-6));

      final (left, right) = rope.splitAt(3);
      expect(left.nodeCount, 4);
      expect(right.nodeCount, 5);
      expect(left.xs[3], right.xs[0]);
      expect(left.ys[3], right.ys[0]);
      expect(() => rope.splitAt(1), throwsArgumentError);
    });
  });
}
