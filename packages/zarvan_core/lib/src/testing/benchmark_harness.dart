import 'dart:convert';
import 'dart:math' as math;

/// Standard frame-time budgets (milliseconds) for real-time 2D games.
class FrameBudget {
  static const double fps30Ms = 1000.0 / 30.0;
  static const double fps60Ms = 1000.0 / 60.0;
  static const double fps90Ms = 1000.0 / 90.0;
  static const double fps120Ms = 1000.0 / 120.0;
  static const double fps144Ms = 1000.0 / 144.0;

  /// Ordered map of frame-rate labels to their millisecond budgets.
  static const Map<String, double> targetsMs = {
    '30fps': fps30Ms,
    '60fps': fps60Ms,
    '90fps': fps90Ms,
    '120fps': fps120Ms,
    '144fps': fps144Ms,
  };

  /// Evaluates whether [durationMs] fits within each target frame budget.
  static Map<String, bool> compliance(double durationMs) => {
    for (final entry in targetsMs.entries) entry.key: durationMs <= entry.value,
  };

  /// Highest standard frame-rate target met by [durationMs], or `0` if even
  /// 30 FPS (33.33 ms) is exceeded.
  static int highestPassingFps(double durationMs) {
    if (durationMs <= fps144Ms) return 144;
    if (durationMs <= fps120Ms) return 120;
    if (durationMs <= fps90Ms) return 90;
    if (durationMs <= fps60Ms) return 60;
    if (durationMs <= fps30Ms) return 30;
    return 0;
  }
}

/// Summary statistics over a series of microsecond duration samples.
class BenchmarkStats {
  /// Number of measured iterations.
  final int count;

  /// Arithmetic mean duration in microseconds.
  final double meanUs;

  /// Median (50th percentile) duration in microseconds.
  final double medianUs;

  /// Fastest observed iteration in microseconds.
  final double minUs;

  /// Slowest observed iteration in microseconds.
  final double maxUs;

  /// 95th percentile duration in microseconds.
  final double p95Us;

  /// 99th percentile duration in microseconds.
  final double p99Us;

  /// Sample standard deviation in microseconds.
  final double stdDevUs;

  /// Throughput in operations per second derived from [meanUs].
  final double opsPerSecond;

  /// Simulation ticks per second when [ticksPerSample] > 0; otherwise `null`.
  final double? ticksPerSecond;

  const BenchmarkStats({
    required this.count,
    required this.meanUs,
    required this.medianUs,
    required this.minUs,
    required this.maxUs,
    required this.p95Us,
    required this.p99Us,
    required this.stdDevUs,
    required this.opsPerSecond,
    this.ticksPerSecond,
  });

  /// Computes statistics from raw microsecond samples.
  factory BenchmarkStats.fromSamplesUs(
    List<double> samplesUs, {
    int opsPerSample = 1,
    int ticksPerSample = 0,
  }) {
    if (samplesUs.isEmpty) {
      throw ArgumentError.value(samplesUs, 'samplesUs', 'must not be empty');
    }
    final sorted = List<double>.of(samplesUs)..sort();
    final n = sorted.length;
    double sum = 0;
    for (final v in sorted) {
      sum += v;
    }
    final mean = sum / n;
    double varianceSum = 0;
    for (final v in sorted) {
      final d = v - mean;
      varianceSum += d * d;
    }
    final stdDev = n > 1 ? math.sqrt(varianceSum / (n - 1)) : 0.0;

    double percentile(double p) {
      if (n == 1) return sorted[0];
      final pos = (n - 1) * p;
      final lo = pos.floor();
      final hi = pos.ceil();
      if (lo == hi) return sorted[lo];
      final frac = pos - lo;
      return sorted[lo] + (sorted[hi] - sorted[lo]) * frac;
    }

    final opsSec = mean > 0 ? (opsPerSample * 1e6) / mean : double.infinity;
    final ticksSec = ticksPerSample > 0
        ? (mean > 0 ? (ticksPerSample * 1e6) / mean : double.infinity)
        : null;

    return BenchmarkStats(
      count: n,
      meanUs: mean,
      medianUs: percentile(0.5),
      minUs: sorted.first,
      maxUs: sorted.last,
      p95Us: percentile(0.95),
      p99Us: percentile(0.99),
      stdDevUs: stdDev,
      opsPerSecond: opsSec.isFinite ? opsSec : 0,
      ticksPerSecond: ticksSec != null && ticksSec.isFinite ? ticksSec : null,
    );
  }

