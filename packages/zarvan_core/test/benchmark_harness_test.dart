import 'dart:convert';

import 'package:test/test.dart';
import 'package:zarvan_core/benchmark.dart';

void main() {
  test('FrameBudget evaluates standard FPS targets', () {
    expect(FrameBudget.highestPassingFps(5.0), 144);
    expect(FrameBudget.highestPassingFps(8.0), 120);
    expect(FrameBudget.highestPassingFps(10.0), 90);
    expect(FrameBudget.highestPassingFps(16.0), 60);
    expect(FrameBudget.highestPassingFps(30.0), 30);
    expect(FrameBudget.highestPassingFps(40.0), 0);

    final compliance = FrameBudget.compliance(10.0);
    expect(compliance['30fps'], isTrue);
    expect(compliance['60fps'], isTrue);
    expect(compliance['90fps'], isTrue);
    expect(compliance['120fps'], isFalse);
    expect(compliance['144fps'], isFalse);
  });

  test('BenchmarkStats computes percentiles, stdDev, throughput, and JSON', () {
    expect(() => BenchmarkStats.fromSamplesUs([]), throwsArgumentError);

    final single = BenchmarkStats.fromSamplesUs([500.0]);
    expect(single.medianUs, 500.0);
    expect(single.stdDevUs, 0.0);

    final stats = BenchmarkStats.fromSamplesUs(
      [1000, 2000, 3000, 4000, 5000],
      opsPerSample: 10,
      ticksPerSample: 1,
    );
    expect(stats.count, 5);
    expect(stats.meanMs, closeTo(3.0, 1e-6));
    expect(stats.medianMs, closeTo(3.0, 1e-6));
    expect(stats.minMs, closeTo(1.0, 1e-6));
    expect(stats.maxMs, closeTo(5.0, 1e-6));
    expect(stats.p95Ms, greaterThanOrEqualTo(4.5));
    expect(stats.p99Ms, greaterThanOrEqualTo(4.9));
    expect(stats.stdDevMs, greaterThan(1.5));
    expect(stats.opsPerSecond, closeTo(10 * 1e6 / 3000, 1e-3));
    expect(stats.ticksPerSecond, closeTo(1e6 / 3000, 1e-3));

    final roundTrip = BenchmarkStats.fromJson(stats.toJson());
    expect(roundTrip.count, stats.count);
    expect(roundTrip.meanUs, closeTo(stats.meanUs, 1e-3));
    expect(roundTrip.ticksPerSecond, closeTo(stats.ticksPerSecond!, 1e-2));
  });

  test('BenchmarkReport exports JSON, CSV, and Markdown and round-trips', () {
    const env = BenchmarkEnvironment(
      platform: 'macos',
      osVersion: '27.2.1',
      cpuModel: 'Apple M1 Pro',
      cpuCores: 8,
      memoryBytes: 17179869184,
      dartVersion: '3.14.2',
      flutterVersion: '3.50.2',
      compilationMode: 'jit',
      rendererBackend: 'headless',
      gitCommit: 'abc1234',
      timestampUtc: '2026-12-14T00:00:00Z',
      extra: {'note': 'test'},
    );

    final result = runBenchmarkCase(
      id: 'sample.case',
      suite: 'ecs',
      name: 'Sample, "quoted" case',
      entityCount: 100,
      warmupIterations: 2,
      measuredIterations: 5,
      ticksPerSample: 1,
      evaluateFrameBudget: true,
      setup: () {},
      body: () {
        var acc = 0;
        for (var i = 0; i < 100; i++) {
          acc += i;
        }
        if (acc < 0) throw StateError('unreachable');
      },
      teardown: () {},
      rssBytesProvider: () => 4096,
      extraMetricsProvider: () => {'pairs': 12},
    );

    final report = BenchmarkReport(
      suite: 'ecs',
      mode: 'smoke',
      environment: env,
      results: [result],
    );

    final parsed = BenchmarkReport.fromJson(
      jsonDecode(report.toPrettyJson()) as Map<String, dynamic>,
    );
    expect(parsed.suite, 'ecs');
    expect(parsed.environment.cpuModel, 'Apple M1 Pro');
    expect(parsed.results.single.id, 'sample.case');
    expect(parsed.results.single.extraMetrics['pairs'], 12);
    expect(parsed.results.single.rssBytesDelta, 0);

    final csv = report.toCsv();
    expect(csv, contains('"Sample, ""quoted"" case"'));
    expect(csv, contains('sample.case'));

    final md = report.toMarkdown();
    expect(md, contains('# ZARVAN Benchmark Report: ecs (smoke)'));
    expect(md, contains('Apple M1 Pro'));
  });

  test('runAsyncBenchmarkCase measures async work cleanly', () async {
    var count = 0;
    final res = await runAsyncBenchmarkCase(
      id: 'async.case',
      suite: 'concurrency',
      name: 'Async case',
      warmupIterations: 1,
      measuredIterations: 3,
      setup: () async {},
      body: () async {
        count++;
      },
      teardown: () async {},
      rssBytesProvider: () => 1024,
      extraMetricsProvider: () => {'runs': count},
    );
    expect(count, 4);
    expect(res.stats.count, 3);
    expect(res.extraMetrics['runs'], 4);
  });

  test('BenchmarkComparator detects regressions, improvements, added, missing', () {
    const env = BenchmarkEnvironment(
      platform: 'linux',
      osVersion: '6.8',
      cpuModel: 'TestCPU',
      cpuCores: 4,
      memoryBytes: 8589934592,
      dartVersion: '3.14.2',
      compilationMode: 'jit',
      rendererBackend: 'headless',
      timestampUtc: '2026-12-14T00:00:00Z',
    );
    BenchmarkCaseResult make(String id, double medUs) => BenchmarkCaseResult(
      id: id,
      suite: 'ecs',
      name: id,
      seed: 1,
      warmupIterations: 1,
      measuredIterations: 3,
      initMs: 0.1,
      stats: BenchmarkStats.fromSamplesUs([medUs, medUs, medUs]),
    );

    final baseline = BenchmarkReport(
      suite: 'ecs',
      mode: 'smoke',
      environment: env,
      results: [make('a', 1000), make('b', 1000), make('c', 1000), make('old', 500)],
    );
    final current = BenchmarkReport(
      suite: 'ecs',
      mode: 'smoke',
      environment: env,
      results: [make('a', 1050), make('b', 1300), make('c', 700), make('new', 500)],
    );

    final cmp = BenchmarkComparator.compare(
      baseline: baseline,
      current: current,
      regressionThresholdPct: 15.0,
      noiseFloorUs: 50.0,
    );
    expect(cmp.hasRegressions, isTrue);
    expect(cmp.regressions.single.id, 'b');
    expect(
      cmp.deltas.firstWhere((d) => d.id == 'a').status,
      RegressionStatus.ok,
    );
    expect(
      cmp.deltas.firstWhere((d) => d.id == 'c').status,
      RegressionStatus.improved,
    );
    expect(
      cmp.deltas.firstWhere((d) => d.id == 'new').status,
      RegressionStatus.added,
    );
    expect(
      cmp.deltas.firstWhere((d) => d.id == 'old').status,
      RegressionStatus.missing,
    );
    expect(cmp.toMarkdown(), contains('Baseline Comparison'));
  });
}
