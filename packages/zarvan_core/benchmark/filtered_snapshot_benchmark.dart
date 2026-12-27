import 'dart:convert';

import 'package:zarvan_core/zarvan_core.dart';

/// Compares the previous live-entity scan with sparse ID selection.
void main() {
  final results = <Map<String, Object>>[];
  for (final count in [10000, 100000]) {
    final world = World(width: count.toDouble(), height: 100);
    registerCoreComponents(world);
    final ids = [
      for (var i = 0; i < count; i++)
        world.spawnWith([Position(i.toDouble(), 0)]),
    ];
    final registrations = world.components
        .activeRegistrations()
        .where((r) => r.name == 'position')
        .toList();
    for (final size in [1, 10, 100]) {
      final selected = {
        for (var i = 0; i < size; i++) ids[i * (count ~/ size)],
      };
      Map<String, dynamic> scan() => {
        'tick': world.tick,
        'width': world.width,
        'height': world.height,
        'partial': true,
        'entities': [
          for (final id in world.entities.all)
            if (selected.contains(id))
              {
                'id': id,
                'components': world.components.serializeEntityWith(
                  id,
                  registrations,
                ),
              },
        ],
      };
      Map<String, dynamic> indexed() => WorldObservation.snapshot(
        world,
        entities: selected,
        components: {'position'},
      );
      if (jsonEncode(scan()) != jsonEncode(indexed())) {
        throw StateError('Snapshot mismatch');
      }
      final timings = [<double>[], <double>[]];
      final functions = [scan, indexed];
      for (var sample = -3; sample < 20; sample++) {
        for (final mode in (sample.isEven ? [0, 1] : [1, 0])) {
          final watch = Stopwatch()..start();
          for (var i = 0; i < 20; i++) {
            final snapshot = functions[mode]();
            if ((snapshot['entities'] as List).length != size) {
              throw StateError('Unexpected selection size');
            }
          }
          watch.stop();
          if (sample >= 0) timings[mode].add(watch.elapsedMicroseconds / 20);
        }
      }
      double percentile(List<double> values, double p) {
        values.sort();
        return values[((values.length - 1) * p).ceil()];
      }

      results.add({
        'entities': count,
        'selected': size,
        'scanMedianUs': percentile(timings[0], .5),
        'indexedMedianUs': percentile(timings[1], .5),
        'scanP95Us': percentile(timings[0], .95),
        'indexedP95Us': percentile(timings[1], .95),
      });
    }
    world.dispose();
  }
  print(jsonEncode({'results': results}));
}
