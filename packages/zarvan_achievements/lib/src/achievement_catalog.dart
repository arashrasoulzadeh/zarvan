import 'achievement.dart';

/// A versioned, validated set of game-authored achievement definitions.
class AchievementCatalog {
  /// Builds a catalog after validating all definitions and their limits.
  factory AchievementCatalog(Iterable<AchievementDefinition> definitions) {
    final entries = List<AchievementDefinition>.unmodifiable([
      for (final value in definitions)
        AchievementDefinition(
          id: value.id,
          title: value.title,
          description: value.description,
          icon: value.icon,
          category: value.category,
          hidden: value.hidden,
          mode: value.mode,
          requirements: List.unmodifiable([
            for (final item in value.requirements)
              AchievementRequirement(metric: item.metric, target: item.target),
          ]),
        ),
    ]);
    _validate(entries);
    return AchievementCatalog._(entries);
  }

  AchievementCatalog._(this.achievements)
    : byId = Map.unmodifiable({
        for (final value in achievements) value.id: value,
      }),
      metrics = Set.unmodifiable({
        for (final achievement in achievements)
          for (final requirement in achievement.requirements)
            requirement.metric,
      }),
      maxTargetByMetric = Map.unmodifiable({
        for (final metric in {
          for (final achievement in achievements)
            for (final requirement in achievement.requirements)
              requirement.metric,
        })
          metric: achievements
              .expand((item) => item.requirements)
              .where((item) => item.metric == metric)
              .map((item) => item.target)
              .reduce((a, b) => a > b ? a : b),
      });

  /// Maximum entries accepted from external JSON to bound memory and work.
  static const maxAchievements = 500;

  /// Maximum requirements in one achievement.
  static const maxRequirements = 32;

  /// Maximum title, description, and metric length.
  static const maxTextLength = 256;

  /// Definitions in stable input order.
  final List<AchievementDefinition> achievements;

  /// Definitions indexed by their stable IDs.
  final Map<String, AchievementDefinition> byId;

  /// All metric names accepted by this catalog.
  final Set<String> metrics;

  /// Largest declared target for every metric, used to bound restored saves.
  final Map<String, int> maxTargetByMetric;

  /// Loads a JSON-shaped catalog without evaluating executable content.
  factory AchievementCatalog.fromJson(Object? json) {
    if (json is! Map || json['version'] != 1 || json['achievements'] is! List) {
      throw const FormatException('Expected achievement catalog version 1.');
    }
    final rawEntries = json['achievements'] as List;
    if (rawEntries.length > maxAchievements) {
      throw const FormatException('Achievement catalog is too large.');
    }
    final entries = <AchievementDefinition>[];
    for (final raw in rawEntries) {
      if (raw is! Map) {
        throw const FormatException('Invalid achievement entry.');
      }
      final requirements = raw['requirements'];
      if (requirements is! List) {
        throw const FormatException('Achievement requirements must be a list.');
      }
      entries.add(
        AchievementDefinition(
          id: _string(raw['id']),
          title: _string(raw['title']),
          description: _string(raw['description']),
          icon: raw['icon'] == null ? null : _string(raw['icon']),
          category: raw['category'] == null ? null : _string(raw['category']),
          hidden: raw['hidden'] == null ? false : _boolean(raw['hidden']),
          mode: _mode(raw['mode']),
          requirements: [
            for (final item in requirements)
              if (item is Map)
                AchievementRequirement(
                  metric: _string(item['metric']),
                  target: _integer(item['target']),
                )
              else
                throw const FormatException('Invalid achievement requirement.'),
          ],
        ),
      );
    }
    return AchievementCatalog(entries);
  }

  /// Returns the stable JSON representation of this catalog.
  Map<String, Object> toJson() => {
    'version': 1,
    'achievements': achievements.map((item) => item.toJson()).toList(),
  };

  static String _string(Object? value) {
    if (value is! String) throw const FormatException('Expected text value.');
    return value;
  }

  static int _integer(Object? value) {
    if (value is! int) throw const FormatException('Expected integer value.');
    return value;
  }

  static bool _boolean(Object? value) {
    if (value is! bool) throw const FormatException('Expected boolean value.');
    return value;
  }

  static AchievementRequirementMode _mode(Object? value) {
    return switch (value) {
      null || 'all' => AchievementRequirementMode.all,
      'any' => AchievementRequirementMode.any,
      _ => throw const FormatException(
        'Expected requirement mode "all" or "any".',
      ),
    };
  }

  static void _validate(List<AchievementDefinition> entries) {
    if (entries.length > maxAchievements) {
      throw ArgumentError('Catalog exceeds $maxAchievements achievements.');
    }
    final ids = <String>{};
    for (final entry in entries) {
      if (!RegExp(r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$').hasMatch(entry.id)) {
        throw ArgumentError.value(
          entry.id,
          'id',
          'Must be a stable safe identifier.',
        );
      }
      if (!ids.add(entry.id)) {
        throw ArgumentError('Duplicate achievement id: ${entry.id}');
      }
      _validateText(entry.title, 'title', allowEmpty: false);
      _validateText(entry.description, 'description', allowEmpty: false);
      if (entry.icon != null) {
        _validateText(entry.icon!, 'icon', allowEmpty: false);
      }
      if (entry.category != null) {
        _validateText(entry.category!, 'category', allowEmpty: false);
      }
      if (entry.requirements.isEmpty ||
          entry.requirements.length > maxRequirements) {
        throw ArgumentError(
          'Achievement ${entry.id} must have 1-$maxRequirements requirements.',
        );
      }
      final metricNames = <String>{};
      for (final requirement in entry.requirements) {
        if (!RegExp(
          r'^[a-zA-Z0-9][a-zA-Z0-9._-]{0,63}$',
        ).hasMatch(requirement.metric)) {
          throw ArgumentError.value(
            requirement.metric,
            'metric',
            'Invalid metric name.',
          );
        }
        if (!metricNames.add(requirement.metric)) {
          throw ArgumentError(
            'Duplicate metric in ${entry.id}: ${requirement.metric}',
          );
        }
        if (requirement.target < 1 || requirement.target > 9007199254740991) {
          throw ArgumentError.value(
            requirement.target,
            'target',
            'Out of supported range.',
          );
        }
      }
    }
  }

  static void _validateText(
    String value,
    String name, {
    required bool allowEmpty,
  }) {
    if ((!allowEmpty && value.trim().isEmpty) || value.length > maxTextLength) {
      throw ArgumentError.value(
        value,
        name,
        'Must be nonempty and at most $maxTextLength chars.',
      );
    }
  }
}
