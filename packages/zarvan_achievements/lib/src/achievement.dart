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

/// Defines how an achievement combines its individual requirements.
enum AchievementRequirementMode {
  /// Every requirement must be satisfied.
  all,

  /// At least one requirement must be satisfied.
  any,
}

/// A data-authored achievement definition validated when placed in a catalog.
class AchievementDefinition {
  /// Creates an achievement with a stable [id] and one or more requirements.
  const AchievementDefinition({
    required this.id,
    required this.title,
    required this.description,
    required this.requirements,
    this.icon,
    this.category,
    this.hidden = false,
    this.mode = AchievementRequirementMode.all,
  });

  /// Stable identifier used in saves and game integrations.
  final String id;

  /// Player-facing title.
  final String title;

  /// Player-facing explanation of the goal.
  final String description;

  /// Optional game-defined icon key; it is never interpreted as a path.
  final String? icon;

  /// Optional game-defined grouping key for menus and filters.
  final String? category;

  /// Whether a game should conceal this achievement until it unlocks.
  final bool hidden;

  /// Whether all requirements or any single requirement completes the goal.
  final AchievementRequirementMode mode;

  /// Requirements combined according to [mode].
  final List<AchievementRequirement> requirements;

  /// Returns the stable JSON representation of this achievement.
  Map<String, Object?> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    if (icon != null) 'icon': icon,
    if (category != null) 'category': category,
    if (hidden) 'hidden': true,
    if (mode != AchievementRequirementMode.all) 'mode': mode.name,
    'requirements': requirements.map((item) => item.toJson()).toList(),
  };
}

/// Progress and unlock state for one catalog entry.
class AchievementProgress {
  /// Creates a read-only snapshot of progress.
  const AchievementProgress({
    required this.values,
    required this.targets,
    required this.unlocked,
    required this.completion,
  });

  /// Current metric counts relevant to the achievement.
  final Map<String, int> values;

  /// Required target for each metric in [values].
  final Map<String, int> targets;

  /// Whether the achievement has been permanently unlocked in this save.
  final bool unlocked;

  /// Completion fraction from `0` to `1`, using the achievement's mode.
  final double completion;
}

/// Emitted once when an achievement first becomes unlocked.
class AchievementUnlocked {
  /// Identifies the newly unlocked achievement.
  const AchievementUnlocked(this.achievement);

  /// The achievement that changed state.
  final AchievementDefinition achievement;
}
