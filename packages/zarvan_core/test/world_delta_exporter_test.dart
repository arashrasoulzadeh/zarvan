import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  group('WorldDeltaExporter', () {
    test('first export returns full baseline and subsequent unchanged tick is empty', () {
      final world = World(width: 800, height: 600, seed: 42);
      registerCoreComponents(world);
      final e1 = world.spawnWith([Position(10, 20), Velocity(1, 0)]);
      final e2 = world.spawnWith([Position(30, 40)]);

      final exporter = WorldDeltaExporter();
      expect(exporter.hasBaseline, isFalse);

      final first = exporter.export(world);
      expect(first['full'], isTrue);
      expect(first['baseTick'], isNull);
      expect(first['tick'], 0);
      expect((first['entities'] as List).length, 2);
      expect((first['removed'] as List), isEmpty);
      expect(exporter.hasBaseline, isTrue);
      expect(exporter.trackedEntityCount, 2);

      // Step with no systems — nothing changes.
      world.step(1 / 60);
      final second = exporter.export(world);
      expect(second['full'], isFalse);
      expect(second['baseTick'], 0);
      expect(second['tick'], 1);
      expect((second['entities'] as List), isEmpty);
      expect((second['removed'] as List), isEmpty);

      // Mutate only e1.
      world.getComponent<Position>(e1)!.x = 99;
      world.step(1 / 60);
      final third = exporter.export(world);
      final thirdEntities = (third['entities'] as List).cast<Map<String, dynamic>>();
      expect(thirdEntities.length, 1);
      expect(thirdEntities.first['id'], e1);
      expect((thirdEntities.first['components'] as Map)['position']['x'], 99.0);

      // Destroy e2 (without immediately recycling its ID).
      world.destroy(e2);
      world.step(1 / 60);
      final fourth = exporter.export(world);
      expect((fourth['entities'] as List), isEmpty);
      expect(fourth['removed'], [e2]);
      expect(exporter.trackedEntityCount, 1);

      // Spawn e3.
      final e3 = world.spawnWith([Position(5, 6)]);
      world.step(1 / 60);
      final fifth = exporter.export(world);
      final fifthEntities = (fifth['entities'] as List).cast<Map<String, dynamic>>();
      expect(fifthEntities.map((e) => e['id']), [e3]);
      expect((fifth['removed'] as List), isEmpty);
      expect(exporter.trackedEntityCount, 2);
    });

    test('dirtyEntities fast path skips static entities and applies cleanly via applyPatch', () {
      final source = World(width: 800, height: 600, seed: 7);
      final mirror = World(width: 800, height: 600, seed: 7);
      registerCoreComponents(source);
      registerCoreComponents(mirror);

      final staticIds = <EntityId>[];
      for (var i = 0; i < 100; i++) {
        staticIds.add(source.spawnWith([Position(i.toDouble(), 0)]));
        mirror.spawnWith([Position(i.toDouble(), 0)]);
      }
      final mover = source.spawnWith([Position(0, 0), Velocity(10, 5)]);
      final mirrorMover = mirror.spawnWith([Position(0, 0), Velocity(10, 5)]);
      expect(mover, mirrorMover);

      final exporter = WorldDeltaExporter();
      exporter.export(source, compareValues: false);

      // Move only the single mover.
      source.getComponent<Position>(mover)!.x = 42.5;
      source.getComponent<Position>(mover)!.y = 17.25;
      source.step(1 / 60);

      final delta = exporter.export(
        source,
        dirtyEntities: [mover],
        compareValues: false,
      );
      final entities = (delta['entities'] as List).cast<Map<String, dynamic>>();
      expect(entities.length, 1);
      expect(entities.first['id'], mover);

      mirror.applyPatch(delta, strict: true);
      expect(mirror.getComponent<Position>(mirrorMover)!.x, 42.5);
      expect(mirror.getComponent<Position>(mirrorMover)!.y, 17.25);

      // Reset forces full snapshot again.
      exporter.reset();
      expect(exporter.hasBaseline, isFalse);
      final fullAgain = exporter.export(source);
      expect(fullAgain['full'], isTrue);
      expect((fullAgain['entities'] as List).length, 101);
    });
  });
}
