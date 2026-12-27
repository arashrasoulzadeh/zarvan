import 'dart:convert';
import 'dart:io';

import 'package:zarvan_core/zarvan_core.dart';

/// Measures JSON observation cost independently of simulation and transport.
void main() {
  final results = <Map<String, Object>>[];
  for (final count in [2000, 10000]) {
    for (final percent in [5, 100]) {
      for (final interval in [1, 10, 60]) {
        for (final mode in [
          'full',
          'automatic',
          'dirty',
          'adaptive',
          'projection',
        ]) {
          final world = World(width: 4000, height: 4000, seed: 42);
          registerCoreComponents(world);
          final ids = [
            for (var i = 0; i < count; i++)
              world.spawnWith([Position(i.toDouble(), 0)]),
          ];
          final dirty = [
            for (var i = 0; i < count; i += 100 ~/ percent) ids[i],
          ];
          final positions = world.componentsOf<Position>();
          final exporter = WorldDeltaExporter();
          exporter.export(world, compareValues: mode != 'dirty');
          final adaptive = AdaptiveWorldExporter();
          if (mode == 'adaptive') adaptive.export(world, dirtyEntities: dirty);
          final region = ObservationRegion(0, 0, count / 20 - 1, 0);
          var bytes = 0;
          String observe() => jsonEncode(switch (mode) {
            'full' => world.toJson(),
            'automatic' => exporter.export(world),
            'adaptive' => adaptive.export(world, dirtyEntities: dirty),
            'projection' => WorldObservation.snapshot(
              world,
              components: {'position'},
              region: region,
            ),
            _ => exporter.export(
              world,
              dirtyEntities: dirty,
              compareValues: false,
            ),
          });
          for (var i = 0; i < 3; i++) {
            for (final id in dirty) {
              positions.get(id)!.x++;
            }
            bytes = observe().length;
          }
          final samples = <int>[];
          final watch = Stopwatch();
          for (var tick = 0; tick < interval * 30; tick++) {
            for (final id in dirty) {
              positions.get(id)!.x++;
            }
            if (tick % interval != 0) continue;
            watch
              ..reset()
              ..start();
            bytes = observe().length;
            watch.stop();
            samples.add(watch.elapsedMicroseconds);
          }
          samples.sort();
          int percentile(double p) =>
              samples[((samples.length - 1) * p).ceil()];
          results.add({
            'entities': count,
            'dirtyPercent': percent,
            'intervalTicks': interval,
            'mode': mode,
            'observations': samples.length,
            'medianUs': percentile(.5),
            'p95Us': percentile(.95),
            'p99Us': percentile(.99),
            'jsonBytes': bytes,
            'processRssBytes': ProcessInfo.currentRss,
          });
          world.dispose();
        }
      }
    }
  }
  print(jsonEncode({'version': 1, 'seed': 42, 'results': results}));
}
