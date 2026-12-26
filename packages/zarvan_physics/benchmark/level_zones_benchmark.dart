import 'dart:convert';
import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

// Deterministic steady-state zone workloads. Setup is outside the timed region.
void main(List<String> args) {
  final results = <Map<String, Object?>>[];
  for (final (bodies, zones, spacing, clustered) in [
    (1000, 10, 64.0, false),
    (20000, 200, 64.0, false),
    (4000, 80, 2.0, true),
  ]) {
    for (final teleporter in [false, true]) {
      final world = World(width: 100000, height: 100000, seed: 42);
      registerCoreComponents(world);
      registerPhysicsComponents(world);
      final positions = world.componentsOf<Position>();
      final velocities = world.componentsOf<Velocity>();
      final cols = math.sqrt(bodies).ceil();
      for (var i = 0; i < bodies; i++) {
        final id = world.spawn();
        positions.set(
          id,
          Position((i % cols) * spacing, (i ~/ cols) * spacing),
        );
        velocities.set(id, Velocity(0, 0));
      }
      for (var i = 0; i < zones; i++) {
        final id = world.spawn();
        final x = clustered ? (i % 10) * 2.0 : (i % cols) * spacing + 16;
        final y = clustered ? (i ~/ 10) * 2.0 : (i ~/ cols) * spacing + 16;
        positions.set(id, Position(x, y));
        if (teleporter) {
          world.componentsOf<Teleporter>().set(
            id,
            Teleporter(
              width: 8,
              height: 8,
              targetX: x,
              targetY: y,
              cooldown: 0,
            ),
          );
        } else {
          world.componentsOf<ConveyorZone>().set(
            id,
            ConveyorZone(width: 8, height: 8, speedX: 0, speedY: 0),
          );
        }
      }
      final system = teleporter ? TeleporterSystem() : ConveyorZoneSystem();
      for (var i = 0; i < 5; i++) {
        system.update(world, 1 / 60);
        world.events.flush();
      }
      final samples = <double>[];
      for (var i = 0; i < 15; i++) {
        final sw = Stopwatch()..start();
        system.update(world, 1 / 60);
        sw.stop();
        samples.add(sw.elapsedMicroseconds / 1000);
        world.events.flush();
      }
      samples.sort();
      results.add({
        'system': teleporter ? 'teleporter' : 'conveyor',
        'bodies': bodies,
        'zones': zones,
        'clustered': clustered,
        'medianMs': samples[samples.length ~/ 2],
        'p95Ms': samples[(samples.length * .95).ceil() - 1],
      });
    }
  }
  print(jsonEncode({'version': 1, 'seed': 42, 'results': results}));
}
