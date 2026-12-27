import 'dart:async';
import 'dart:convert';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_physics/zarvan_physics.dart';

/// Diagnostic-only VM allocation profile. Run with
/// `dart --enable-vm-service=0 benchmark/zone_allocation_profile.dart`.
Future<void> main() async {
  final uri = (await Service.getInfo()).serverUri;
  final isolateId = Service.getIsolateId(Isolate.current);
  if (uri == null || isolateId == null) {
    stderr.writeln('Enable the VM service with --enable-vm-service=0.');
    exitCode = 64;
    return;
  }
  final socket = await WebSocket.connect(
    uri.replace(scheme: 'ws', path: '${uri.path}ws').toString(),
  );
  final messages = StreamIterator<dynamic>(socket);
  var requestId = 0;
  var gcEvents = 0;
  var collecting = false;
  Future<Map<String, dynamic>> rpc(
    String method,
    Map<String, Object?> params,
  ) async {
    final id = ++requestId;
    socket.add(
      jsonEncode({
        'jsonrpc': '2.0',
        'id': id,
        'method': method,
        'params': params,
      }),
    );
    while (await messages.moveNext()) {
      final response =
          jsonDecode(messages.current as String) as Map<String, dynamic>;
      if (response['method'] == 'streamNotify' && collecting) {
        final event = response['params'] as Map;
        if (event['streamId'] == 'GC' &&
            event['event']['isolate']?['id'] == isolateId) {
          gcEvents++;
        }
      }
      if (response['id'] != id) continue;
      if (response['error'] != null) throw StateError('${response['error']}');
      return response['result'] as Map<String, dynamic>;
    }
    throw StateError('VM service connection closed.');
  }

  Future<Map<String, dynamic>> profile({bool reset = false, bool gc = false}) =>
      rpc('getAllocationProfile', {
        'isolateId': isolateId,
        if (reset) 'reset': true,
        if (gc) 'gc': true,
      });

  final results = <Map<String, Object?>>[];
  try {
    await rpc('streamListen', {'streamId': 'GC'});
    for (final clustered in [false, true]) {
      for (final teleport in [false, true]) {
        const bodies = 20000, zones = 200, iterations = 50;
        final world = World(width: 100000, height: 100000, seed: 42);
        registerCoreComponents(world);
        registerPhysicsComponents(world);
        final positions = world.componentsOf<Position>();
        final velocities = world.componentsOf<Velocity>();
        final cols = math.sqrt(bodies).ceil();
        final spacing = clustered ? 2.0 : 64.0;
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
          final x = (i % cols) * spacing + 16;
          final y = (i ~/ cols) * spacing + 16;
          positions.set(id, Position(x, y));
          if (teleport) {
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
        final system = teleport ? TeleporterSystem() : ConveyorZoneSystem();
        for (var i = 0; i < 5; i++) {
          system.update(world, 1 / 60);
          world.events.flush();
        }
        await profile(reset: true, gc: true);
        gcEvents = 0;
        collecting = true;
        final rssBefore = ProcessInfo.currentRss;
        final watch = Stopwatch()..start();
        for (var i = 0; i < iterations; i++) {
          system.update(world, 1 / 60);
          world.events.flush();
        }
        watch.stop();
        final rssAfter = ProcessInfo.currentRss;
        final data = await profile();
        collecting = false;
        final classes = <Map<String, Object?>>[];
        for (final raw in data['members'] as List) {
          final member = raw as Map;
          final size = member['accumulatedSize'] as int? ?? 0;
          if (size == 0) continue;
          classes.add({
            'class': (member['class'] as Map)['name'],
            'allocatedBytes': size,
            'instances': member['instancesAccumulated'],
          });
        }
        classes.sort(
          (a, b) => (b['allocatedBytes'] as int).compareTo(
            a['allocatedBytes'] as int,
          ),
        );
        results.add({
          'system': teleport ? 'teleporter' : 'conveyor',
          'clustered': clustered,
          'iterations': iterations,
          'elapsedMs': watch.elapsedMicroseconds / 1000,
          'rssBefore': rssBefore,
          'rssAfter': rssAfter,
          'gcEventsIncludingProfileRead': gcEvents,
          'topAllocations': classes.take(10).toList(),
        });
        world.dispose();
      }
    }
    print(
      jsonEncode({'version': 1, 'mode': 'jit_vm_service', 'results': results}),
    );
  } finally {
    await socket.close();
  }
}
