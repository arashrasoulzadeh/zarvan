import 'achievement.dart';
import 'achievement_catalog.dart';

/// Tracks named game metrics against a data-driven [AchievementCatalog].
///
/// Definitions contain only data; no strings are evaluated as code and
/// gameplay decides which trusted metric names to report. [saveData] can be
/// stored inside a game's existing save object (for example `GameState.data`).
class AchievementTracker {
  /// Restores progress from untrusted save data, discarding unknown or invalid
  /// fields and clamping counters to the catalog's declared targets.
  AchievementTracker(this.catalog, {Object? saveData}) {
    _restore(saveData);
  }

  /// Definitions used by this tracker.
  final AchievementCatalog catalog;
  final Map<String, int> _metrics = {};
  final Set<String> _unlocked = {};
  final List<void Function(AchievementUnlocked)> _listeners = [];

  /// Number of permanently unlocked achievements.
  int get unlockedCount => _unlocked.length;

  /// Registers a listener and returns a function that removes it.
  void Function() listen(void Function(AchievementUnlocked event) listener) {
    _listeners.add(listener);
    return () => _listeners.remove(listener);
  }

  /// Adds a positive amount to a declared metric and evaluates affected goals.
  ///
  /// Unknown metrics and invalid amounts are rejected, so malformed or
  /// unintended calls cannot unlock unrelated achievements.
  List<AchievementUnlocked> record(String metric, {int amount = 1}) {
    if (!catalog.metrics.contains(metric)) {
      throw ArgumentError.value(
        metric,
        'metric',
        'Metric is not declared by this catalog.',
      );
    }
    if (amount < 1 || amount > 9007199254740991) {
      throw ArgumentError.value(
        amount,
        'amount',
        'Must be a supported positive integer.',
      );
    }
    final previous = _metrics[metric] ?? 0;
    final next = (previous + amount).clamp(0, 9007199254740991);
    _metrics[metric] = next;
    final unlockedNow = <AchievementUnlocked>[];
    for (final achievement in catalog.achievements) {
      if (_unlocked.contains(achievement.id)) continue;
      final complete = achievement.requirements.every(
        (requirement) =>
            (_metrics[requirement.metric] ?? 0) >= requirement.target,
      );
      if (complete) {
        _unlocked.add(achievement.id);
        final event = AchievementUnlocked(achievement);
        unlockedNow.add(event);
        for (final listener in List.of(_listeners)) {
          listener(event);
        }
      }
    }
    return List.unmodifiable(unlockedNow);
  }

  /// Reads a safe progress snapshot for an achievement.
  AchievementProgress progress(String achievementId) {
    final definition = catalog.byId[achievementId];
    if (definition == null) {
      throw ArgumentError.value(achievementId, 'achievementId');
    }
    return AchievementProgress(
      values: Map.unmodifiable({
        for (final requirement in definition.requirements)
          requirement.metric: _metrics[requirement.metric] ?? 0,
      }),
      unlocked: _unlocked.contains(achievementId),
    );
  }

  /// Produces JSON-safe state for embedding in a game save.
  Map<String, Object> toJson() => {
    'version': 1,
    'metrics': Map<String, int>.unmodifiable(_metrics),
    'unlocked': List<String>.unmodifiable(_unlocked),
  };

  void _restore(Object? raw) {
    if (raw is! Map || raw['version'] != 1) return;
    final rawMetrics = raw['metrics'];
    if (rawMetrics is Map) {
      for (final metric in catalog.metrics) {
        final value = rawMetrics[metric];
        if (value is int && value >= 0) {
          final maxTarget = catalog.achievements
              .expand((item) => item.requirements)
              .where((item) => item.metric == metric)
              .map((item) => item.target)
              .reduce((a, b) => a > b ? a : b);
          _metrics[metric] = value.clamp(0, maxTarget);
        }
      }
    }
    final rawUnlocked = raw['unlocked'];
    if (rawUnlocked is List) {
      for (final id in rawUnlocked) {
        if (id is String && catalog.byId.containsKey(id)) _unlocked.add(id);
      }
    }
    // Recompute completed goals from validated metric counters. An edited
    // save cannot award IDs whose requirements are not actually satisfied.
    for (final achievement in catalog.achievements) {
      if (achievement.requirements.every(
        (item) => (_metrics[item.metric] ?? 0) >= item.target,
      )) {
        _unlocked.add(achievement.id);
      } else {
        _unlocked.remove(achievement.id);
      }
    }
  }
}
