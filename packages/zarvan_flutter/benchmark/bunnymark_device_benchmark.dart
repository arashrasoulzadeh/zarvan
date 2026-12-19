// ignore_for_file: deprecated_member_use

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart' hide Velocity;
import 'package:zarvan_core/benchmark.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;

const _warmupFrames = 30;
const _measurementDuration = Duration(seconds: 5);
final _spriteRenderScale =
    double.tryParse(
      const String.fromEnvironment(
        'ZARVAN_BENCH_SPRITE_RENDER_SCALE',
        defaultValue: '1.0',
      ),
    ) ??
    1.0;
const _autoSpriteLod = bool.fromEnvironment(
  'ZARVAN_BENCH_AUTO_SPRITE_LOD',
  defaultValue: false,
);
const _spriteLodMaxDimensionPx = int.fromEnvironment(
  'ZARVAN_BENCH_SPRITE_LOD_MAX_DIMENSION_PX',
  defaultValue: 128,
);

double _percentile(List<double> values, double percentile) {
  final sorted = values.toList()..sort();
  if (sorted.length == 1) return sorted.first;
  final index = (sorted.length - 1) * percentile;
  final lower = index.floor();
  final upper = index.ceil();
  if (lower == upper) return sorted[lower];
  return sorted[lower] + (sorted[upper] - sorted[lower]) * (index - lower);
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const _DeviceBenchmarkApp());
}

class _DeviceBenchmarkApp extends StatefulWidget {
  const _DeviceBenchmarkApp();

  @override
  State<_DeviceBenchmarkApp> createState() => _DeviceBenchmarkAppState();
}

