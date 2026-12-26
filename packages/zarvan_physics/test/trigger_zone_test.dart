import 'package:zarvan_core/zarvan_core.dart';
import 'package:test/test.dart';

import 'package:zarvan_physics/zarvan_physics.dart';

World _buildWorld() {
  final world = World(width: 500, height: 500);
  registerCoreComponents(world);
  registerPhysicsComponents(world);
  world.addSystem(CollisionSystem());
  return world;
}

void main() {
  test('TriggerZone round-trips through toJson/fromJson', () {
    final zone = TriggerZone('checkpointA', data: {'x': 1});
    final decoded = TriggerZone.fromJson(zone.toJson());
    expect(decoded.triggerId, 'checkpointA');
    expect(decoded.data, {'x': 1});
  });

  test(
    'installTriggerZones fires TriggerEvent when something touches a TriggerZone',
    () {
      final world = _buildWorld();
      final player = world.spawn();
      world.componentsOf<Position>().set(player, Position(0, 0));
      world.componentsOf<Collider>().set(player, Collider(10));

      final zone = world.spawn();
      world.componentsOf<Position>().set(zone, Position(5, 0));
      world.componentsOf<Collider>().set(zone, Collider(10));
      world.componentsOf<TriggerZone>().set(
        zone,
        TriggerZone('bossIntro', data: {'lineId': 3}),
      );

      installTriggerZones(world);

      TriggerEvent? received;
      world.events.on<TriggerEvent>((e) => received = e);

      world.step(0.016);

      expect(received, isNotNull);
      expect(received!.triggerId, 'bossIntro');
      expect(received!.zone, zone);
      expect(received!.other, player);
      expect(received!.data, {'lineId': 3});
    },
  );

  test('trigger zones activate authored variable signal rules', () {
    final world = _buildWorld();
    world.defineVariables([
      VariableDefinition(
        id: 'coins',
        name: 'Coins',
        scope: VariableScope.game,
        type: VariableType.integer,
        defaultValue: 0,
      ),
    ]);
    world.installVariableRules([
      VariableRule(
        id: 'pickup',
        signal: 'coin.touch',
        conditions: const [],
        actions: const [
          VariableAction(
            VariableReference('coins'),
            VariableOperation.increment,
            value: 1,
          ),
        ],
      ),
    ], {});
    final player = world.spawn();
    world.componentsOf<Position>().set(player, Position(0, 0));
    world.componentsOf<Collider>().set(player, Collider(10));
    final zone = world.spawn();
    world.componentsOf<Position>().set(zone, Position(5, 0));
    world.componentsOf<Collider>().set(zone, Collider(10));
    world.componentsOf<TriggerZone>().set(zone, TriggerZone('coin.touch'));
    installTriggerZones(world);
    world.step(0.016);
    expect(world.variables!.read(const VariableAddress('coins')), 1);
    world.step(0.016);
    expect(world.variables!.read(const VariableAddress('coins')), 1);
    world.componentsOf<Position>().get(player)!.x = 100;
    world.step(0.016);
    world.componentsOf<Position>().get(player)!.x = 0;
    world.step(0.016);
    expect(world.variables!.read(const VariableAddress('coins')), 2);
    world.dispose();
  });

  test(
    'a trigger zone never elastically swaps velocity (no Velocity component)',
    () {
      final world = _buildWorld();
      final player = world.spawn();
      world.componentsOf<Position>().set(player, Position(0, 0));
      world.componentsOf<Velocity>().set(player, Velocity(50, 0));
      world.componentsOf<Collider>().set(player, Collider(10));

      final zone = world.spawn();
      world.componentsOf<Position>().set(zone, Position(5, 0));
      world.componentsOf<Collider>().set(zone, Collider(10));
      world.componentsOf<TriggerZone>().set(zone, TriggerZone('checkpointA'));
      // Deliberately no Velocity on the zone.

      installTriggerZones(world);
      world.step(0.016);

      expect(
        world.componentsOf<Velocity>().get(player)!.x,
        50,
        reason: 'unaffected by the trigger zone touch',
      );
    },
  );

  test('colliding with a non-TriggerZone entity fires no TriggerEvent', () {
    final world = _buildWorld();
    final a = world.spawn();
    world.componentsOf<Position>().set(a, Position(0, 0));
    world.componentsOf<Collider>().set(a, Collider(10));
    final b = world.spawn();
    world.componentsOf<Position>().set(b, Position(5, 0));
    world.componentsOf<Collider>().set(b, Collider(10));

    installTriggerZones(world);
    var fired = false;
    world.events.on<TriggerEvent>((_) => fired = true);

    world.step(0.016);

    expect(fired, isFalse);
  });

  test('both sides being TriggerZones fires an event for each', () {
    final world = _buildWorld();
    final a = world.spawn();
    world.componentsOf<Position>().set(a, Position(0, 0));
    world.componentsOf<Collider>().set(a, Collider(10));
    world.componentsOf<TriggerZone>().set(a, TriggerZone('zoneA'));
    final b = world.spawn();
    world.componentsOf<Position>().set(b, Position(5, 0));
    world.componentsOf<Collider>().set(b, Collider(10));
    world.componentsOf<TriggerZone>().set(b, TriggerZone('zoneB'));

    installTriggerZones(world);
    final ids = <String>[];
    world.events.on<TriggerEvent>((e) => ids.add(e.triggerId));

    world.step(0.016);

    expect(ids.toSet(), {'zoneA', 'zoneB'});
  });
}