  double get meanMs => meanUs / 1000.0;
  double get medianMs => medianUs / 1000.0;
  double get minMs => minUs / 1000.0;
  double get maxMs => maxUs / 1000.0;
  double get p95Ms => p95Us / 1000.0;
  double get p99Ms => p99Us / 1000.0;
  double get stdDevMs => stdDevUs / 1000.0;

  Map<String, dynamic> toJson() => {
    'count': count,
    'meanUs': _round(meanUs),
    'medianUs': _round(medianUs),
    'minUs': _round(minUs),
    'maxUs': _round(maxUs),
    'p95Us': _round(p95Us),
    'p99Us': _round(p99Us),
    'stdDevUs': _round(stdDevUs),
    'meanMs': _round(meanMs),
    'medianMs': _round(medianMs),
    'p95Ms': _round(p95Ms),
    'p99Ms': _round(p99Ms),
    'opsPerSecond': _round(opsPerSecond),
    if (ticksPerSecond != null) 'ticksPerSecond': _round(ticksPerSecond!),
  };

  factory BenchmarkStats.fromJson(Map<String, dynamic> json) => BenchmarkStats(
    count: (json['count'] as num).toInt(),
    meanUs: (json['meanUs'] as num).toDouble(),
    medianUs: (json['medianUs'] as num).toDouble(),
    minUs: (json['minUs'] as num).toDouble(),
    maxUs: (json['maxUs'] as num).toDouble(),
    p95Us: (json['p95Us'] as num).toDouble(),
    p99Us: (json['p99Us'] as num).toDouble(),
    stdDevUs: (json['stdDevUs'] as num).toDouble(),
    opsPerSecond: (json['opsPerSecond'] as num).toDouble(),
    ticksPerSecond: (json['ticksPerSecond'] as num?)?.toDouble(),
  );
}

/// Hardware, OS, SDK, and compilation metadata recorded with every run so
/// baseline comparisons never mix incompatible environments.
class BenchmarkEnvironment {
  final String platform;
  final String osVersion;
  final String cpuModel;
  final int cpuCores;
  final int memoryBytes;
  final String dartVersion;
  final String? flutterVersion;
  final String compilationMode;
  final String rendererBackend;
  final String? gitCommit;
  final String timestampUtc;
  final Map<String, Object?> extra;

  const BenchmarkEnvironment({
    required this.platform,
    required this.osVersion,
    required this.cpuModel,
    required this.cpuCores,
    required this.memoryBytes,
    required this.dartVersion,
    this.flutterVersion,
    required this.compilationMode,
    required this.rendererBackend,
    this.gitCommit,
    required this.timestampUtc,
    this.extra = const {},
  });

  Map<String, dynamic> toJson() => {
    'platform': platform,
    'osVersion': osVersion,
    'cpuModel': cpuModel,
    'cpuCores': cpuCores,
    'memoryBytes': memoryBytes,
    'dartVersion': dartVersion,
    if (flutterVersion != null) 'flutterVersion': flutterVersion,
    'compilationMode': compilationMode,
    'rendererBackend': rendererBackend,
    if (gitCommit != null) 'gitCommit': gitCommit,
    'timestampUtc': timestampUtc,
    if (extra.isNotEmpty) 'extra': extra,
  };

