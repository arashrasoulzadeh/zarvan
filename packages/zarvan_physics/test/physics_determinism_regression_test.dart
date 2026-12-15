import 'dart:convert';
import 'dart:math' as math;

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

World _buildCollisionScene(int seed, int n) {
  final cols = math.sqrt(n).ceil();
  final w = World(width: cols * 12.0 + 64, height: cols * 12.0 + 64, seed: seed);
  registerCoreComponents(w);
  registerPhysicsComponents(w);
  w.addSystem(MovementSystem());
  w.addSystem(CollisionSystem());
  final pos = w.componentsOf<Position>();
  final vel = w.componentsOf<Velocity>();
  final col = w.componentsOf<Collider>();
  final rng = WorldRandom(seed);
  for (var i = 0; i < n; i++) {
    final e = w.spawn();
    pos.set(e, Position(32.0 + (i % cols) * 12.0, 32.0 + (i ~/ cols) * 12.0));
    vel.set(e, Velocity((rng.nextDouble() - 0.5) * 80, (rng.nextDouble() - 0.5) * 80));
    col.set(e, Collider(5.0));
  }
  return w;
}

void main() {
  group('P0-I Physics & Parallel Job Determinism', () {
    test('MovementSystem + CollisionSystem produce identical state across runs', () {
      final a = _buildCollisionScene(777, 200);
      final b = _buildCollisionScene(777, 200);
      for (var t = 0; t < 40; t++) {
        a.step(1 / 60);
        b.step(1 / 60);
      }
      expect(jsonEncode(a.save()), equals(jsonEncode(b.save())));
    });

    test('PathfindingJob produces identical paths sequentially and on JobSystem', () async {
      final grid = [
        for (var r = 0; r < 24; r++)
          [for (var c = 0; c < 24; c++) (r % 2 == 1 && c % 2 == 1 && (r + c) % 3 != 0) ? 1 : 0],
      ];
      final inputs = [
        for (var i = 0; i < 8; i++)
          PathfindingInput(
            startX: 8,
            startY: 8 + (i % 4) * 32.0,
            goalX: 23 * 16.0 + 8,
            goalY: 23 * 16.0 + 8,
            grid: grid,
            tileWidth: 16,
            tileHeight: 16,
          ),
      ];
      final job = PathfindingJob();
      final seq = [for (final inp in inputs) job.run(inp)];

      final pool = JobSystem(workerCount: 2);
      try {
        final par = await pool.dispatchBatch(job, inputs);
        expect(par.length, seq.length);
        for (var i = 0; i < seq.length; i++) {
          expect(par[i].path.length, seq[i].path.length);
          for (var j = 0; j < seq[i].path.length; j++) {
            expect(par[i].path[j].x, seq[i].path[j].x);
            expect(par[i].path[j].y, seq[i].path[j].y);
          }
        }
      } finally {
        pool.shutdown();
      }
    });

    test('mixed-radius two-tier collision detects small-small and large-small overlaps', () {
      final w = World(width: 1000, height: 1000, seed: 42);
      registerCoreComponents(w);
      registerPhysicsComponents(w);
      w.addSystem(CollisionSystem());

      final events = <(EntityId, EntityId)>[];
      w.on<CollisionEvent>((e) => events.add((e.a, e.b)));

      // 12 small colliders (r=4): pair (s0, s1) overlaps, s2 overlaps giant.
      final small = <EntityId>[];
      for (var i = 0; i < 12; i++) {
        final e = w.spawn();
        small.add(e);
        w.setComponent(e, Collider(4.0));
        w.setComponent(e, Position(50.0 + i * 60.0, 50.0));
      }
      w.setComponent(small[1], Position(54.0, 50.0)); // overlaps small[0]
      w.setComponent(small[2], Position(510.0, 500.0)); // inside giant

      // 1 giant collider (r=200) at (500, 500).
      final giant = w.spawn();
      w.setComponent(giant, Position(500.0, 500.0));
      w.setComponent(giant, Collider(200.0, pushable: false));

      w.step(1 / 60);

      bool hasPair(EntityId x, EntityId y) =>
          events.any((p) => (p.$1 == x && p.$2 == y) || (p.$1 == y && p.$2 == x));

      expect(hasPair(small[0], small[1]), isTrue);
      expect(hasPair(giant, small[2]), isTrue);
      expect(events.length, 2);
    });

    test('PackedBroadphaseJob matches CollisionBroadphaseJob sequentially and across JobSystem', () async {
      final rng = DeterministicRandom(12345);
      final entities = <CollisionEntity>[];
      final entityMap = <int, CollisionEntity>{};
      for (var i = 1; i <= 250; i++) {
        final e = CollisionEntity(
          id: i,
          x: rng.nextDouble() * 400.0,
          y: rng.nextDouble() * 400.0,
          radius: 8.0,
          collisionGroup: 1,
          collisionMask: 1,
          pushable: true,
        );
        entities.add(e);
        entityMap[i] = e;
      }

      final baseline = CollisionBroadphaseJob().run(
        CollisionBroadphaseInput(
          cellSize: 32.0,
          worldWidth: 400.0,
          entities: entities,
          entityMap: entityMap,
        ),
      );
      final expectedFlat = <int>[
        for (final p in baseline.pairs) ...[p.a.id, p.b.id],
      ];

      // Synchronous packed run
      final packedSync = const PackedBroadphaseJob().run(
        PackedBroadphaseInput.fromEntities(
          cellSize: 32.0,
          worldWidth: 400.0,
          entities: entities,
        ),
      );
      expect(packedSync.pairCount, baseline.pairs.length);
      expect(packedSync.materializePairs(), equals(expectedFlat));

      // Worker-isolate packed run via JobSystem
      final jobs = JobSystem(workerCount: 2);
      await jobs.start();
      try {
        final out = await jobs.dispatch(
          const PackedBroadphaseJob(),
          PackedBroadphaseInput.fromEntities(
            cellSize: 32.0,
            worldWidth: 400.0,
            entities: entities,
          ),
        );
        expect(out.pairCount, baseline.pairs.length);
        expect(out.materializePairs(), equals(expectedFlat));
      } finally {
        jobs.shutdown();
      }
    });
  });
}
