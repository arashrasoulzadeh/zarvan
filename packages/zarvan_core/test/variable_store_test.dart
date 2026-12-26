import 'dart:convert';

import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

VariableDefinition definition(
  String id,
  VariableScope scope,
  VariableType type,
  Object value, {
  String? template,
  num? min,
  num? max,
  Set<String>? writers,
}) => VariableDefinition(
  id: id,
  name: id,
  scope: scope,
  type: type,
  defaultValue: value,
  entityTemplate: template,
  min: min,
  max: max,
  writers: writers,
);

void main() {
  const coins = VariableAddress('coins');
  const wave = VariableAddress('wave');
  const ammo = VariableAddress('ammo', entity: 5);
  late VariableStore store;

  setUp(() {
    store = VariableStore([
      definition('coins', VariableScope.game, VariableType.integer, 0, min: 0),
      definition('wave', VariableScope.scene, VariableType.integer, 0),
      definition(
        'ammo',
        VariableScope.entity,
        VariableType.integer,
        30,
        template: 'enemy',
      ),
      definition(
        'alert',
        VariableScope.entity,
        VariableType.boolean,
        false,
        template: 'enemy',
      ),
    ]);
  });

  test(
    'definitions round trip and reject invalid defaults or duplicate IDs',
    () {
      final d = definition(
        'speed',
        VariableScope.game,
        VariableType.decimal,
        2,
      );
      final restored = VariableDefinition.fromJson(
        jsonDecode(jsonEncode(d)) as Map<String, dynamic>,
      );
      expect(
        VariableStore([restored]).read(const VariableAddress('speed')),
        2.0,
      );
      expect(() => VariableStore([d, restored]), throwsA(isA<VariableError>()));
      expect(
        () => definition(
          'bad',
          VariableScope.game,
          VariableType.integer,
          1,
          min: 2,
        ),
        throwsA(isA<VariableError>()),
      );
    },
  );

  test(
    'entity values are independent and scene cleanup preserves game state',
    () {
      store.bindEntity(5, 'enemy', overrides: {'ammo': 12});
      store.bindEntity(6, 'enemy');
      store.increment(ammo, -2);
      store.write(coins, 10);
      store.write(wave, 4);
      expect(store.read(ammo), 10);
      expect(store.read(const VariableAddress('ammo', entity: 6)), 30);
      store.releaseEntity(5);
      expect(store.has(ammo), isFalse);
      store.bindEntity(5, 'enemy');
      expect(store.read(ammo), 30);
      store.clearScene();
      expect(store.has(ammo), isFalse);
      expect(store.read(wave), 0);
      expect(store.read(coins), 10);
    },
  );

  test(
    'before hooks transform values and failed batches leave state unchanged',
    () {
      final events = <Object>[];
      store.addBeforeHook('coins', (c) => (c.newValue as int) * 2);
      store.listen(coins, (c) => events.add(c.newValue));
      expect(
        () => store.writeBatch([
          const VariableWrite(coins, 3),
          const VariableWrite(wave, 'bad'),
        ]),
        throwsA(isA<VariableError>()),
      );
      expect(store.read(coins), 0);
      expect(events, isEmpty);
      store.write(coins, 3);
      expect(store.read(coins), 6);
      expect(events, [6]);
      expect(() => store.write(coins, -1), throwsA(isA<VariableError>()));
      expect(store.read(coins), 6);
    },
  );

  test('batch listeners see the entire committed state', () {
    final seen = <Object>[];
    store.listen(coins, (_) => seen.add(store.read(wave)));
    store.writeBatch([
      const VariableWrite(coins, 2),
      const VariableWrite(wave, 7),
    ]);
    expect(seen, [7]);
    expect(
      () => store.writeBatch([
        const VariableWrite(coins, 3),
        const VariableWrite(coins, 4),
      ]),
      throwsA(isA<VariableError>()),
    );
    expect(store.read(coins), 2);
  });

  test(
    'triggers fire on rising edges and queued increments use current values',
    () {
      var fired = 0;
      final sub = store.trigger(
        {coins},
        () => (store.read(coins) as int) >= 5,
        () {
          fired++;
          store.increment(wave, 1);
          store.increment(wave, 1);
        },
      );
      store.write(coins, 5);
      expect(fired, 1);
      expect(store.read(wave), 2);
      store.write(coins, 6);
      store.write(coins, 0);
      store.write(coins, 5);
      expect(fired, 2);
      sub.cancel();
      store.write(coins, 0);
      store.write(coins, 5);
      expect(fired, 2);
    },
  );

  test('subscriptions are removed when an entity is released', () {
    store.bindEntity(5, 'enemy');
    var calls = 0;
    store.listen(ammo, (_) => calls++);
    store.releaseEntity(5);
    store.bindEntity(5, 'enemy');
    store.write(ammo, 1);
    expect(calls, 0);
  });

  test('permissions and cycle limits are enforced', () {
    final restricted = VariableStore([
      definition(
        'coins',
        VariableScope.game,
        VariableType.integer,
        0,
        writers: {'pickup'},
      ),
    ], maxChainedBatches: 4);
    expect(() => restricted.write(coins, 1), throwsA(isA<VariableError>()));
    restricted.listen(
      coins,
      (_) => restricted.increment(coins, 1, source: 'pickup'),
    );
    expect(
      () => restricted.write(coins, 1, source: 'pickup'),
      throwsA(isA<VariableError>().having((e) => e.code, 'code', 'cycle')),
    );
    expect(restricted.read(coins), 4);
  });

  test('world snapshots restore bindings with remapped entity IDs', () {
    final world = World(width: 10, height: 10, variables: store);
    final id = world.spawn();
    store.bindEntity(id, 'enemy');
    store.write(VariableAddress('ammo', entity: id), 9);
    store.write(coins, 12);
    final saved =
        jsonDecode(jsonEncode(world.toJson())) as Map<String, dynamic>;
    final restored = VariableStore(store.definitions);
    final next = World(width: 10, height: 10, variables: restored);
    next.spawn();
    Level.loadInto(next, saved);
    expect(restored.read(coins), 12);
    expect(restored.read(const VariableAddress('ammo', entity: 1)), 9);
    next.destroy(1);
    expect(restored.has(const VariableAddress('ammo', entity: 1)), isFalse);
    next.dispose();
    expect(restored.read(coins), 12);
    world.dispose();
  });

  test('restore validates the whole input before changing values', () {
    expect(
      () => store.restore([
        {'id': 'coins', 'value': 9},
        {'id': 'wave', 'value': false},
      ]),
      throwsA(isA<VariableError>()),
    );
    expect(store.read(coins), 0);
  });
}
