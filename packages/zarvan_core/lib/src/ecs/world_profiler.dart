import 'ring_buffer.dart';

/// Timing for one system across the sampled steps.
class SystemTiming {
  final String name;

  /// Milliseconds the system took on the most recent step.
  double lastMs = 0;

  /// Exponential moving average (see [WorldProfiler.smoothing]); steadier than
  /// [lastMs] for a readout, still reacts within a few steps.
  double averageMs = 0;

  /// Slowest single step seen since the last [WorldProfiler.reset].
  double maxMs = 0;

  int samples = 0;

  SystemTiming(this.name);

  void _record(double ms, double smoothing) {
    lastMs = ms;
    averageMs = samples == 0 ? ms : averageMs + (ms - averageMs) * smoothing;
    if (ms > maxMs) maxMs = ms;
    samples++;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'lastMs': lastMs,
    'averageMs': averageMs,
    'maxMs': maxMs,
    'samples': samples,
  };
}

/// Opt-in per-system timing for a `World`: set `world.profiler =
/// WorldProfiler()` and every `World.step` records how long each system, the
/// event flush, and the whole step took.
///
/// Costs nothing when unset (`World.step` takes the untimed path), so it can
/// stay wired in during development and be dropped for release. Timings come
/// from `Stopwatch` ticks and are *wall time on the simulation thread*: they
/// include anything the OS interrupts, so look at [SystemTiming.averageMs]
/// rather than a single sample.
class WorldProfiler {
  /// Weight of the newest sample in [SystemTiming.averageMs] (0..1].
  final double smoothing;

  /// Whether `World.step` also snapshots non-zero component counts on every
  /// profiled tick. Off by default to avoid extra map allocations on hot loops.
  final bool trackComponentCounts;

  final Map<String, SystemTiming> _systems = {};
  final Map<String, SystemTiming> _queries = {};
  final Map<String, double> _metrics = {};

  /// Recent whole-step durations in ms, for a frame-time graph.
  final RingBuffer<double> stepHistory;

  /// Time spent in `EventBus.flush` on the last step.
  double eventsMs = 0;

  /// Duration of the last whole step.
  double stepMs = 0;

  /// Entities alive at the end of the last step.
  int entityCount = 0;

  /// Non-zero component counts captured on the most recent profiled step when
  /// [trackComponentCounts] is enabled (or recorded manually via [recordStep]).
  Map<String, int> componentCounts = const {};

  /// Number of steps recorded since the last [reset].
  int steps = 0;

  WorldProfiler({
    this.smoothing = 0.1,
    int historyLength = 120,
    this.trackComponentCounts = false,
  }) : assert(smoothing > 0 && smoothing <= 1, 'smoothing must be in (0, 1]'),
       stepHistory = RingBuffer<double>(historyLength);

  /// Called by `World.step`.
  void recordSystem(String name, double ms) =>
      (_systems[name] ??= SystemTiming(name))._record(ms, smoothing);

  /// Records the execution time (in ms) of a named query.
  void recordQuery(String name, double ms) =>
      (_queries[name] ??= SystemTiming(name))._record(ms, smoothing);

  /// Records an auxiliary numeric metric (for example `physicsMs`,
  /// `assetLoadMs`, or `rssBytes`) so callers and tooling can inspect runtime
  /// subsystems alongside ECS timings without extra package dependencies.
  void recordMetric(String name, double value) => _metrics[name] = value;

  /// Read-only view of auxiliary metrics recorded via [recordMetric].
  Map<String, double> get metrics => Map<String, double>.unmodifiable(_metrics);

  /// Called by `World.step` once per step.
  void recordStep({
    required double stepMs,
    required double eventsMs,
    required int entities,
    Map<String, int>? componentCounts,
  }) {
    this.stepMs = stepMs;
    this.eventsMs = eventsMs;
    entityCount = entities;
    if (componentCounts != null) {
      this.componentCounts = Map<String, int>.unmodifiable(componentCounts);
    }
    stepHistory.add(stepMs);
    steps++;
  }

  /// Every system seen so far, slowest average first -- the "what should I
  /// optimise" order.
  List<SystemTiming> report() =>
      _systems.values.toList()
        ..sort((a, b) => b.averageMs.compareTo(a.averageMs));

  /// Every query timed via [recordQuery], slowest average first.
  List<SystemTiming> queryReport() =>
      _queries.values.toList()
        ..sort((a, b) => b.averageMs.compareTo(a.averageMs));

  /// Summary percentiles (`mean`, `median`, `min`, `max`, `p95`, `p99`) over
  /// [stepHistory], in milliseconds. Returns all zeroes when no steps have
  /// been recorded.
  Map<String, double> stepPercentiles() {
    final samples = stepHistory.toList();
    if (samples.isEmpty) {
      return const {
        'mean': 0,
        'median': 0,
        'min': 0,
        'max': 0,
        'p95': 0,
        'p99': 0,
      };
    }
    samples.sort();
    double sum = 0;
    for (final s in samples) {
      sum += s;
    }
    double percentile(double p) {
      final idx = ((samples.length - 1) * p).round().clamp(
        0,
        samples.length - 1,
      );
      return samples[idx];
    }

    return {
      'mean': sum / samples.length,
      'median': percentile(0.5),
      'min': samples.first,
      'max': samples.last,
      'p95': percentile(0.95),
      'p99': percentile(0.99),
    };
  }

  /// Share of the last step's time each system took (0..1), by name. Systems
  /// don't sum to exactly 1: the remainder is event flushing and loop overhead.
  Map<String, double> shares() {
    if (stepMs <= 0) return {for (final k in _systems.keys) k: 0};
    return {for (final t in _systems.values) t.name: t.lastMs / stepMs};
  }

  void reset() {
    _systems.clear();
    _queries.clear();
    _metrics.clear();
    stepHistory.clear();
    eventsMs = 0;
    stepMs = 0;
    entityCount = 0;
    componentCounts = const {};
    steps = 0;
  }

  Map<String, dynamic> toJson() => {
    'steps': steps,
    'stepMs': stepMs,
    'eventsMs': eventsMs,
    'entities': entityCount,
    'stepPercentiles': stepPercentiles(),
    'systems': [for (final t in report()) t.toJson()],
    if (_queries.isNotEmpty)
      'queries': [for (final q in queryReport()) q.toJson()],
    if (componentCounts.isNotEmpty) 'componentCounts': componentCounts,
    if (_metrics.isNotEmpty) 'metrics': Map<String, double>.of(_metrics),
  };

  /// A fixed-width table for a log line or test failure message.
  String format() {
    final rows = report();
    final width = rows.fold<int>(
      6,
      (w, t) => t.name.length > w ? t.name.length : w,
    );
    final b = StringBuffer(
      'step ${stepMs.toStringAsFixed(3)}ms  events ${eventsMs.toStringAsFixed(3)}ms  '
      'entities $entityCount\n',
    );
    for (final t in rows) {
      b.writeln(
        '${t.name.padRight(width)}  avg ${t.averageMs.toStringAsFixed(3)}ms  '
        'max ${t.maxMs.toStringAsFixed(3)}ms',
      );
    }
    return b.toString().trimRight();
  }
}
