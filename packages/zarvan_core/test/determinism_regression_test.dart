import 'dart:convert';

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

class _OrderLogSystem extends System {
  @override
  final String name;
  final List<String> log;
  _OrderLogSystem(this.name, this.log);

  @override
  void update(World world, double dt) => log.add(name);
}

class _DeterministicMover extends System {
  @override
  String get name => 'det_mover';

  @override
  void update(World world, double dt) {
    // Iterate in entity-id order so store swap-remove history cannot alter
    // random draws or accumulation order.
    final ids = world.entities.all.toList()..sort();
    final pos = world.componentsOf<Position>();
    final vel = world.componentsOf<Velocity>();
    for (final id in ids) {
      final p = pos.get(id);
      final v = vel.get(id);
      if (p == null || v == null) continue;
      v.x += (world.random.nextDouble() - 0.5) * 4.0;
      v.y += (world.random.nextDouble() - 0.5) * 4.0;
      p.x += v.x * dt;
      p.y += v.y * dt;
    }
  }
}

World _buildSeededWorld(int seed, int n) {
  final w = World(width: 2000, height: 2000, seed: seed);
  registerCoreComponents(w);
  w.addSystem(_DeterministicMover());
  final pos = w.componentsOf<Position>();
  final vel = w.componentsOf<Velocity>();
  for (var i = 0; i < n; i++) {
    final e = w.spawn();
    pos.set(e, Position(w.random.nextDouble() * 500, w.random.nextDouble() * 500));
    vel.set(e, Velocity((w.random.nextDouble() - 0.5) * 20, (w.random.nextDouble() - 0.5) * 20));
  }
  return w;
}

void main() {
  group('P0-I Determinism Regression Contract', () {
    test('identical initial state and seed produce identical world JSON', () {
      final a = _buildSeededWorld(1337, 120);
      final b = _buildSeededWorld(1337, 120);

      for (var t = 0; t < 60; t++) {
        a.step(1 / 60);
        b.step(1 / 60);
      }

      expect(jsonEncode(a.save()), equals(jsonEncode(b.save())));
      expect(a.random.state, equals(b.random.state));
      expect(a.tick, equals(b.tick));
    });

    test('FixedStepper produces identical state across different frame chunking', () {
      const step = 1 / 60;
      final a = _buildSeededWorld(2026, 60);
      final b = _buildSeededWorld(2026, 60);

      final stepperA = FixedStepper(step);
      final stepperB = FixedStepper(step);

      // 60 frames at 60 Hz = 1.0s
      for (var i = 0; i < 60; i++) {
        stepperA.advance(step, a.step);
      }
      // 30 frames at 30 Hz = 1.0s (2 fixed steps per frame)
      for (var i = 0; i < 30; i++) {
        stepperB.advance(step * 2, b.step);
      }

      expect(a.tick, 60);
      expect(b.tick, 60);
      expect(jsonEncode(a.save()), equals(jsonEncode(b.save())));
    });

    test('save/load and WorldSnapshot restore preserve exact future simulation', () {
      final reference = _buildSeededWorld(9001, 80);
      for (var t = 0; t < 30; t++) {
        reference.step(1 / 60);
      }
      final saved = reference.save();
      final snapshot = WorldSnapshot.capture(reference);

      // Advance reference another 30 ticks.
      for (var t = 0; t < 30; t++) {
        reference.step(1 / 60);
      }

      // Restore via World.load into a fresh world with matching seed.
      final fromSave = World(width: 2000, height: 2000, seed: 9001);
      registerCoreComponents(fromSave);
      fromSave.addSystem(_DeterministicMover());
      fromSave.load(saved);
      for (var t = 0; t < 30; t++) {
        fromSave.step(1 / 60);
      }

      // Restore via WorldSnapshot into another fresh world with matching seed.
      final fromSnap = World(width: 2000, height: 2000, seed: 9001);
      registerCoreComponents(fromSnap);
      fromSnap.addSystem(_DeterministicMover());
      snapshot.restoreInto(fromSnap);
      for (var t = 0; t < 30; t++) {
        fromSnap.step(1 / 60);
      }

      final expected = jsonEncode(reference.save());
      expect(jsonEncode(fromSave.save()), equals(expected));
      expect(jsonEncode(fromSnap.save()), equals(expected));
    });

    test('system execution order follows SystemPhase and registration order', () {
      final log = <String>[];
      final w = World(width: 100, height: 100);
      w.addSystem(_OrderLogSystem('late_1', log), phase: SystemPhase.late);
      w.addSystem(_OrderLogSystem('phys_1', log), phase: SystemPhase.physics);
      w.addSystem(_OrderLogSystem('pre_1', log), phase: SystemPhase.prePhysics);
      w.addSystem(_OrderLogSystem('post_1', log), phase: SystemPhase.postPhysics);
      w.addSystem(_OrderLogSystem('phys_2', log), phase: SystemPhase.physics);

      w.step(1 / 60);
      expect(log, ['pre_1', 'phys_1', 'phys_2', 'post_1', 'late_1']);
    });

    test('WorldRandom seeded sequences are reproducible and state-restorable', () {
      final r1 = WorldRandom(42);
      final r2 = WorldRandom(42);
      final seq1 = [for (var i = 0; i < 100; i++) r1.nextInt(1 << 20)];
      final seq2 = [for (var i = 0; i < 100; i++) r2.nextInt(1 << 20)];
      expect(seq1, equals(seq2));

      final savedState = r1.state;
      final tail1 = [for (var i = 0; i < 50; i++) r1.nextDouble()];
      final r3 = WorldRandom(0)..state = savedState;
      final tail3 = [for (var i = 0; i < 50; i++) r3.nextDouble()];
      expect(tail1, equals(tail3));
    });
  });
}
