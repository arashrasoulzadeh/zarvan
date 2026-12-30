import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  test('WorldSpatial boxCastEntities and capsuleCastEntities hit solid collider', () {
    final world = World(width: 400, height: 400);
    registerCoreComponents(world);
    final wall = world.spawn();
    world.setComponent(wall, Position(100, 100));
    world.setComponent(wall, Collider(16));

    final mover = world.spawn();
    world.setComponent(mover, Position(20, 100));

    final boxHit = world.boxCastEntities(
      20,
      100,
      160,
      100,
      halfWidth: 8,
      halfHeight: 8,
      exclude: mover,
    );
    expect(boxHit, isNotNull);

    final capsuleHit = world.capsuleCastEntities(
      20,
      100,
      160,
      100,
      radius: 8,
      halfHeight: 10,
      exclude: mover,
    );
    expect(capsuleHit, isNotNull);
  });

  test('PushableSystem rebuilds and reuses SpatialHash across radius changes', () {
    final world = World(width: 400, height: 400);
    registerCoreComponents(world);
    final pushSys = PushableSystem();

    final a = world.spawn();
    world.setComponent(a, Position(100, 100));
    world.setComponent(a, Velocity(20, 0));
    world.setComponent(a, Collider(16));
    world.setComponent(a, Pushable());

    final b = world.spawn();
    world.setComponent(b, Position(120, 100));
    world.setComponent(b, Velocity(0, 0));
    world.setComponent(b, Collider(16));
    world.setComponent(b, Pushable());

    // First call builds hash with cellSize = 32 (maxRadius > 12).
    pushSys.update(world, 0.016);
    // Second call reuses hash via clear().
    pushSys.update(world, 0.016);
    expect(world.getComponent<Position>(b)!.x, greaterThanOrEqualTo(120));
  });

  test('VerletRopeSystem exposes name and resolves floorY', () {
    final world = World(width: 400, height: 400);
    final rope = VerletRope(nodeCount: 6, segmentLength: 8);
    final sys = VerletRopeSystem(
      ropes: [VerletRopeBinding(rope: rope, anchorX: 50, anchorY: 10, headX: 50, headY: 80)],
      floorY: 40,
    );
    expect(sys.name, 'verlet_rope');
    sys.update(world, 0.016);
    expect(rope.ys[rope.nodeCount - 1], lessThanOrEqualTo(40.1));
    expect(rope.lastTension, greaterThanOrEqualTo(0.0));
  });

  test('ForceFieldComponent JSON round-trip, registration, and directional/radial force', () {
    final world = World(width: 400, height: 400);
    registerCoreComponents(world);
    registerForceFieldComponent(world);
    registerForceFieldComponent(world); // idempotent guard
    expect(world.components.isRegistered('force_field'), isTrue);

    final serialized = ForceFieldComponent(
      radius: 150,
      strength: 200,
      dirX: 3,
      dirY: 4,
      isRadial: false,
    ).toJson();
    final restored = ForceFieldComponent.fromJson(serialized);
    expect(restored.radius, 150);
    expect(restored.strength, 200);
    expect(restored.dirX, 3);
    expect(restored.dirY, 4);
    expect(restored.isRadial, isFalse);

    final fieldSys = ForceFieldSystem();
    expect(fieldSys.name, 'force_field');

    final field = world.spawn();
    world.setComponent(field, Position(100, 100));
    world.setComponent(field, restored);

    final body = world.spawn();
    world.setComponent(body, Position(120, 100));
    world.setComponent(body, Velocity(0, 0));

    fieldSys.update(world, 0.1);
    final v = world.getComponent<Velocity>(body)!;
    expect(v.x, greaterThan(0));
    expect(v.y, greaterThan(0));

    // Radial force + zero-direction guard
    final radialField = world.spawn();
    world.setComponent(radialField, Position(200, 100));
    world.setComponent(
      radialField,
      ForceFieldComponent(radius: 0, strength: 100, isRadial: true),
    );
    final prevX = v.x;
    fieldSys.update(world, 0.1);
    expect(v.x, greaterThan(prevX));
  });
}
