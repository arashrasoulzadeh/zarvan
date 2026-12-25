import 'package:test/test.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('RigidBodyWorld2D', () {
    test('resolves elastic head-on collision and fires callback', () {
      final world = RigidBodyWorld2D(leftBound: 0, rightBound: 400);
      final a = RigidBody2D(
        x: 100,
        y: 100,
        vx: 120,
        radius: 15,
        mass: 1,
        restitution: 0.9,
      );
      final b = RigidBody2D(
        x: 125,
        y: 100,
        vx: -120,
        radius: 15,
        mass: 1,
        restitution: 0.9,
      );
      world
        ..add(a)
        ..add(b);

      var hits = 0;
      world.onCollision = (_, _, speed) {
        if (speed > 10) hits++;
      };

      world.step(1 / 60);

      expect(hits, 1);
      expect(a.vx, lessThan(0));
      expect(b.vx, greaterThan(0));
      expect((b.x - a.x).abs(), greaterThan(25));
    });

    test('transfers tangential spin during glancing collision', () {
      final world = RigidBodyWorld2D(leftBound: 0, rightBound: 400, friction: 0.6);
      final a = RigidBody2D(x: 100, y: 100, vx: 100, vy: 120, radius: 20);
      final b = RigidBody2D(x: 130, y: 100, vx: -100, vy: -80, radius: 20);
      world
        ..add(a)
        ..add(b);

      world.step(1 / 60);

      expect(a.angularVel.abs() + b.angularVel.abs(), greaterThan(0.1));
    });

    test('bounces off left and right walls', () {
      final world = RigidBodyWorld2D(
        leftBound: 0,
        rightBound: 200,
        wallRestitution: 0.8,
      );
      final body = RigidBody2D(x: 10, y: 50, vx: -300, radius: 15);
      world.add(body);

      world.step(1 / 60);

      expect(body.x, greaterThanOrEqualTo(15));
      expect(body.vx, greaterThan(0));
    });

    test('applies radial explosion shockwaves and shared VortexForce', () {
      final vortex = VortexForce(
        centerX: 200,
        centerY: 200,
        radius: 150,
        pullStrength: 180,
        swirlStrength: 320,
      );
      final world = RigidBodyWorld2D(
        leftBound: 0,
        rightBound: 400,
        forces: [vortex],
      );
      final left = RigidBody2D(x: 150, y: 200, radius: 12);
      final right = RigidBody2D(x: 250, y: 200, radius: 12);
      world
        ..add(left)
        ..add(right);

      world.applyRadialExplosion(
        cx: 200,
        cy: 200,
        radius: 140,
        impulseStrength: 300,
      );
      world.step(1 / 60);

      expect(left.vx, lessThan(0));
      expect(right.vx, greaterThan(0));
    });
  });
}
