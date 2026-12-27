import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('Collider shapes serialization', () {
    test('round-trips aabb, obb, capsule, polygon, segment, compound', () {
      final shapes = [
        Collider.aabb(10, 20),
        Collider.obb(12, 8, angle: 0.5),
        Collider.capsule(6, 14, angle: 0.2),
        Collider.polygon(const [(0, -10), (10, 10), (-10, 10)]),
        Collider.segment(const [(-10, 0), (10, 0)], thickness: 3),
        Collider.compound([Collider(5), Collider.aabb(8, 8)]),
      ];
      for (final s in shapes) {
        final copy = Collider.fromJson(s.toJson());
        expect(copy.shape, s.shape);
        expect(copy.halfWidth, closeTo(s.halfWidth, 1e-6));
        expect(copy.halfHeight, closeTo(s.halfHeight, 1e-6));
        expect(copy.angle, closeTo(s.angle, 1e-6));
        expect(copy.boundingRadius, closeTo(s.boundingRadius, 1e-6));
      }
    });
  });

  group('testColliderPair narrow-phase', () {
    test('AABB vs AABB detects overlap and separation', () {
      final a = Collider.aabb(10, 10);
      final b = Collider.aabb(10, 10);
      final hit = testColliderPair(a, 0, 0, b, 15, 0);
      expect(hit, isNotNull);
      expect(hit!.penetration, closeTo(5, 1e-6));
      expect(hit.normalX, closeTo(1, 1e-6));
      expect(testColliderPair(a, 0, 0, b, 25, 0), isNull);
    });

    test('OBB vs Circle handles rotation', () {
      final obb = Collider.obb(20, 5, angle: math.pi / 4);
      final circle = Collider(5);
      expect(testColliderPair(obb, 0, 0, circle, 12, 12), isNotNull);
      expect(testColliderPair(obb, 0, 0, circle, 20, -20), isNull);
    });

    test('Capsule vs Circle and Capsule vs Capsule', () {
      final cap = Collider.capsule(5, 15);
      final circle = Collider(5);
      expect(testColliderPair(cap, 0, 0, circle, 8, 12), isNotNull);
      expect(testColliderPair(cap, 0, 0, circle, 15, 12), isNull);

      final cap2 = Collider.capsule(5, 15);
      expect(testColliderPair(cap, 0, 0, cap2, 9, 0), isNotNull);
      expect(testColliderPair(cap, 0, 0, cap2, 12, 0), isNull);
    });

    test('Polygon vs Polygon, Polygon vs Circle, Segment vs Circle', () {
      final tri = Collider.polygon(const [(0, -10), (12, 10), (-12, 10)]);
      expect(testColliderPair(tri, 0, 0, tri, 6, 0), isNotNull);
      expect(testColliderPair(tri, 0, 0, tri, 40, 0), isNull);
      expect(testColliderPair(tri, 0, 0, Collider(4), 0, 0), isNotNull);

      final seg = Collider.segment(const [(-20, 0), (20, 0)], thickness: 2);
      expect(testColliderPair(seg, 0, 0, Collider(5), 0, 5), isNotNull);
      expect(testColliderPair(seg, 0, 0, Collider(5), 0, 12), isNull);
    });
  });

  group('RigidBodyWorld2D P1 expansions', () {
    test('sleeps low-speed bodies and wakes on impulse', () {
      final world = RigidBodyWorld2D(leftBound: -200, rightBound: 200);
      final body = RigidBody2D(x: 0, y: 0, vx: 0.5, allowSleep: true);
      world.add(body);
      for (var i = 0; i < 40; i++) {
        world.step(1 / 60);
      }
      expect(body.isSleeping, isTrue);
      body.applyImpulse(100, 0);
      expect(body.isSleeping, isFalse);
      expect(body.vx, greaterThan(50));
    });

    test('resolves TileMap collision and non-circle AABB bodies', () {
      final map = TileMap(
        cols: 4,
        rows: 4,
        tileWidth: 32,
        tileHeight: 32,
        tiles: [
          0, 0, 0, 0,
          0, 0, 0, 0,
          1, 1, 1, 1,
          1, 1, 1, 1,
        ],
        solidTileIds: const {1},
      );
      final world = RigidBodyWorld2D(
        leftBound: 0,
        rightBound: 200,
        tileMap: map,
        enableCcd: true,
      );
      final b = RigidBody2D(x: 48, y: 40, vy: 600, radius: 10);
      world.add(b);
      world.step(1 / 30);
      expect(b.y, lessThanOrEqualTo(54.5));
    });

    test('caches persistent manifolds and supports snapshot/restore', () {
      final world = RigidBodyWorld2D(leftBound: -100, rightBound: 100);
      final a = RigidBody2D(x: -5, y: 0, vx: 50, shape: Collider.aabb(10, 10));
      final b = RigidBody2D(x: 5, y: 0, vx: -50, shape: Collider.aabb(10, 10));
      world.add(a);
      world.add(b);
      final snap = world.captureSnapshot();
      world.step(1 / 60);
      expect(world.manifolds, isNotEmpty);

      world.restoreSnapshot(snap);
      expect(world.manifolds, isEmpty);
      expect(world.bodies.first.x, closeTo(-5, 1e-6));
      expect(world.bodies.first.shape?.shape, ColliderShape.aabb);
    });
  });
}
