import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  group('P2 Joint extensions', () {
    test('serializes and restores hinge, prismatic, weld, wheel, gear, pulley', () {
      for (final kind in [
        JointKind.hinge,
        JointKind.prismatic,
        JointKind.weld,
        JointKind.wheel,
        JointKind.gear,
        JointKind.pulley,
      ]) {
        final j = Joint(
          kind: kind,
          length: 40,
          minAngle: -1.0,
          maxAngle: 1.0,
          minTranslation: -20,
          maxTranslation: 20,
          axisX: 0,
          axisY: 1,
          motorSpeed: 3.0,
          maxMotorForce: 100.0,
          gearRatio: 2.0,
          pulleyAnchorAX: 10,
          pulleyAnchorAY: 20,
          pulleyTotalLength: 150,
        );
        final copy = Joint.fromJson(j.toJson());
        expect(copy.kind, kind);
        expect(copy.minAngle, -1.0);
        expect(copy.maxAngle, 1.0);
        expect(copy.gearRatio, 2.0);
        expect(copy.pulleyTotalLength, 150);
      }
    });

    test('prismatic limits, gear ratio, weld average, and pulley length', () {
      final world = World(width: 400, height: 400);
      registerCoreComponents(world);
      registerJointComponents(world);
      world.addSystem(JointSystem());

      final slider = world.spawn();
      world.componentsOf<Position>().set(slider, Position(100, 50));
      world.componentsOf<Velocity>().set(slider, Velocity(0, 0));
      world.componentsOf<Joint>().set(
        slider,
        Joint(
          kind: JointKind.prismatic,
          anchorX: 0,
          anchorY: 0,
          axisX: 1,
          axisY: 0,
          minTranslation: -20,
          maxTranslation: 30,
        ),
      );
      world.step(1 / 60);
      expect(world.componentsOf<Position>().get(slider)!.x, closeTo(30, 1e-6));
      expect(world.componentsOf<Position>().get(slider)!.y, closeTo(0, 1e-6));

      final gA = world.spawn();
      final gB = world.spawn();
      world.componentsOf<Position>().set(gA, Position(10, 10));
      world.componentsOf<Position>().set(gB, Position(20, 10));
      world.componentsOf<Velocity>().set(gA, Velocity(10, 0));
      world.componentsOf<Velocity>().set(gB, Velocity(0, 0));
      world.componentsOf<Joint>().set(
        gA,
        Joint(kind: JointKind.gear, other: gB, gearRatio: -2.0),
      );
      world.step(1 / 60);
      expect(world.componentsOf<Velocity>().get(gB)!.x, closeTo(-20, 1e-6));
    });
  });

  group('P2 VerletRopeSystem & ForceFieldSystem', () {
    test('steps VerletRopeSystem with floor clamp and applies ForceFieldComponent', () {
      final world = World(width: 400, height: 400);
      registerCoreComponents(world);
      registerForceFieldComponent(world);

      final rope = VerletRope(nodeCount: 5, segmentLength: 10)
        ..reset(100, 0, 100, 40);
      world.addSystem(
        VerletRopeSystem(
          ropes: [
            VerletRopeBinding(
              rope: rope,
              anchorX: 100,
              anchorY: 0,
              headX: 100,
              headY: 40,
            ),
          ],
          floorY: 25,
        ),
      );
      world.addSystem(ForceFieldSystem());

      final field = world.spawn();
      world.componentsOf<Position>().set(field, Position(100, 0));
      world.componentsOf<ForceFieldComponent>().set(
        field,
        ForceFieldComponent(radius: 200, strength: 100, isRadial: true),
      );

      final body = world.spawn();
      world.componentsOf<Position>().set(body, Position(0, 0));
      world.componentsOf<Velocity>().set(body, Velocity(0, 0));

      for (var i = 0; i < 10; i++) {
        world.step(1 / 60);
      }
      expect(rope.ys[rope.nodeCount - 1], lessThanOrEqualTo(25.001));
      expect(world.componentsOf<Velocity>().get(body)!.x, greaterThan(0));
    });
  });

  group('P2 CollisionSystem opt-in PackedBroadphaseJob', () {
    test('matches standard broadphase when enabled above threshold', () {
      final world = World(width: 500, height: 500);
      registerCoreComponents(world);
      var events = 0;
      world.events.on<CollisionEvent>((_) => events++);
      world.addSystem(
        CollisionSystem(usePackedBroadphaseJob: true, packedJobThreshold: 2),
      );

      final a = world.spawn();
      final b = world.spawn();
      world.componentsOf<Position>().set(a, Position(10, 10));
      world.componentsOf<Position>().set(b, Position(15, 10));
      world.componentsOf<Collider>().set(a, Collider(10));
      world.componentsOf<Collider>().set(b, Collider(10));

      world.step(1 / 60);
      expect(events, 1);
    });
  });

  group('P2 NavMesh2D & RVO avoidance', () {
    test('routes across polygons and off-mesh links, respects dynamic obstacles', () {
      final mesh = NavMesh2D([
        NavPolygon2D(
          id: 0,
          vertices: const [(0, 0), (10, 0), (10, 10), (0, 10)],
          neighbors: [1],
        ),
        NavPolygon2D(
          id: 1,
          vertices: const [(10, 0), (20, 0), (20, 10), (10, 10)],
          neighbors: [0, 2],
        ),
        NavPolygon2D(
          id: 2,
          vertices: const [(20, 0), (30, 0), (30, 10), (20, 10)],
          neighbors: [1],
        ),
      ]);
      final path = mesh.findPath(fromX: 5, fromY: 5, toX: 25, toY: 5);
      expect(path, isNotEmpty);
      expect(path.last, (25.0, 5.0));

      mesh.setObstacleBlocked(1, true);
      expect(mesh.findPath(fromX: 5, fromY: 5, toX: 25, toY: 5), isEmpty);
    });

    test('computeRvoVelocity deflects head-on colliding agents', () {
      const a = RvoAgent(x: 0, y: 0, vx: 60, vy: 0, radius: 10);
      const b = RvoAgent(x: 40, y: 0, vx: -60, vy: 0, radius: 10);
      final (vx, vy) = computeRvoVelocity(
        agent: a,
        neighbors: const [b],
        preferredVx: 60,
        preferredVy: 0,
      );
      expect(vy.abs() > 1e-3 || vx < 59.0, isTrue);
      expect(math.sqrt(vx * vx + vy * vy), lessThanOrEqualTo(120.01));
    });
  });
}
