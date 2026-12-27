import 'package:zarvan_core/zarvan_core.dart';
import 'package:test/test.dart';

World _world() {
  final w = World(width: 10, height: 10);
  registerCoreComponents(w);
  return w;
}

void main() {
  group('EntityManager.ensureAlive / World.setTick', () {
    test('creates the exact id, keeps skipped ids reusable, is idempotent', () {
      final m = EntityManager();
      m.ensureAlive(3);
      expect(m.isAlive(3), isTrue);
      expect(m.count, 1);
      m.ensureAlive(3);
      expect(m.count, 1);
      final next = {m.create(), m.create(), m.create()};
      expect(next, {0, 1, 2});
      expect(m.create(), 4);
    });

    test('revives a freed id without duplicating it in the free list', () {
      final m = EntityManager();
      final a = m.create();
      m.create();
      m.destroy(a);
      m.ensureAlive(a);
      expect(m.isAlive(a), isTrue);
      expect(m.create(), 2);
    });

    test('setTick overrides the counter', () {
      final w = _world();
      w.setTick(41);
      w.step(0.1);
      expect(w.tick, 42);
    });
  });

  group('WorldSnapshot', () {
    test('capture is a deep copy: later changes do not alter it', () {
      final w = _world();
      final e = w.spawn();
      w.componentsOf<Position>().set(e, Position(1, 2));
      final snap = WorldSnapshot.capture(w);
      w.componentsOf<Position>().get(e)!.x = 99;
      expect(snap.entities[e]!['position']['x'], 1);
    });

    test(
      'restoreInto brings back moved, destroyed and added entities with original ids',
      () {
        final w = _world();
        final a = w.spawn();
        final b = w.spawn();
        w.componentsOf<Position>().set(a, Position(1, 1));
        w.componentsOf<Position>().set(b, Position(2, 2));
        w.step(0.1);
        final snap = WorldSnapshot.capture(w);

        w.componentsOf<Position>().get(a)!.x = 50;
        final c = w
            .spawn(); // spawned before the destroy, so it cannot reuse b's id
        w.componentsOf<Velocity>().set(c, Velocity(1, 1));
        w.destroy(b);
        w.step(0.1);

        snap.restoreInto(w);
        expect(w.tick, snap.tick);
        expect(w.componentsOf<Position>().get(a)!.x, 1);
        expect(w.entities.isAlive(b), isTrue);
        expect(w.componentsOf<Position>().get(b)!.y, 2);
        expect(w.entities.isAlive(c), isFalse);
        expect(w.componentsOf<Velocity>().has(c), isFalse);
      },
    );

    test('restore removes a component that was added after the snapshot', () {
      final w = _world();
      final e = w.spawn();
      w.componentsOf<Position>().set(e, Position(0, 0));
      final snap = WorldSnapshot.capture(w);
      w.componentsOf<Velocity>().set(e, Velocity(1, 0));
      snap.restoreInto(w);
      expect(w.componentsOf<Velocity>().has(e), isFalse);
    });

    test('unchanged entities are not recreated', () {
      final w = _world();
      final e = w.spawn();
      w.componentsOf<Position>().set(e, Position(1, 1));
      final instance = w.componentsOf<Position>().get(e);
      WorldSnapshot.capture(w).restoreInto(w);
      expect(identical(w.componentsOf<Position>().get(e), instance), isTrue);
    });

    test('JSON round trip', () {
      final w = _world();
      w.componentsOf<Position>().set(w.spawn(), Position(3, 4));
      final snap = WorldSnapshot.capture(w);
      final back = WorldSnapshot.fromJson(snap.toJson());
      expect(back.tick, snap.tick);
      expect(back.entities[0]!['position']['y'], 4);
    });
  });

  group('WorldDelta', () {
    WorldSnapshot snap(int tick, Map<int, double> xs) => WorldSnapshot(tick, {
      for (final e in xs.entries)
        e.key: {
          'position': {'x': e.value, 'y': 0.0},
        },
    });

    test('lists only changed, new and removed entities', () {
      final d = WorldDelta.between(
        snap(1, {0: 1, 1: 2, 2: 3}),
        snap(2, {0: 1, 1: 9, 3: 4}),
      );
      expect(d.changed.keys.toSet(), {1, 3});
      expect(d.removed, [2]);
      expect(d.baseTick, 1);
      expect(d.tick, 2);
      expect(d.isEmpty, isFalse);
    });

    test(
      'applyTo reconstructs the target exactly; identical snapshots give an empty delta',
      () {
        final a = snap(1, {0: 1, 1: 2});
        final b = snap(2, {0: 5, 2: 7});
        expect(WorldDelta.between(a, b).applyTo(a).entities, b.entities);
        expect(WorldDelta.between(a, a).isEmpty, isTrue);
      },
    );

    test('applyTo refuses the wrong baseline', () {
      final d = WorldDelta.between(snap(1, {0: 1}), snap(2, {0: 2}));
      expect(() => d.applyTo(snap(5, {0: 1})), throwsStateError);
    });

    test('JSON round trip', () {
      final d = WorldDelta.between(snap(1, {0: 1, 1: 1}), snap(2, {0: 2}));
      final back = WorldDelta.fromJson(d.toJson());
      expect(back.removed, [1]);
      expect(back.changed[0]!['position']['x'], 2);
      expect(back.baseTick, 1);
    });

    test(
      'capture isolates nested mutable lists without double-copying outer maps',
      () {
        final w = World(width: 100, height: 100);
        final backing = <String>['alpha', 'beta'];
        w.components.register<List<String>>(
          'items',
          (v) => {'v': backing},
          (j) => (j['v'] as List).cast<String>(),
        );
        final e = w.spawn();
        w.componentsOf<List<String>>().set(e, backing);

        final snap = WorldSnapshot.capture(w);
        expect(snap.entities[e]!['items']['v'], ['alpha', 'beta']);

        // Mutating the live list after capture does not alter the snapshot.
        backing.add('gamma');
        expect(snap.entities[e]!['items']['v'], ['alpha', 'beta']);
      },
    );

    test('WorldSnapshot and WorldDelta binary round-trip', () {
      final w = World(width: 200, height: 200, seed: 7);
      registerCoreComponents(w);
      final e1 = w.spawn();
      final e2 = w.spawn();
      w.componentsOf<Position>().set(e1, Position(12.5, -34.25));
      w.componentsOf<Position>().set(e2, Position(99.0, 42.0));
      w.setTick(5);

      final snap1 = WorldSnapshot.capture(w);
      final decoded1 = WorldSnapshot.fromBytes(snap1.toBytes());
      expect(decoded1.tick, 5);
      expect(decoded1.randomState, snap1.randomState);
      expect(decoded1.entities[e1]!['position']['x'], 12.5);
      expect(decoded1.entities[e1]!['position']['y'], -34.25);
      expect(decoded1.entities[e2]!['position']['x'], 99.0);

      w.componentsOf<Position>().set(e1, Position(100.0, 200.0));
      w.destroy(e2);
      w.setTick(6);
      final snap2 = WorldSnapshot.capture(w);
      final delta = WorldDelta.between(snap1, snap2);
      final deltaDecoded = WorldDelta.fromBytes(delta.toBytes());
      expect(deltaDecoded.baseTick, 5);
      expect(deltaDecoded.tick, 6);
      expect(deltaDecoded.removed, [e2]);
      expect(deltaDecoded.changed[e1]!['position']['x'], 100.0);

      final rebuilt = deltaDecoded.applyTo(decoded1);
      expect(rebuilt.tick, 6);
      expect(rebuilt.entities.containsKey(e2), isFalse);
      expect(rebuilt.entities[e1]!['position']['y'], 200.0);

      // World.saveBytes / loadBytes round-trip.
      final bytes = w.saveBytes();
      final w2 = World(width: 200, height: 200, seed: 7);
      registerCoreComponents(w2);
      w2.loadBytes(bytes);
      expect(w2.tick, 6);
      expect(w2.entities.isAlive(e1), isTrue);
      expect(w2.entities.isAlive(e2), isFalse);
      expect(w2.componentsOf<Position>().get(e1)!.x, 100.0);
      expect(w2.componentsOf<Position>().get(e1)!.y, 200.0);
    });
  });
}
