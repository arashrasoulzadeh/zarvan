/// One non-executable progress requirement in an [AchievementDefinition].
class AchievementRequirement {
  /// Creates a requirement for a named counter to reach [target].
  const AchievementRequirement({required this.metric, required this.target});

  /// The game-owned metric name reported to [AchievementTracker].
  final String metric;

  /// The positive count required to satisfy this requirement.
  final int target;

  /// Returns the stable JSON representation of this requirement.
  Map<String, Object> toJson() => {'metric': metric, 'target': target};
}

/// A validated, data-authored achievement definition.
class AchievementDefinition {
  /// Creates an achievement with a stable [id] and one or more requirements.
  const AchievementDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.requirements,
    this.icon,
  });

  /// Stable identifier used in saves and game integrations.
  final String id;

  /// Player-facing title.
  final String title;

  /// Player-facing explanation of the goal.
  final String description;

  /// Optional game-defined icon key; it is never interpreted as a path.
  final String? icon;

  /// Requirements that must all be met before this achievement unlocks.
  final List<AchievementRequirement> requirements;

  /// Returns the stable JSON representation of this achievement.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    if (icon != null) 'icon': icon,
    'requirements': requirements.map((item) => item.toJson()).toList(),
  };
}

/// Progress and unlock state for one catalog entry.
class AchievementProgress {
  /// Creates a read-only snapshot of progress.
  const AchievementProgress({required this.values, required this.unlocked});

  /// Current metric counts relevant to the achievement.
  final Map<String, int> values;

  /// Whether the achievement has been permanently unlocked in this save.
  final bool unlocked;
}

/// Emitted once when an achievement first becomes unlocked.
class AchievementUnlocked {
  /// Identifies the newly unlocked achievement.
  const AchievementUnlocked(this.achievement);

  /// The achievement that changed state.
  final AchievementDefinition achievement;
}