  factory BenchmarkEnvironment.fromJson(Map<String, dynamic> json) =>
      BenchmarkEnvironment(
        platform: json['platform'] as String,
        osVersion: json['osVersion'] as String,
        cpuModel: json['cpuModel'] as String,
        cpuCores: (json['cpuCores'] as num).toInt(),
        memoryBytes: (json['memoryBytes'] as num).toInt(),
        dartVersion: json['dartVersion'] as String,
        flutterVersion: json['flutterVersion'] as String?,
        compilationMode: json['compilationMode'] as String,
        rendererBackend: json['rendererBackend'] as String,
        gitCommit: json['gitCommit'] as String?,
        timestampUtc: json['timestampUtc'] as String,
        extra: (json['extra'] as Map<String, dynamic>?) ?? const {},
      );
}

/// Measurement record for a single benchmark scenario.
class BenchmarkCaseResult {
  /// Stable machine identifier (e.g. `ecs.query2.n10000`).
  final String id;

  /// Suite grouping (e.g. `ecs`, `physics`, `rendering`, `gameplay`).
  final String suite;

  /// Human-readable scenario name.
  final String name;

  /// Workload entity count, if applicable.
  final int? entityCount;

  /// Fixed deterministic seed used to build the workload.
  final int seed;

  /// Warm-up iterations discarded before timing.
  final int warmupIterations;

  /// Measured iterations included in [stats].
  final int measuredIterations;

  /// Initialization time in milliseconds, kept separate from steady-state.
  final double initMs;

  /// Steady-state timing statistics.
  final BenchmarkStats stats;

  /// Display unit for primary metric (e.g. `ms/tick`, `ms/op`, `ms/frame`).
  final String unit;

  /// Change in resident memory (bytes) during the benchmark, when available.
  final int? rssBytesDelta;

  /// Resident memory (bytes) immediately after measurement, when available.
  final int? rssBytesAfter;

  /// Whether this scenario represents a per-tick/per-frame budget workload.
  final bool evaluateFrameBudget;

  /// Optional extra numeric measurements (e.g. collision pairs, bytes/entity).
  final Map<String, num> extraMetrics;

  const BenchmarkCaseResult({
    required this.id,
    required this.suite,
    required this.name,
    this.entityCount,
    required this.seed,
    required this.warmupIterations,
    required this.measuredIterations,
    required this.initMs,
    required this.stats,
    this.unit = 'ms/op',
    this.rssBytesDelta,
    this.rssBytesAfter,
    this.evaluateFrameBudget = false,
    this.extraMetrics = const {},
  });

  /// Frame-budget compliance evaluated against P95 ms when
  /// [evaluateFrameBudget] is true.
  Map<String, bool>? get frameBudgetCompliance =>
      evaluateFrameBudget ? FrameBudget.compliance(stats.p95Ms) : null;

  /// Highest standard FPS target met at P95, or `null` if not a frame/tick
  /// benchmark.
  int? get highestPassingFps =>
      evaluateFrameBudget ? FrameBudget.highestPassingFps(stats.p95Ms) : null;

  Map<String, dynamic> toJson() => {
    'id': id,
    'suite': suite,
    'name': name,
    if (entityCount != null) 'entityCount': entityCount,
    'seed': seed,
    'warmupIterations': warmupIterations,
    'measuredIterations': measuredIterations,
    'initMs': _round(initMs),
    'unit': unit,
    'stats': stats.toJson(),
    if (rssBytesDelta != null) 'rssBytesDelta': rssBytesDelta,
    if (rssBytesAfter != null) 'rssBytesAfter': rssBytesAfter,
    'evaluateFrameBudget': evaluateFrameBudget,
    if (frameBudgetCompliance != null)
      'frameBudgetCompliance': frameBudgetCompliance,
    if (highestPassingFps != null) 'highestPassingFps': highestPassingFps,
    if (extraMetrics.isNotEmpty) 'extraMetrics': extraMetrics,
  };

