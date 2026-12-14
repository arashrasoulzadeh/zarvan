import 'dart:ui' show FrameTiming;

import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_rendering/zarvan_rendering.dart';

void main() {
  test('FrameStats.toJson exports structured frame metrics', () {
    final stats = FrameStats()
      ..frameMs = 16.5
      ..stepMs = 2.1
      ..paintMs = 4.3
      ..lightingMs = 1.2
      ..entities = 120
      ..sprites = 80
      ..particles = 40
      ..followedSpeed = 120.5;

    final json = stats.toJson();
    expect(json['frameMs'], 16.5);
    expect(json['stepMs'], 2.1);
    expect(json['paintMs'], 4.3);
    expect(json['lightingMs'], 1.2);
    expect(json['entities'], 120);
    expect(json['sprites'], 80);
    expect(json['particles'], 40);
    expect(json['followedSpeed'], 120.5);
  });

  test('FrameTimingMonitor.toJson reports empty and populated percentiles', () {
    final monitor = FrameTimingMonitor();
    final emptyJson = monitor.toJson();
    expect(emptyJson['frames'], 0);
    expect((emptyJson['build'] as Map)['mean'], 0);
    expect((emptyJson['raster'] as Map)['p99'], 0);

    monitor.record([
      FrameTiming(
        vsyncStart: 0,
        buildStart: 0,
        buildFinish: 2000,
        rasterStart: 2000,
        rasterFinish: 6000,
        rasterFinishWallTime: 6000,
      ),
      FrameTiming(
        vsyncStart: 16000,
        buildStart: 16000,
        buildFinish: 20000,
        rasterStart: 20000,
        rasterFinish: 40000,
        rasterFinishWallTime: 40000,
      ),
    ]);

    final populated = monitor.toJson();
    expect(populated['frames'], 2);
    expect(populated['jankFrames'], 1);
    expect(populated['worstRasterMs'], 20.0);
    expect((populated['build'] as Map)['max'], 4.0);
    expect((populated['raster'] as Map)['max'], 20.0);
  });
}
