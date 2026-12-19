// ignore_for_file: deprecated_member_use

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Velocity;
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';

/// Port of Godot's official Rendering > Bunnymark > Sprite2D workload family.
/// The engine's paint CPU time is captured separately from the game update,
/// matching Godot's published render_cpu metric scope.
Future<ui.Image> _bunnyImage(WidgetTester tester) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final fur = Paint()..color = const Color(0xFFFFFFFF);
  canvas.drawOval(const Rect.fromLTWH(7, 0, 5, 18), fur);
  canvas.drawOval(const Rect.fromLTWH(15, 0, 5, 18), fur);
  canvas.drawCircle(const Offset(13, 22), 9, fur);
  canvas.drawCircle(const Offset(21, 18), 6, fur);
  canvas.drawCircle(
    const Offset(24, 16),
    1,
    Paint()..color = const Color(0xFF202020),
  );
  return (await tester.runAsync(
    () => recorder.endRecording().toImage(26, 37),
  ))!;
}

Future<BenchmarkCaseResult> _measureBunnymark(
  WidgetTester tester,
  int count,
) async {
  const warmupFrames = 30;
  const measuredFrames = 300; // same five seconds at 60 Hz as Godot's harness
  const dt = 1.0 / 60.0;
  final rng = math.Random(42);
  final positions = List<Position>.generate(count, (_) => Position());
  final speeds = List<Offset>.generate(
    count,
    (_) => Offset(rng.nextDouble() * 800 - 400, rng.nextDouble() * 800 - 400),
  );
  final hues = List<int>.generate(count, (_) {
    return HSVColor.fromAHSV(
      1,
      rng.nextDouble() * 360,
      0.8,
      0.8,
    ).toColor().toARGB32();
  });
  final atlasImage = await _bunnyImage(tester);
  final atlas = AtlasRegistry()
    ..register(
      'bunny',
      SpriteAtlas(atlasImage, {'bunny': const Rect.fromLTWH(0, 0, 26, 37)}),
    );
  final world = World(width: 800, height: 600, seed: 42);
  registerCoreComponents(world);
  registerFlutterComponents(world);
  final entities = List<int>.generate(count, (_) => world.spawn());
  final positionStore = world.componentsOf<Position>();
  final spriteStore = world.componentsOf<Sprite>();
  for (var i = 0; i < count; i++) {
    positionStore.set(entities[i], positions[i]);
    spriteStore.set(entities[i], Sprite('bunny', 'bunny', tintArgb: hues[i]));
  }

  final frameStats = FrameStats();
  await tester.pumpWidget(
    MaterialApp(
      home: EngineView(
        world: world,
        atlasRegistry: atlas,
        camera: Camera(),
        frameStats: frameStats,
      ),
    ),
  );

  final paintUs = <double>[];
  final simulationUs = <double>[];
  for (var frame = 0; frame < warmupFrames + measuredFrames; frame++) {
    final updateWatch = Stopwatch()..start();
    for (var i = 0; i < count; i++) {
      var speed = speeds[i];
      final pos = positions[i];
      if (pos.x.abs() > 400) speed = Offset(-speed.dx, speed.dy);
      final floorDelta = pos.y - 400;
      if (floorDelta > 0) {
        pos.y -= 2 * floorDelta;
        speed = Offset(speed.dx, -speed.dy);
      }
      speed = Offset(speed.dx, speed.dy + 980 * dt);
      pos
        ..x += dt * speed.dx
        ..y += dt * speed.dy;
      speeds[i] = speed;
    }
    updateWatch.stop();
    // Component values are mutable; notify the stores after simulation so the
    // frame represents the same updated scene as the official benchmark.
    for (var i = 0; i < count; i++) {
      positionStore.set(entities[i], positions[i]);
    }
      await tester.pump(const Duration(microseconds: 1000000 ~/ 60));
    if (frame >= warmupFrames) {
      paintUs.add(frameStats.paintMs * 1000);
      simulationUs.add(updateWatch.elapsedMicroseconds.toDouble());
    }
  }

  final result = BenchmarkCaseResult(
    id: 'render.bunnymark.sprite2d.$count',
    suite: 'rendering',
    name: 'Official Godot Bunnymark Sprite2D $count port',
    entityCount: count,
    seed: 42,
    warmupIterations: warmupFrames,
    measuredIterations: measuredFrames,
    initMs: 0,
    stats: BenchmarkStats.fromSamplesUs(paintUs, ticksPerSample: 1),
    unit: 'ms/paint(cpu)',
    rssBytesAfter: ProcessInfo.currentRss,
    evaluateFrameBudget: true,
    extraMetrics: {
      'avgSimulationMs':
          simulationUs.reduce((a, b) => a + b) / simulationUs.length / 1000,
      'spriteWidth': 26,
      'spriteHeight': 37,
      'gravityPxPerSecondSquared': 980,
      'horizontalBoundsPx': 400,
      'floorY': 400,
    },
  );
  await tester.pumpWidget(const SizedBox.shrink());
  world.dispose();
  atlasImage.dispose();
  return result;
}

void main() {
  final results = <BenchmarkCaseResult>[];
  for (final count in const [5000, 10000, 20000]) {
    testWidgets('Godot official Bunnymark Sprite2D $count scene port', (
      tester,
    ) async {
      final result = await _measureBunnymark(tester, count);
      results.add(result);
      expect(result.stats.count, 300);
    });
  }

  tearDownAll(() {
    if (results.isEmpty) return;
    final report = BenchmarkReport(
      suite: 'godot_official_bunnymark_port',
      mode: 'five_second_60hz',
      environment: BenchmarkEnvironment(
        platform: Platform.operatingSystem,
        osVersion: Platform.operatingSystemVersion,
        cpuModel: Platform.isMacOS
            ? 'Apple Silicon / macOS'
            : Platform.operatingSystem,
        cpuCores: Platform.numberOfProcessors,
        memoryBytes: 0,
        dartVersion: Platform.version.split(' ').first,
        compilationMode: 'flutter_test_jit',
        rendererBackend: 'flutter_test_canvas_cpu_only',
        timestampUtc: DateTime.now().toUtc().toIso8601String(),
        extra: const {
          'upstream':
              'godotengine/godot-benchmarks benchmarks/rendering/bunnymark.gd',
          'upstream_cases': [
            'Bunnymark Sprite 2d 5000',
            'Bunnymark Sprite 2d 10000',
            'Bunnymark Sprite 2d 20000',
          ],
          'measurement_scope': 'CPU paint only; GPU raster excluded',
          'simulation_scope': 'reported separately as avgSimulationMs',
        },
      ),
      results: results,
    );
    final output = Platform.environment['ZARVAN_BUNNYMARK_JSON_OUT'];
    if (output != null && output.isNotEmpty) {
      final file = File(output)..parent.createSync(recursive: true);
      file.writeAsStringSync('${report.toPrettyJson()}\n');
    }
    // ignore: avoid_print
    print(report.toMarkdown());
  });
}