  factory BenchmarkCaseResult.fromJson(Map<String, dynamic> json) =>
      BenchmarkCaseResult(
        id: json['id'] as String,
        suite: json['suite'] as String,
        name: json['name'] as String,
        entityCount: (json['entityCount'] as num?)?.toInt(),
        seed: (json['seed'] as num).toInt(),
        warmupIterations: (json['warmupIterations'] as num).toInt(),
        measuredIterations: (json['measuredIterations'] as num).toInt(),
        initMs: (json['initMs'] as num).toDouble(),
        unit: (json['unit'] as String?) ?? 'ms/op',
        stats: BenchmarkStats.fromJson(json['stats'] as Map<String, dynamic>),
        rssBytesDelta: (json['rssBytesDelta'] as num?)?.toInt(),
        rssBytesAfter: (json['rssBytesAfter'] as num?)?.toInt(),
        evaluateFrameBudget: (json['evaluateFrameBudget'] as bool?) ?? false,
        extraMetrics: {
          for (final e
              in ((json['extraMetrics'] as Map<String, dynamic>?) ?? const {})
                  .entries)
            e.key: e.value as num,
        },
      );
}

/// Complete machine-readable report for a benchmark suite execution.
class BenchmarkReport {
  static const int currentSchemaVersion = 1;

  final int schemaVersion;
  final String suite;
  final String mode;
  final BenchmarkEnvironment environment;
  final List<BenchmarkCaseResult> results;

  const BenchmarkReport({
    this.schemaVersion = currentSchemaVersion,
    required this.suite,
    required this.mode,
    required this.environment,
    required this.results,
  });

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'suite': suite,
    'mode': mode,
    'environment': environment.toJson(),
    'results': [for (final r in results) r.toJson()],
  };

  String toPrettyJson() => const JsonEncoder.withIndent('  ').convert(toJson());

  factory BenchmarkReport.fromJson(Map<String, dynamic> json) =>
      BenchmarkReport(
        schemaVersion:
            (json['schemaVersion'] as num?)?.toInt() ?? currentSchemaVersion,
        suite: json['suite'] as String,
        mode: json['mode'] as String,
        environment: BenchmarkEnvironment.fromJson(
          json['environment'] as Map<String, dynamic>,
        ),
        results: [
          for (final item in (json['results'] as List))
            BenchmarkCaseResult.fromJson(item as Map<String, dynamic>),
        ],
      );

  /// Exports all benchmark results as RFC 4180 CSV with explicit units.
  String toCsv() {
    final buf = StringBuffer()
      ..writeln(
        'id,suite,name,entity_count,seed,unit,init_ms,mean_ms,median_ms,'
        'min_ms,max_ms,p95_ms,p99_ms,stddev_ms,ops_per_sec,ticks_per_sec,'
        'highest_fps,rss_delta_bytes',
      );
    for (final r in results) {
      final s = r.stats;
      buf.writeln(
        [
          _csvEscape(r.id),
          _csvEscape(r.suite),
          _csvEscape(r.name),
          r.entityCount?.toString() ?? '',
          r.seed.toString(),
          _csvEscape(r.unit),
          r.initMs.toStringAsFixed(3),
          s.meanMs.toStringAsFixed(4),
          s.medianMs.toStringAsFixed(4),
          s.minMs.toStringAsFixed(4),
          s.maxMs.toStringAsFixed(4),
          s.p95Ms.toStringAsFixed(4),
          s.p99Ms.toStringAsFixed(4),
          s.stdDevMs.toStringAsFixed(4),
          s.opsPerSecond.toStringAsFixed(2),
          s.ticksPerSecond?.toStringAsFixed(2) ?? '',
          r.highestPassingFps?.toString() ?? '',
          r.rssBytesDelta?.toString() ?? '',
        ].join(','),
      );
    }
    return buf.toString();
  }

  /// Renders a human-readable Markdown summary table with environment header.
  String toMarkdown() {
    final buf = StringBuffer()
      ..writeln('# ZARVAN Benchmark Report: $suite ($mode)')
      ..writeln()
      ..writeln('- **Platform**: ${environment.platform} (${environment.osVersion})')
      ..writeln(
        '- **CPU**: ${environment.cpuModel} (${environment.cpuCores} cores, '
        '${(environment.memoryBytes / (1024 * 1024 * 1024)).toStringAsFixed(1)} GiB RAM)',
      )
      ..writeln('- **Dart**: ${environment.dartVersion}')
      ..writeln(
        '- **Compilation / Backend**: ${environment.compilationMode} / '
        '${environment.rendererBackend}',
      );
    if (environment.flutterVersion != null) {
      buf.writeln('- **Flutter**: ${environment.flutterVersion}');
    }
    if (environment.gitCommit != null) {
      buf.writeln('- **Commit**: `${environment.gitCommit}`');
    }
    buf
      ..writeln('- **Timestamp (UTC)**: ${environment.timestampUtc}')
      ..writeln()
      ..writeln(
        '| Benchmark | Entities | Init (ms) | Mean (ms) | Median (ms) | '
        'P95 (ms) | P99 (ms) | StdDev (ms) | Ops/s | Budget |',
      )
      ..writeln('|---|---:|---:|---:|---:|---:|---:|---:|---:|---|');
    for (final r in results) {
      final s = r.stats;
      final fps = r.highestPassingFps;
      final budgetLabel = fps == null
          ? '—'
          : (fps == 0 ? '<30 FPS' : '$fps FPS');
      buf.writeln(
        '| ${r.name} | ${r.entityCount ?? '—'} | '
        '${r.initMs.toStringAsFixed(2)} | ${s.meanMs.toStringAsFixed(3)} | '
        '${s.medianMs.toStringAsFixed(3)} | ${s.p95Ms.toStringAsFixed(3)} | '
        '${s.p99Ms.toStringAsFixed(3)} | ${s.stdDevMs.toStringAsFixed(3)} | '
        '${s.opsPerSecond.toStringAsFixed(1)} | $budgetLabel |',
      );
    }
    return buf.toString();
  }
}

