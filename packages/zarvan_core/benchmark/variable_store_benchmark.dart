import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';

/// Run with dart run benchmark/variable_store_benchmark.dart.
/// Results are local measurements in microseconds, not release thresholds.
void main() {
  final definitions = [
    for (var i = 0; i < 1000; i++)
      VariableDefinition(
        id: 'v$i',
        name: 'v$i',
        scope: VariableScope.game,
        type: VariableType.integer,
        defaultValue: 0,
      ),
    VariableDefinition(
      id: 'ammo',
      name: 'ammo',
      scope: VariableScope.entity,
      type: VariableType.integer,
      defaultValue: 30,
      entityTemplate: 'enemy',
    ),
  ];
  final store = VariableStore(definitions);
  final addresses = [for (var i = 0; i < 1000; i++) VariableAddress('v$i')];
  for (final address in addresses) {
    store.trigger({address}, () => (store.read(address) as int) > 10, () {});
  }
  var checksum = 0;
  final results = <String, Object>{};

  void measure(String name, void Function() run, {int samples = 20}) {
    for (var i = 0; i < 3; i++) {
      run();
    }
    final times = <int>[];
    final watch = Stopwatch();
    for (var i = 0; i < samples; i++) {
      watch
        ..reset()
        ..start();
      run();
      watch.stop();
      times.add(watch.elapsedMicroseconds);
    }
    times.sort();
    results[name] = {
      'median_us': times[times.length ~/ 2],
      'p95_us': times[((times.length - 1) * 0.95).ceil()],
    };
  }

  measure('10000 reads', () {
    for (var i = 0; i < 10000; i++) {
      checksum += store.read(addresses[i % addresses.length]) as int;
    }
  });
  final baseline = {for (final address in addresses) address: 0};
  measure('10000 map reads baseline', () {
    for (var i = 0; i < 10000; i++) {
      checksum += baseline[addresses[i % addresses.length]]!;
    }
  });
  var value = 0;
  measure('1000 writes with 1000 indexed triggers', () {
    value = 1 - value;
    for (final address in addresses) {
      store.write(address, value);
    }
  });
  measure('1000 changes to one dependency among 1000 triggers', () {
    for (var i = 0; i < 1000; i++) {
      value = 1 - value;
      store.write(addresses.first, value);
    }
  });
  measure('10000 entity binds and releases', () {
    for (var i = 0; i < 10000; i++) {
      store.bindEntity(i, 'enemy');
    }
    for (var i = 0; i < 10000; i++) {
      store.releaseEntity(i);
    }
  }, samples: 10);
  final world = World(width: 10, height: 10);
  world.defineVariables([
    VariableDefinition(
      id: 'coins',
      name: 'Coins',
      scope: VariableScope.game,
      type: VariableType.integer,
      defaultValue: 0,
    ),
    VariableDefinition(
      id: 'opened',
      name: 'Opened',
      scope: VariableScope.scene,
      type: VariableType.boolean,
      defaultValue: false,
    ),
  ]);
  world.installVariableRules([
    VariableRule(
      id: 'door',
      conditions: const [
        VariableCondition(
          VariableReference('coins'),
          VariableComparison.greater,
          0,
        ),
      ],
      actions: const [
        VariableAction(VariableReference('opened'), VariableOperation.toggle),
      ],
    ),
  ], {});
  measure('1000 authored rule activations', () {
    for (var i = 0; i < 1000; i++) {
      world.variables!.write(const VariableAddress('coins'), 1);
      world.variables!.write(const VariableAddress('coins'), 0);
    }
  });
  world.dispose();
  final chain = VariableStore([
    VariableDefinition(
      id: 'n',
      name: 'N',
      scope: VariableScope.scene,
      type: VariableType.integer,
      defaultValue: 0,
    ),
  ]);
  const n = VariableAddress('n');
  chain.listen(n, (change) {
    if ((change.newValue as int) < 100) chain.increment(n, 1);
  });
  measure('100 chained writes', () => chain.write(n, 1));
  final beforeRss = ProcessInfo.currentRss;
  for (var i = 0; i < 10000; i++) {
    store.bindEntity(i, 'enemy');
  }
  final boundRss = ProcessInfo.currentRss;
  for (var i = 0; i < 10000; i++) {
    store.releaseEntity(i);
  }
  results['entity RSS bytes'] = {
    'before': beforeRss,
    'bound': boundRss,
    'released': ProcessInfo.currentRss,
  };
  print(jsonEncode({'results': results, 'checksum': checksum}));
}