class _DeviceBenchmarkAppState extends State<_DeviceBenchmarkApp> {
  String _status = 'Preparing Bunnymark device benchmark…';
  Widget? _scene;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _run());
  }

  Future<ui.Image> _createBunnyImage() async {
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
    return recorder.endRecording().toImage(26, 37);
  }

  Future<BenchmarkCaseResult> _measureCase(int count, ui.Image image) async {
    final rng = math.Random(42);
    final positions = List<Position>.generate(count, (_) => Position());
    final speeds = List<Offset>.generate(
      count,
      (_) => Offset(rng.nextDouble() * 800 - 400, rng.nextDouble() * 800 - 400),
    );
    final tints = List<int>.generate(
      count,
      (_) => HSVColor.fromAHSV(
        1,
        rng.nextDouble() * 360,
        0.8,
        0.8,
      ).toColor().toARGB32(),
    );
    final atlas = AtlasRegistry()
      ..register(
        'bunny',
        SpriteAtlas(image, {'bunny': const Rect.fromLTWH(0, 0, 26, 37)}),
      );
    final world = World(width: 800, height: 600, seed: 42);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    final entities = List<int>.generate(count, (_) => world.spawn());
    final positionStore = world.componentsOf<Position>();
    final spriteStore = world.componentsOf<Sprite>();
    for (var i = 0; i < count; i++) {
      positionStore.set(entities[i], positions[i]);
      spriteStore.set(
        entities[i],
        Sprite('bunny', 'bunny', tintArgb: tints[i]),
      );
    }

    final frameStats = FrameStats()..collectSpriteDiagnostics = true;
    final rasterUs = <double>[];
    final buildUs = <double>[];
    final paintUs = <double>[];
    final simulationUs = <double>[];
    final spriteCandidateSamples = <double>[];
    final visibleSpriteSamples = <double>[];
    final culledSpriteSamples = <double>[];
    final spriteDrawCallSamples = <double>[];
    final spriteCoverageSamples = <double>[];
    var timingFramesSeen = 0;
    var ticks = 0;
    var measurementWatch = Stopwatch();
    var measurementStarted = false;
    var measurementFinished = false;
    var completion = Completer<void>();

    void onTimings(List<ui.FrameTiming> batch) {
      for (final timing in batch) {
        if (timingFramesSeen >= _warmupFrames && !measurementFinished) {
          rasterUs.add(timing.rasterDuration.inMicroseconds.toDouble());
          buildUs.add(timing.buildDuration.inMicroseconds.toDouble());
        }
        timingFramesSeen++;
      }
    }

    WidgetsBinding.instance.addTimingsCallback(onTimings);
    setState(() {
      _status = 'Measuring ${count} sprites on device…';
      _scene = EngineView(
        key: ValueKey('bunnymark-$count'),
        world: world,
        atlasRegistry: atlas,
        camera: Camera(),
        spriteRenderScale: _spriteRenderScale,
        autoSpriteLod: _autoSpriteLod,
        spriteLodMaxDimensionPx: _spriteLodMaxDimensionPx.toDouble(),
        frameStats: frameStats,
        onPostTick: (dt, __) {
          final index = ticks++;
          if (index >= _warmupFrames && !measurementStarted) {
            measurementWatch = Stopwatch()..start();
            measurementStarted = true;
          }
          final isMeasuring =
              measurementStarted &&
              measurementWatch.elapsed < _measurementDuration;
          final watch = Stopwatch()..start();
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
            positionStore.set(entities[i], pos);
          }
          watch.stop();
          if (isMeasuring) {
            paintUs.add(frameStats.paintMs * 1000);
            simulationUs.add(watch.elapsedMicroseconds.toDouble());
            spriteCandidateSamples.add(frameStats.spriteCandidates.toDouble());
            visibleSpriteSamples.add(frameStats.spritesVisible.toDouble());
            culledSpriteSamples.add(frameStats.spritesCulled.toDouble());
            spriteDrawCallSamples.add(frameStats.spriteDrawCalls.toDouble());
            spriteCoverageSamples.add(frameStats.estimatedSpriteCoverageRatio);
          }
          if (measurementStarted &&
              measurementWatch.elapsed >= _measurementDuration &&
              !completion.isCompleted) {
            measurementFinished = true;
            completion.complete();
          }
        },
      );
    });

    await completion.future.timeout(const Duration(seconds: 45));
    // FrameTiming batches arrive asynchronously after the frame is rasterized.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    WidgetsBinding.instance.removeTimingsCallback(onTimings);
    if (mounted) setState(() => _scene = null);
    world.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 80));

    if (rasterUs.length < 60) {
      throw StateError(
        'Only received ${rasterUs.length} FrameTiming samples for $count sprites.',
      );
    }
    final rasterStats = BenchmarkStats.fromSamplesUs(
      rasterUs,
      ticksPerSample: 1,
    );
    final buildStats = BenchmarkStats.fromSamplesUs(buildUs, ticksPerSample: 1);
    final paintStats = BenchmarkStats.fromSamplesUs(paintUs, ticksPerSample: 1);
    final simulationStats = BenchmarkStats.fromSamplesUs(
      simulationUs,
      ticksPerSample: 1,
    );
    return BenchmarkCaseResult(
      id: 'device.render.bunnymark.$count',
      suite: 'rendering_device',
      name: 'Official Godot Bunnymark Sprite2D $count port',
      entityCount: count,
      seed: 42,
      warmupIterations: _warmupFrames,
      measuredIterations: rasterStats.count,
      initMs: 0,
      stats: rasterStats,
      unit: 'ms/raster(gpu)',
      rssBytesAfter: ProcessInfo.currentRss,
      evaluateFrameBudget: true,
      extraMetrics: {
        'gpuRasterMedianMs': rasterStats.medianMs,
        'gpuRasterP95Ms': rasterStats.p95Ms,
        'uiBuildMedianMs': buildStats.medianMs,
        'uiBuildP95Ms': buildStats.p95Ms,
        'cpuPaintMedianMs': paintStats.medianMs,
        'cpuPaintP95Ms': paintStats.p95Ms,
        'simulationMedianMs': simulationStats.medianMs,
        'simulationP95Ms': simulationStats.p95Ms,
        'spriteCandidatesMedian': _percentile(spriteCandidateSamples, 0.5),
        'spriteCandidatesP95': _percentile(spriteCandidateSamples, 0.95),
        'spritesVisibleMedian': _percentile(visibleSpriteSamples, 0.5),
        'spritesVisibleP95': _percentile(visibleSpriteSamples, 0.95),
        'spritesCulledMedian': _percentile(culledSpriteSamples, 0.5),
        'spritesCulledP95': _percentile(culledSpriteSamples, 0.95),
        'spriteDrawCallsMedian': _percentile(spriteDrawCallSamples, 0.5),
        'spriteCoverageRatioMedian': _percentile(spriteCoverageSamples, 0.5),
        'spriteCoverageRatioP95': _percentile(spriteCoverageSamples, 0.95),
        'spriteWidth': 26,
        'spriteHeight': 37,
        'gravityPxPerSecondSquared': 980,
        'horizontalBoundsPx': 400,
        'floorY': 400,
        'spriteRenderScale': _spriteRenderScale,
        'spriteLodMaxDimensionPx': _spriteLodMaxDimensionPx,
      },
    );
  }

  Future<void> _run() async {
    final image = await _createBunnyImage();
    final view = WidgetsBinding.instance.platformDispatcher.views.first;
    final devicePixelRatio = view.devicePixelRatio;
    final results = <BenchmarkCaseResult>[];
    for (final count in const [5000, 10000, 20000]) {
      results.add(await _measureCase(count, image));
    }
    image.dispose();
    final report = BenchmarkReport(
      suite: 'godot_official_bunnymark_device_port',
      mode: 'profile',
      environment: BenchmarkEnvironment(
        platform: Platform.operatingSystem,
        osVersion: Platform.operatingSystemVersion,
        cpuModel: 'See selected Flutter device metadata',
        cpuCores: Platform.numberOfProcessors,
        memoryBytes: 0,
        dartVersion: Platform.version.split(' ').first,
        compilationMode: 'flutter_profile_aot',
        rendererBackend: 'device FrameTiming raster + UI build',
        timestampUtc: DateTime.now().toUtc().toIso8601String(),
        extra: {
          'measurementScope':
              'five seconds of FrameTiming samples after 30 warmup frames',
          'deviceName': String.fromEnvironment('ZARVAN_BENCH_DEVICE_NAME'),
          'physicalWidthPx': view.physicalSize.width,
          'physicalHeightPx': view.physicalSize.height,
          'devicePixelRatio': devicePixelRatio,
          'logicalWidth': view.physicalSize.width / devicePixelRatio,
          'logicalHeight': view.physicalSize.height / devicePixelRatio,
          'spriteRenderScale': _spriteRenderScale,
          'autoSpriteLod': _autoSpriteLod,
          'spriteLodMaxDimensionPx': _spriteLodMaxDimensionPx,
        },
      ),
      results: results,
    );
    final encoded = jsonEncode(report.toJson());
    // Emit short chunks so Android logcat cannot truncate the device report.
    // ignore: avoid_print
    print('<<<ZARVAN_BUNNYMARK_DEVICE_JSON_START>>>');
    for (var i = 0; i < encoded.length; i += 700) {
      // ignore: avoid_print
      print(
        'ZARVAN_BUNNYMARK_CHUNK:${encoded.substring(i, math.min(i + 700, encoded.length))}',
      );
    }
    // ignore: avoid_print
    print('<<<ZARVAN_BUNNYMARK_DEVICE_JSON_END>>>');
    if (mounted)
      setState(() => _status = 'Benchmark finished. You can close this app.');
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      backgroundColor: const Color(0xFF10141C),
      body: SafeArea(
        child: Stack(
          children: [
            if (_scene != null) Positioned.fill(child: _scene!),
            Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _status,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