/// Comparison status for one benchmark case against a recorded baseline.
enum RegressionStatus { ok, improved, regressed, added, missing }

/// Comparison delta for one benchmark case.
class BenchmarkCaseDelta {
  final String id;
  final String name;
  final double? baselineMedianMs;
  final double? currentMedianMs;
  final double? baselineP95Ms;
  final double? currentP95Ms;
  final double? medianDeltaPct;
  final double? p95DeltaPct;
  final RegressionStatus status;

  const BenchmarkCaseDelta({
    required this.id,
    required this.name,
    this.baselineMedianMs,
    this.currentMedianMs,
    this.baselineP95Ms,
    this.currentP95Ms,
    this.medianDeltaPct,
    this.p95DeltaPct,
    required this.status,
  });
}

/// Result of comparing a current [BenchmarkReport] against a baseline report.
class BenchmarkComparison {
  final double regressionThresholdPct;
  final double noiseFloorUs;
  final List<BenchmarkCaseDelta> deltas;

  const BenchmarkComparison({
    required this.regressionThresholdPct,
    required this.noiseFloorUs,
    required this.deltas,
  });

  bool get hasRegressions =>
      deltas.any((d) => d.status == RegressionStatus.regressed);

  List<BenchmarkCaseDelta> get regressions =>
      deltas.where((d) => d.status == RegressionStatus.regressed).toList();

