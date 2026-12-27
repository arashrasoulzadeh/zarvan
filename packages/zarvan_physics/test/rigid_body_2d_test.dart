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

    test('supports top/bottom bounds, kinematic bodies, and collision layer masks', () {
      final world = RigidBodyWorld2D(
        leftBound: 0,
        rightBound: 200,
        topBound: 0,
        bottomBound: 100,
        wallRestitution: 0.8,
        forces: [GravityForce(gx: 0, gy: 500)],
      );
      final dynamicBody = RigidBody2D(
        x: 50,
        y: 95,
        vy: 100,
        radius: 10,
        collisionLayer: 1,
        collisionMask: 2,
      );
      final ignoredBody = RigidBody2D(
        x: 55,
        y: 95,
        radius: 10,
        collisionLayer: 4,
        collisionMask: 4,
      );
      final kinematicBody = RigidBody2D(
        x: 100,
        y: 50,
        vx: 60,
        radius: 10,
        isKinematic: true,
      );
      var collided = false;
      world.onCollision = (_, _, _) => collided = true;
      world
        ..add(dynamicBody)
        ..add(ignoredBody)
        ..add(kinematicBody);

      world.step(1 / 60);

      expect(dynamicBody.y, lessThanOrEqualTo(90));
      expect(dynamicBody.vy, lessThan(0));
      expect(collided, isFalse);
      expect(kinematicBody.x, closeTo(101, 1e-6));
      expect(kinematicBody.y, closeTo(50, 1e-6));

      final snap = world.toJson();
      final restored = RigidBodyWorld2D(leftBound: 0, rightBound: 10);
      restored.restoreFromJson(snap);
      expect(restored.rightBound, 200);
      expect(restored.topBound, 0);
      expect(restored.bottomBound, 100);
      expect(restored.bodies.length, 3);
      expect(restored.bodies[2].isKinematic, isTrue);
      expect(restored.bodies[0].collisionMask, 2);
    });
  });
}
