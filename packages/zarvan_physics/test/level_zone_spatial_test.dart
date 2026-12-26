import 'dart:math';

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

// Straight scans serve as the behavioral oracle for the spatial fast path.
class _ScanConveyor extends System {
  @override
  String get name => 'scan-conveyor';

  @override
  void update(World world, double dt) {
    final zones = world.componentsOf<ConveyorZone>();
    if (dt <= 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    for (var i = 0; i < zones.length; i++) {
      final id = zones.entityAt(i);
      final z = zones.denseAt(i);
      final center = positions.get(id);
      if (center == null) continue;
      final x = center.x, y = center.y;
      for (var k = 0; k < velocities.length; k++) {
        final body = velocities.entityAt(k);
        if (body == id) continue;
        final p = positions.get(body);
        if (p == null ||
            (p.x - x).abs() > z.width / 2 ||
            (p.y - y).abs() > z.height / 2)
          continue;
        p.x += z.speedX * dt;
        p.y += z.speedY * dt;
      }
    }
  }
}

class _ScanTeleporter extends System {
  final cooling = <EntityId, double>{};
  @override
  String get name => 'scan-teleporter';

  @override
  void update(World world, double dt) {
    cooling.removeWhere((_, left) => left - dt <= 0);
    if (cooling.isNotEmpty) cooling.updateAll((_, left) => left - dt);
    final zones = world.componentsOf<Teleporter>();
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    for (var i = 0; i < zones.length; i++) {
      final id = zones.entityAt(i);
      final z = zones.denseAt(i);
      final center = positions.get(id);
      if (center == null) continue;
      var tx = z.targetX, ty = z.targetY;
      if (z.targetEntity != null) {
        final dest = positions.get(z.targetEntity!);
        if (dest == null) continue;
        tx = dest.x;
        ty = dest.y;
      }
      final x = center.x, y = center.y;
      for (var k = 0; k < velocities.length; k++) {
        final body = velocities.entityAt(k);
        if (body == id || cooling.containsKey(body)) continue;
        final p = positions.get(body);
        if (p == null ||
            (p.x - x).abs() > z.width / 2 ||
            (p.y - y).abs() > z.height / 2)
          continue;
        p.x = tx;
        p.y = ty;
        if (z.cooldown > 0) cooling[body] = z.cooldown;
        world.events.emit(Teleported(entity: body, teleporter: id));
      }
    }
  }
}

World _fixture({bool shared = false, bool nonfinite = false}) {
  final random = Random(42);
  final world = World(width: 10000, height: 10000, seed: 42);
  registerCoreComponents(world);
  registerPhysicsComponents(world);
  final positions = world.componentsOf<Position>();
  final velocities = world.componentsOf<Velocity>();
  final common = Position(0, 0);
  for (var i = 0; i < 300; i++) {
    final id = world.spawn();
    positions.set(
      id,
      shared && i < 2
          ? common
          : Position(
              (i % 20) * 128.0 + random.nextDouble() * 8,
              (i ~/ 20) * 128.0 + random.nextDouble() * 8,
            ),
    );
    velocities.set(id, Velocity(0, 0));
    if (nonfinite && i == 2) positions.get(id)!.x = double.nan;
  }
  for (var i = 0; i < 150; i++) {
    final id = world.spawn();
    final x = (i % 20) * 128.0, y = (i ~/ 20) * 128.0;
    positions.set(id, Position(x, y));
    // Some zones are bodies too, so their centers can move during a tick.
    if (i % 17 == 0) velocities.set(id, Velocity(0, 0));
    world.componentsOf<ConveyorZone>().set(
      id,
      ConveyorZone(width: 32, height: 32, speedX: 1200, speedY: 0),
    );
    world.componentsOf<Teleporter>().set(
      id,
      Teleporter(
        width: 40,
        height: 40,
        targetX: x + 128,
        targetY: y,
        targetEntity: i % 7 == 0 ? 1 + i : null,
        cooldown: i % 3 == 0 ? 0 : 0.2,
      ),
    );
  }
  return world;
}

void main() {
  for (final (shared, nonfinite) in [
    (false, false),
    (true, false),
    (false, true),
  ]) {
    test(
      'spatial zones match ordered scans (shared=$shared nonfinite=$nonfinite)',
      () {
        final actual = _fixture(shared: shared, nonfinite: nonfinite);
        final expected = _fixture(shared: shared, nonfinite: nonfinite);
        final conveyor = ConveyorZoneSystem(), scanConveyor = _ScanConveyor();
        final tele = TeleporterSystem(), scanTele = _ScanTeleporter();
        final actualEvents = <(EntityId, EntityId)>[];
        final expectedEvents = <(EntityId, EntityId)>[];
        actual.events.on<Teleported>(
          (e) => actualEvents.add((e.entity, e.teleporter)),
        );
        expected.events.on<Teleported>(
          (e) => expectedEvents.add((e.entity, e.teleporter)),
        );
        for (var tick = 0; tick < 8; tick++) {
          conveyor.update(actual, 0.05);
          scanConveyor.update(expected, 0.05);
          tele.update(actual, 0.05);
          scanTele.update(expected, 0.05);
          actual.events.flush();
          expected.events.flush();
          expect(actualEvents, expectedEvents);
          final a = actual.componentsOf<Position>(),
              b = expected.componentsOf<Position>();
          for (var i = 0; i < a.length; i++) {
            final id = a.entityAt(i);
            final ap = a.get(id)!, bp = b.get(id)!;
            if (bp.x.isNaN) {
              expect(ap.x.isNaN, isTrue);
            } else {
              expect(ap.x, bp.x, reason: 'tick $tick entity $id x');
            }
            expect(ap.y, bp.y, reason: 'tick $tick entity $id y');
          }
        }
      },
    );
  }
}
