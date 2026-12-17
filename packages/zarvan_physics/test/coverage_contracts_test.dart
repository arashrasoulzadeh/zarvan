import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

void main() {
  test('packed broadphase returns no pairs for zero or one entity', () {
    final entity = CollisionEntity(
      id: 7,
      x: 10,
      y: 10,
      radius: 5,
      collisionGroup: 1,
      collisionMask: 1,
      pushable: false,
    );
    for (final entities in <List<CollisionEntity>>[[], [entity]]) {
      final input = PackedBroadphaseInput.fromEntities(
        cellSize: 10,
        worldWidth: 100,
        entities: entities,
      );
      final output = const PackedBroadphaseJob().run(input);
      expect(output.pairCount, 0);
      expect(output.materializePairs(), isEmpty);
    }
  });

  test('registered physics components preserve their data through JSON', () {
    final world = World(width: 100, height: 100);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    final original = world.spawn();
    final restored = world.spawn();
    final data = <String, dynamic>{
      'joint': Joint(kind: JointKind.rope, length: 42, anchorX: 12).toJson(),
      'conveyorZone': ConveyorZone(speedX: 12, speedY: -4).toJson(),
      'teleporter': Teleporter(targetX: 60, targetY: 20).toJson(),
    };
    world.components.applyToEntity(original, data);
    final serialized = world.components.serializeEntity(original);
    expect(serialized, data);
    world.components.applyToEntity(restored, serialized);
    expect(world.components.serializeEntity(restored), data);
    expect(ConveyorZoneSystem().name, 'conveyor-zone');
    expect(TeleporterSystem().name, 'teleporter');
  });

  test('path point copies preserve unspecified coordinates and flags', () {
    final original = PathPoint(2, 3, jumpRequired: true);
    final copy = original.copyWith(y: 8, jumpRequired: false, climbRequired: true);
    expect((copy.x, copy.y, copy.jumpRequired, copy.climbRequired),
        (2, 8, false, true));
    expect((original.x, original.y, original.jumpRequired, original.climbRequired),
        (2, 3, true, false));
    final unchanged = copy.copyWith();
    expect((unchanged.x, unchanged.y, unchanged.jumpRequired, unchanged.climbRequired),
        (2, 8, false, true));
  });

  test('grid rectangle includes edges but excludes adjacent cells', () {
    final rect = GridRect(2, 3, 4, 5);
    expect(rect.contains(2, 3), isTrue);
    expect(rect.contains(5, 7), isTrue);
    for (final (x, y) in [(1, 3), (6, 3), (2, 2), (2, 8)]) {
      expect(rect.contains(x, y), isFalse);
    }
    expect(rect.overlaps(GridRect(5, 7, 2, 2)), isTrue);
    for (final other in [
      GridRect(6, 3, 1, 1),
      GridRect(0, 3, 1, 1),
      GridRect(2, 8, 1, 1),
      GridRect(2, 0, 1, 1),
    ]) {
      expect(rect.overlaps(other), isFalse);
      expect(other.overlaps(rect), isFalse);
    }
  });

  test('tile patterns match clipped borders and reject conflicting tiles', () {
    final pattern = TilePattern(List<int>.filled(9, 7), 7);
    final grid = List<int>.filled(9, 7);
    expect(pattern.centerTile, 7);
    expect(pattern.matches(grid, 3, 0, 0), isTrue);
    expect(pattern.matches(grid, 3, 2, 2), isTrue);
    expect(pattern.matches(grid, 3, 1, 1), isTrue);
    grid[4] = 8;
    expect(pattern.matches(grid, 3, 1, 1), isFalse);
    expect(pattern.matches(grid, 3, 0, 0), isFalse);
  });

  test('combined generator delegates deterministic dungeon and cave contracts', () {
    final generator = ProceduralLevelGenerator(seed: 42);
    expect(generator.generateDungeon(20, 20),
        BSPGenerator(seed: 42).generate(20, 20));
    expect(generator.generateCave(20, 20),
        CellularAutomataGenerator(seed: 43).generate(20, 20));
    expect(generator.generateWFC(20, 20), isNull);
  });

  test('entity ray beginning inside a circle hits its exit surface', () {
    final world = World(width: 100, height: 100);
    registerCoreComponents(world);
    registerPhysicsComponents(world);
    final id = world.spawn();
    world.componentsOf<Position>().set(id, Position(10, 10));
    world.componentsOf<Collider>().set(id, Collider(5));
    final hit = raycastEntities(world, fromX: 10, fromY: 10, toX: 30, toY: 10);
    expect(hit, isNotNull);
    expect(hit!.entity, id);
    expect(hit.x, closeTo(15, 1e-9));
    expect(hit.distance, closeTo(5, 1e-9));
    expect(raycastEntities(world, fromX: 10, fromY: 10, toX: 12, toY: 10), isNull);
  });

  test('spatial hash clamps distant coordinates without opposite-edge aliasing', () {
    final hash = SpatialHash(cellSize: 1, worldWidth: 100);
    hash.insert(1, -1e9, -1e9);
    hash.insert(2, -2e9, -2e9);
    hash.insert(3, 1e9, 1e9);
    hash.insert(4, 2e9, 2e9);
    final pairs = <Set<int>>[];
    hash.forEachNearbyPair((a, b) => pairs.add({a, b}));
    expect(pairs, unorderedEquals([{1, 2}, {3, 4}]));
    hash.clear();
    pairs.clear();
    hash.insert(5, 0, 0);
    hash.forEachNearbyPair((a, b) => pairs.add({a, b}));
    expect(pairs, isEmpty);
  });
}
