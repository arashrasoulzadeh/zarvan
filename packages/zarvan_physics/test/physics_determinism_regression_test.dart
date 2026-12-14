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
  });
}