  /// Renders a Markdown comparison table suitable for PR comments or logs.
  String toMarkdown() {
    final buf = StringBuffer()
      ..writeln(
        '## Baseline Comparison (threshold: +${regressionThresholdPct.toStringAsFixed(1)}%, '
        'noise floor: ${noiseFloorUs.toStringAsFixed(0)} us)',
      )
      ..writeln()
      ..writeln(
        '| Benchmark | Baseline Med (ms) | Current Med (ms) | Delta | Status |',
      )
      ..writeln('|---|---:|---:|---:|---|');
    for (final d in deltas) {
      final base = d.baselineMedianMs?.toStringAsFixed(3) ?? '—';
      final curr = d.currentMedianMs?.toStringAsFixed(3) ?? '—';
      final pct = d.medianDeltaPct == null
          ? '—'
          : '${d.medianDeltaPct! >= 0 ? '+' : ''}${d.medianDeltaPct!.toStringAsFixed(1)}%';
      buf.writeln('| ${d.name} | $base | $curr | $pct | ${d.status.name} |');
    }
    return buf.toString();
  }
}

/// Compares two [BenchmarkReport] instances with configurable regression
/// threshold and microsecond noise floor.
class BenchmarkComparator {
  static BenchmarkComparison compare({
    required BenchmarkReport baseline,
    required BenchmarkReport current,
    double regressionThresholdPct = 15.0,
    double noiseFloorUs = 50.0,
  }) {
    final baseById = {for (final r in baseline.results) r.id: r};
    final currById = {for (final r in current.results) r.id: r};
    final deltas = <BenchmarkCaseDelta>[];

    for (final curr in current.results) {
      final base = baseById[curr.id];
      if (base == null) {
        deltas.add(
          BenchmarkCaseDelta(
            id: curr.id,
            name: curr.name,
            currentMedianMs: curr.stats.medianMs,
            currentP95Ms: curr.stats.p95Ms,
            status: RegressionStatus.added,
          ),
        );
        continue;
      }
      final diffUs = curr.stats.medianUs - base.stats.medianUs;
      final medPct = base.stats.medianUs > 0
          ? (diffUs / base.stats.medianUs) * 100.0
          : 0.0;
      final p95Pct = base.stats.p95Us > 0
          ? ((curr.stats.p95Us - base.stats.p95Us) / base.stats.p95Us) * 100.0
          : 0.0;
      RegressionStatus status = RegressionStatus.ok;
      if (diffUs.abs() >= noiseFloorUs) {
        if (medPct >= regressionThresholdPct) {
          status = RegressionStatus.regressed;
        } else if (medPct <= -regressionThresholdPct) {
          status = RegressionStatus.improved;
        }
      }
      deltas.add(
        BenchmarkCaseDelta(
          id: curr.id,
          name: curr.name,
          baselineMedianMs: base.stats.medianMs,
          currentMedianMs: curr.stats.medianMs,
          baselineP95Ms: base.stats.p95Ms,
          currentP95Ms: curr.stats.p95Ms,
          medianDeltaPct: medPct,
          p95DeltaPct: p95Pct,
          status: status,
        ),
      );
    }

    for (final base in baseline.results) {
      if (!currById.containsKey(base.id)) {
        deltas.add(
          BenchmarkCaseDelta(
            id: base.id,
            name: base.name,
            baselineMedianMs: base.stats.medianMs,
            baselineP95Ms: base.stats.p95Ms,
            status: RegressionStatus.missing,
          ),
        );
      }
    }

    return BenchmarkComparison(
      regressionThresholdPct: regressionThresholdPct,
      noiseFloorUs: noiseFloorUs,
      deltas: deltas,
    );
  }
}

