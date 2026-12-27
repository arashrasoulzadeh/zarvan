import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

class _MutableValues {
  final List<int> values;
  _MutableValues(this.values);
}

void main() {
  late World world;
  late EntityId first;
  late EntityId second;

  setUp(() {
    world = World(width: 100, height: 100, seed: 42);
    registerCoreComponents(world);
    first = world.spawnWith([Position(1, 2), Velocity(3, 4)]);
    second = world.spawnWith([Position(10, 20)]);
  });
  tearDown(() => world.dispose());

  test('ID selection preserves live insertion order after recycling', () {
    for (var i = 0; i < 12; i++) {
      world.spawnWith([Position(i.toDouble(), 0)]);
    }
    world.destroy(first);
    final reused = world.spawnWith([Position(30, 40)]);
    expect(reused, first);
    final snapshot = WorldObservation.snapshot(
      world,
      entities: [reused, -1, second, reused],
      components: {'position'},
    );
    expect((snapshot['entities'] as List).map((e) => e['id']), [
      second,
      reused,
    ]);
    expect(world.entities.selectAlive([reused, second, reused, -1]), [
      second,
      reused,
    ]);
    expect(
      (WorldObservation.snapshot(world, entities: [])['entities'] as List),
      isEmpty,
    );
  });

  test('ID selection matches live iteration across repeated reuse', () {
    final manager = EntityManager();
    for (var i = 0; i < 50; i++) {
      manager.create();
    }
    for (var round = 0; round < 20; round++) {
      for (var id = round % 3; id < 50; id += 3) {
        manager.destroy(id);
      }
      for (var i = 0; i < 17; i++) {
        manager.create();
      }
      manager.ensureAlive(70);
      final selected = {for (var id = 0; id < 80; id += 4) id};
      expect(
        manager.selectAlive(selected),
        manager.all.where(selected.contains),
      );
    }
  });

  test('projection detaches nested component JSON from live state', () {
    world.components.register<_MutableValues>(
      'values',
      (v) => {
        'nested': {'values': v.values},
      },
      (json) => _MutableValues([]),
    );
    final value = _MutableValues([1, 2]);
    world.setComponent(first, value);
    final snapshot = WorldObservation.snapshot(
      world,
      entities: [first],
      components: {'values'},
    );
    value.values.add(3);
    final components =
        (snapshot['entities'] as List).single['components'] as Map;
    expect(components['values']['nested']['values'], [1, 2]);
    (components['values']['nested']['values'] as List).add(9);
    expect(value.values, [1, 2, 3]);
  });

  test(
    'projects components and inclusive bounds without changing the world',
    () {
      final snapshot = WorldObservation.snapshot(
        world,
        components: {'position'},
        region: ObservationRegion(1, 2, 9, 18),
      );
      final entities = snapshot['entities'] as List;
      expect(snapshot['partial'], isTrue);
      expect(entities.map((e) => e['id']), [first, second]);
      expect(entities.first['components'], {
        'position': {'x': 1.0, 'y': 2.0},
      });
      expect(world.getComponent<Velocity>(first)!.x, 3);
      expect(
        (WorldObservation.snapshot(world, entities: [second])['entities']
            as List),
        hasLength(1),
      );
      expect(
        (WorldObservation.snapshot(world, components: {})['entities'] as List)
            .first['components'],
        isEmpty,
      );
      expect(
        () => WorldObservation.snapshot(world, components: {'missing'}),
        throwsArgumentError,
      );
      expect(() => ObservationRegion(0, 0, -1, 2), throwsArgumentError);
      expect(() => ObservationRegion(double.nan, 0, 1, 1), throwsArgumentError);
    },
  );

  test(
    'adaptive exports synchronize on threshold, interval and mode changes',
    () {
      final exporter = AdaptiveWorldExporter(
        fullThreshold: .75,
        fullInterval: 3,
      );
      expect(exporter.export(world, dirtyEntities: [first])['full'], isTrue);
      world.getComponent<Position>(first)!.x++;
      final delta = exporter.export(world, dirtyEntities: [first]);
      expect(delta['full'], isFalse);
      expect((delta['entities'] as List).first['id'], first);
      expect(
        exporter.export(world, dirtyEntities: [first, second])['full'],
        isTrue,
      );
      expect(exporter.export(world, dirtyEntities: [])['full'], isFalse);
      expect(exporter.export(world, dirtyEntities: [])['full'], isFalse);
      expect(exporter.export(world, dirtyEntities: [])['full'], isTrue);
      expect(exporter.export(world)['full'], isTrue);
      expect(exporter.export(world, dirtyEntities: [])['full'], isTrue);
      exporter.reset();
      expect(exporter.export(world)['full'], isTrue);
    },
  );

  test('validates policy and starts a baseline for a different world', () {
    expect(() => AdaptiveWorldExporter(fullThreshold: 0), throwsArgumentError);
    expect(() => AdaptiveWorldExporter(fullInterval: 0), throwsArgumentError);
    final exporter = AdaptiveWorldExporter();
    exporter.export(world);
    final other = World(width: 10, height: 10);
    expect(exporter.export(other)['full'], isTrue);
    other.dispose();
  });
}