/// Executes a synchronous benchmark with separate initialization, warm-up, and
/// measured steady-state phases.
BenchmarkCaseResult runBenchmarkCase({
  required String id,
  required String suite,
  required String name,
  int? entityCount,
  int seed = 42,
  int warmupIterations = 5,
  int measuredIterations = 25,
  int opsPerSample = 1,
  int ticksPerSample = 0,
  String unit = 'ms/op',
  bool evaluateFrameBudget = false,
  void Function()? setup,
  required void Function() body,
  void Function()? teardown,
  int? Function()? rssBytesProvider,
  Map<String, num> Function()? extraMetricsProvider,
}) {
  final rssBefore = rssBytesProvider?.call();
  final initWatch = Stopwatch()..start();
  setup?.call();
  initWatch.stop();

  for (var i = 0; i < warmupIterations; i++) {
    body();
  }

  final samplesUs = List<double>.filled(measuredIterations, 0);
  final watch = Stopwatch();
  for (var i = 0; i < measuredIterations; i++) {
    watch
      ..reset()
      ..start();
    body();
    watch.stop();
    samplesUs[i] = watch.elapsedMicroseconds.toDouble();
  }

  final rssAfter = rssBytesProvider?.call();
  final extraMetrics = extraMetricsProvider?.call() ?? const <String, num>{};
  teardown?.call();

  return BenchmarkCaseResult(
    id: id,
    suite: suite,
    name: name,
    entityCount: entityCount,
    seed: seed,
    warmupIterations: warmupIterations,
    measuredIterations: measuredIterations,
    initMs: initWatch.elapsedMicroseconds / 1000.0,
    stats: BenchmarkStats.fromSamplesUs(
      samplesUs,
      opsPerSample: opsPerSample,
      ticksPerSample: ticksPerSample,
    ),
    unit: unit,
    rssBytesDelta: rssBefore != null && rssAfter != null
        ? rssAfter - rssBefore
        : null,
    rssBytesAfter: rssAfter,
    evaluateFrameBudget: evaluateFrameBudget,
    extraMetrics: extraMetrics,
  );
}

/// Executes an asynchronous benchmark (for example isolate or worker pools)
/// with separate initialization, warm-up, and measured steady-state phases.
Future<BenchmarkCaseResult> runAsyncBenchmarkCase({
  required String id,
  required String suite,
  required String name,
  int? entityCount,
  int seed = 42,
  int warmupIterations = 3,
  int measuredIterations = 15,
  int opsPerSample = 1,
  int ticksPerSample = 0,
  String unit = 'ms/op',
  bool evaluateFrameBudget = false,
  Future<void> Function()? setup,
  required Future<void> Function() body,
  Future<void> Function()? teardown,
  int? Function()? rssBytesProvider,
  Map<String, num> Function()? extraMetricsProvider,
}) async {
  final rssBefore = rssBytesProvider?.call();
  final initWatch = Stopwatch()..start();
  if (setup != null) await setup();
  initWatch.stop();

  for (var i = 0; i < warmupIterations; i++) {
    await body();
  }

  final samplesUs = List<double>.filled(measuredIterations, 0);
  final watch = Stopwatch();
  for (var i = 0; i < measuredIterations; i++) {
    watch
      ..reset()
      ..start();
    await body();
    watch.stop();
    samplesUs[i] = watch.elapsedMicroseconds.toDouble();
  }

  final rssAfter = rssBytesProvider?.call();
  final extraMetrics = extraMetricsProvider?.call() ?? const <String, num>{};
  if (teardown != null) await teardown();

  return BenchmarkCaseResult(
    id: id,
    suite: suite,
    name: name,
    entityCount: entityCount,
    seed: seed,
    warmupIterations: warmupIterations,
    measuredIterations: measuredIterations,
    initMs: initWatch.elapsedMicroseconds / 1000.0,
    stats: BenchmarkStats.fromSamplesUs(
      samplesUs,
      opsPerSample: opsPerSample,
      ticksPerSample: ticksPerSample,
    ),
    unit: unit,
    rssBytesDelta: rssBefore != null && rssAfter != null
        ? rssAfter - rssBefore
        : null,
    rssBytesAfter: rssAfter,
    evaluateFrameBudget: evaluateFrameBudget,
    extraMetrics: extraMetrics,
  );
}

double _round(double v) =>
    v.isFinite ? (v * 10000).roundToDouble() / 10000 : 0.0;

String _csvEscape(String value) {
  if (value.contains(',') || value.contains('"') || value.contains('\n')) {
    return '"${value.replaceAll('"', '""')}"';
  }
  return value;
}
