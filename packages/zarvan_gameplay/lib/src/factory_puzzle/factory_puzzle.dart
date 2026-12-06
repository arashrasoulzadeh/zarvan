import 'package:zarvan_core/zarvan_core.dart';

/// Runtime role of a node in a directed factory track graph.
enum FactoryNodeKind {
  /// Entry point where the spawner creates parts.
  spawn,

  /// Conveyor segment that advances a part along one outgoing edge.
  belt,

  /// Player-controlled junction. Serialized as `switch` in level JSON.
  routeSwitch,

  /// Seeded-random branch junction.
  splitter,

  /// Recipe destination that buffers ingredients for a robot.
  station,

  /// Sink that safely consumes unwanted parts.
  reject,
}

/// Temporary fault applied to a track node or assembly station.
enum FactoryGlitchKind {
  /// Stops parts while they occupy the affected conveyor node.
  jammedRoller,

  /// Drains efficiency faster while the affected node remains unsafe.
  sparkingWire,

  /// Pauses assembly at the affected station until repaired.
  overheatedBot,
}

/// Between-wave workshop upgrade that improves one part of factory operation.
enum FactoryUpgradeKind { glitchTolerance, switchSnapSpeed, surgeBonus }

/// Balances one named upgrade's escalating cost and per-level effect.
class FactoryUpgradeDefinition {
  /// Creates an immutable data definition for [kind].
  const FactoryUpgradeDefinition({
    required this.kind,
    required this.baseCost,
    required this.effectPerLevel,
  });

  /// Upgrade affected by this definition.
  final FactoryUpgradeKind kind;

  /// Scrap cost at level zero; each later level costs twice as much.
  final int baseCost;

  /// Relative effect per purchased level, interpreted by the purchase helper.
  final double effectPerLevel;

  /// Converts the upgrade definition to plain content data.
  Map<String, Object> toJson() => {
    'kind': kind.name,
    'baseCost': baseCost,
    'effectPerLevel': effectPerLevel,
  };
}

/// Built-in upgrade balance shared by factory-puzzle games.
const factoryUpgradeDefinitions =
    <FactoryUpgradeKind, FactoryUpgradeDefinition>{
      FactoryUpgradeKind.glitchTolerance: FactoryUpgradeDefinition(
        kind: FactoryUpgradeKind.glitchTolerance,
        baseCost: 30,
        effectPerLevel: 0.15,
      ),
      FactoryUpgradeKind.switchSnapSpeed: FactoryUpgradeDefinition(
        kind: FactoryUpgradeKind.switchSnapSpeed,
        baseCost: 25,
        effectPerLevel: 0.2,
      ),
      FactoryUpgradeKind.surgeBonus: FactoryUpgradeDefinition(
        kind: FactoryUpgradeKind.surgeBonus,
        baseCost: 40,
        effectPerLevel: 5,
      ),
    };

/// Persistent scrap balance and purchased upgrade levels between waves.
class FactoryUpgradeProgression {
  /// Creates progression state for a player's workshop save.
  FactoryUpgradeProgression({this.scrapBalance = 0, Map<String, int>? levels})
    : levels = levels ?? <String, int>{};

  /// Scrap available for upgrades.
  int scrapBalance;

  /// Purchased levels keyed by [FactoryUpgradeKind.name].
  final Map<String, int> levels;

  /// Converts the wallet and upgrade levels to world snapshot data.
  Map<String, dynamic> toJson() => {
    'scrapBalance': scrapBalance,
    'levels': levels,
  };

  /// Restores persistent progression from level or world JSON.
  factory FactoryUpgradeProgression.fromJson(Map<String, dynamic> json) =>
      FactoryUpgradeProgression(
        scrapBalance: json['scrapBalance'] as int? ?? 0,
        levels: ((json['levels'] as Map?) ?? const {}).map(
          (key, value) => MapEntry(key as String, value as int),
        ),
      );
}

extension on FactoryNodeKind {
  String get contentName =>
      this == FactoryNodeKind.routeSwitch ? 'switch' : name;
}

/// Describes one graph node that a part can occupy while following a factory route.
class FactoryTrackNode {
  /// Creates a named node with its directed outgoing node IDs.
  FactoryTrackNode({
    required this.nodeId,
    required this.kind,
    required this.outgoingNodeIds,
    this.travelSeconds = 0.5,
  });

  /// Stable content ID used by connected nodes and moving parts.
  final String nodeId;

  /// Controls whether this node routes, assembles, or rejects a part.
  final FactoryNodeKind kind;

  /// Directed node IDs a part may enter after traversing this node.
  final List<String> outgoingNodeIds;

  /// Time for a part to traverse this node before entering an outgoing node.
  final double travelSeconds;

  /// Converts this node to the plain JSON stored in level content.
  Map<String, dynamic> toJson() => {
    'nodeId': nodeId,
    'kind': kind.contentName,
    'outgoingNodeIds': outgoingNodeIds,
    'travelSeconds': travelSeconds,
  };

  /// Restores a node from the component shape used by `Level.loadInto`.
  factory FactoryTrackNode.fromJson(Map<String, dynamic> json) =>
      FactoryTrackNode(
        nodeId: json['nodeId'] as String,
        kind: FactoryNodeKind.values.firstWhere(
          (value) => value.contentName == json['kind'],
        ),
        outgoingNodeIds: (json['outgoingNodeIds'] as List).cast<String>(),
        travelSeconds: (json['travelSeconds'] as num?)?.toDouble() ?? 0.5,
      );
}

/// Stores a switch's selected branch and input lock on its track-node entity.
class FactoryRouteSwitch {
  /// Creates a switch that starts on [routeIndex] and locks for [lockSeconds] after a flip.
  FactoryRouteSwitch({this.routeIndex = 0, this.lockSeconds = 0.18});

  /// Index of the currently active edge on the node's outgoing list.
  int routeIndex;

  /// Minimum time between accepted player flips.
  final double lockSeconds;

  /// Remaining time before the next input can be accepted.
  double lockRemainingSeconds = 0;

  /// Converts this switch state to JSON.
  Map<String, dynamic> toJson() => {
    'routeIndex': routeIndex,
    'lockSeconds': lockSeconds,
    'lockRemainingSeconds': lockRemainingSeconds,
  };

  /// Restores switch state from level or world JSON.
  factory FactoryRouteSwitch.fromJson(Map<String, dynamic> json) =>
      FactoryRouteSwitch(
          routeIndex: json['routeIndex'] as int? ?? 0,
          lockSeconds: (json['lockSeconds'] as num?)?.toDouble() ?? 0.18,
        )
        ..lockRemainingSeconds =
            (json['lockRemainingSeconds'] as num?)?.toDouble() ?? 0;
}

/// Tracks one moving part by its current graph node and edge progress.
class FactoryPart {
  /// Creates a part at [currentNodeId].
  FactoryPart({
    required this.partKind,
    required this.currentNodeId,
    this.edgeProgressSeconds = 0,
    this.speedMultiplier = 1,
    this.selectedNextNodeId,
  });

  /// Content ID of the part type, such as `brassGear` or `microchip`.
  final String partKind;

  /// Graph node currently occupied by this part.
  String currentNodeId;

  /// Elapsed traversal time on the current node.
  double edgeProgressSeconds;

  /// Per-part speed factor applied to node travel time.
  double speedMultiplier;

  /// The selected edge while traversing the current node, stable for splitters.
  String? selectedNextNodeId;

  /// Converts the part state to JSON.
  Map<String, dynamic> toJson() => {
    'partKind': partKind,
    'currentNodeId': currentNodeId,
    'edgeProgressSeconds': edgeProgressSeconds,
    'speedMultiplier': speedMultiplier,
    if (selectedNextNodeId != null) 'selectedNextNodeId': selectedNextNodeId,
  };

  /// Restores a part from level or world JSON.
  factory FactoryPart.fromJson(Map<String, dynamic> json) => FactoryPart(
    partKind: json['partKind'] as String,
    currentNodeId: json['currentNodeId'] as String,
    edgeProgressSeconds: (json['edgeProgressSeconds'] as num?)?.toDouble() ?? 0,
    speedMultiplier: (json['speedMultiplier'] as num?)?.toDouble() ?? 1,
    selectedNextNodeId: json['selectedNextNodeId'] as String?,
  );
}

/// Schedules a deterministic sequence of part kinds into the track graph.
class FactoryPartSpawner {
  /// Creates a part queue attached to an entity loaded with the level.
  FactoryPartSpawner({
    required this.partKinds,
    required this.spawnNodeId,
    this.intervalSeconds = 1.5,
    this.elapsedSeconds = 0,
    this.nextPartIndex = 0,
    this.active = true,
  });

  /// Ordered part kinds for this wave's authored spawn plan.
  final List<String> partKinds;

  /// Node ID at which each scheduled part appears.
  final String spawnNodeId;

  /// Simulation seconds between consecutive parts.
  final double intervalSeconds;

  /// Elapsed time toward the next spawn.
  double elapsedSeconds;

  /// Index of the next part in [partKinds].
  int nextPartIndex;

  /// Whether remaining queued parts should spawn.
  bool active;

  /// Converts the spawn plan to JSON.
  Map<String, dynamic> toJson() => {
    'partKinds': partKinds,
    'spawnNodeId': spawnNodeId,
    'intervalSeconds': intervalSeconds,
    'elapsedSeconds': elapsedSeconds,
    'nextPartIndex': nextPartIndex,
    'active': active,
  };

  /// Restores a spawn plan from level or world JSON.
  factory FactoryPartSpawner.fromJson(Map<String, dynamic> json) =>
      FactoryPartSpawner(
        partKinds: (json['partKinds'] as List).cast<String>(),
        spawnNodeId: json['spawnNodeId'] as String,
        intervalSeconds: (json['intervalSeconds'] as num?)?.toDouble() ?? 1.5,
        elapsedSeconds: (json['elapsedSeconds'] as num?)?.toDouble() ?? 0,
        nextPartIndex: json['nextPartIndex'] as int? ?? 0,
        active: json['active'] as bool? ?? true,
      );
}

/// Holds a robot recipe, buffered ingredients, and the current assembly timer.
class RobotAssemblyStation {
  /// Creates a station with an ingredient [recipe] and assembly duration.
  RobotAssemblyStation({
    required this.robotKind,
    required this.recipe,
    Map<String, int>? inventory,
    this.assemblySeconds = 0.75,
    this.assemblyProgressSeconds = 0,
    this.scrapPerBot = 10,
    this.botsCompleted = 0,
  }) : inventory = inventory ?? <String, int>{};

  /// Content ID of the robot design produced at this station.
  final String robotKind;

  /// Required counts of each part kind for one robot.
  final Map<String, int> recipe;

  /// Parts currently buffered toward the recipe.
  final Map<String, int> inventory;

  /// Simulation seconds required to finish one robot after collecting its parts.
  final double assemblySeconds;

  /// Simulation seconds already spent on the current robot.
  double assemblyProgressSeconds;

  /// Scrap earned for each completed robot before combo bonuses.
  final int scrapPerBot;

  /// Number of robots completed at this station in this wave.
  int botsCompleted;

  /// Converts station recipe and progress to JSON.
  Map<String, dynamic> toJson() => {
    'robotKind': robotKind,
    'recipe': recipe,
    'inventory': inventory,
    'assemblySeconds': assemblySeconds,
    'assemblyProgressSeconds': assemblyProgressSeconds,
    'scrapPerBot': scrapPerBot,
    'botsCompleted': botsCompleted,
  };

  /// Restores a station from level or world JSON.
  factory RobotAssemblyStation.fromJson(Map<String, dynamic> json) =>
      RobotAssemblyStation(
        robotKind: json['robotKind'] as String,
        recipe: (json['recipe'] as Map).map(
          (key, value) => MapEntry(key as String, value as int),
        ),
        inventory: ((json['inventory'] as Map?) ?? const {}).map(
          (key, value) => MapEntry(key as String, value as int),
        ),
        assemblySeconds: (json['assemblySeconds'] as num?)?.toDouble() ?? 0.75,
        assemblyProgressSeconds:
            (json['assemblyProgressSeconds'] as num?)?.toDouble() ?? 0,
        scrapPerBot: json['scrapPerBot'] as int? ?? 10,
        botsCompleted: json['botsCompleted'] as int? ?? 0,
      );
}

/// Stores wave quota and workshop scoring shared by routing and assembly systems.
class FactoryWaveState {
  /// Creates a wave with the number of robot orders that must be completed.
  FactoryWaveState({
    required this.botQuota,
    this.botsAssembled = 0,
    this.efficiency = 100,
    this.combo = 0,
    this.scrap = 0,
    this.ended = false,
  });

  /// Required completed robots for wave clear.
  final int botQuota;

  /// Robots completed toward [botQuota].
  int botsAssembled;

  /// Workshop condition, clamped to the inclusive range 0–100.
  double efficiency;

  /// Current consecutive clean assembly chain.
  int combo;

  /// Scrap earned during this wave.
  int scrap;

  /// Whether this wave has cleared or failed.
  bool ended;

  /// Converts wave progress to JSON.
  Map<String, dynamic> toJson() => {
    'botQuota': botQuota,
    'botsAssembled': botsAssembled,
    'efficiency': efficiency,
    'combo': combo,
    'scrap': scrap,
    'ended': ended,
  };

  /// Restores wave progress from level or world JSON.
  factory FactoryWaveState.fromJson(Map<String, dynamic> json) =>
      FactoryWaveState(
        botQuota: json['botQuota'] as int,
        botsAssembled: json['botsAssembled'] as int? ?? 0,
        efficiency: (json['efficiency'] as num?)?.toDouble() ?? 100,
        combo: json['combo'] as int? ?? 0,
        scrap: json['scrap'] as int? ?? 0,
        ended: json['ended'] as bool? ?? false,
      );
}

/// A timed fault attached to the node or station that the player can repair.
class FactoryGlitch {
  /// Creates a glitch whose timer and drain are advanced by [FactoryGlitchSystem].
  FactoryGlitch({
    required this.kind,
    required this.remainingSeconds,
    this.efficiencyDrainPerSecond = 0,
  });

  /// Fault behavior used by routing and assembly.
  final FactoryGlitchKind kind;

  /// Seconds left before the unresolved fault expires.
  double remainingSeconds;

  /// Efficiency points removed per simulated second while active.
  final double efficiencyDrainPerSecond;

  /// Converts the active fault into world snapshot data.
  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'remainingSeconds': remainingSeconds,
    'efficiencyDrainPerSecond': efficiencyDrainPerSecond,
  };

  /// Restores an active fault from world or level JSON.
  factory FactoryGlitch.fromJson(Map<String, dynamic> json) => FactoryGlitch(
    kind: FactoryGlitchKind.values.byName(json['kind'] as String),
    remainingSeconds: (json['remainingSeconds'] as num).toDouble(),
    efficiencyDrainPerSecond:
        (json['efficiencyDrainPerSecond'] as num?)?.toDouble() ?? 0,
  );
}

/// Schedules seeded glitches across eligible track-node IDs.
class FactoryGlitchDirector {
  /// Creates a director that tries to spawn one glitch after each cooldown.
  FactoryGlitchDirector({
    required this.eligibleNodeIds,
    this.maxConcurrent = 1,
    this.cooldownSeconds = 12,
    this.glitchDurationSeconds = 8,
    this.efficiencyDrainPerSecond = 2,
    this.elapsedSeconds = 0,
    this.active = true,
  });

  /// Node IDs that may receive a dynamically scheduled glitch.
  final List<String> eligibleNodeIds;

  /// Upper bound on simultaneously active glitches in this world.
  final int maxConcurrent;

  /// Simulated time between spawn attempts.
  final double cooldownSeconds;

  /// Lifetime assigned to a newly spawned glitch.
  final double glitchDurationSeconds;

  /// Efficiency drain applied to each generated glitch.
  final double efficiencyDrainPerSecond;

  /// Simulated time accumulated toward the next attempt.
  double elapsedSeconds;

  /// Whether this director continues to schedule glitches.
  bool active;

  /// Converts scheduler state to JSON for deterministic save and replay.
  Map<String, dynamic> toJson() => {
    'eligibleNodeIds': eligibleNodeIds,
    'maxConcurrent': maxConcurrent,
    'cooldownSeconds': cooldownSeconds,
    'glitchDurationSeconds': glitchDurationSeconds,
    'efficiencyDrainPerSecond': efficiencyDrainPerSecond,
    'elapsedSeconds': elapsedSeconds,
    'active': active,
  };

  /// Restores a scheduler from level or world JSON.
  factory FactoryGlitchDirector.fromJson(Map<String, dynamic> json) =>
      FactoryGlitchDirector(
        eligibleNodeIds: (json['eligibleNodeIds'] as List).cast<String>(),
        maxConcurrent: json['maxConcurrent'] as int? ?? 1,
        cooldownSeconds: (json['cooldownSeconds'] as num?)?.toDouble() ?? 12,
        glitchDurationSeconds:
            (json['glitchDurationSeconds'] as num?)?.toDouble() ?? 8,
        efficiencyDrainPerSecond:
            (json['efficiencyDrainPerSecond'] as num?)?.toDouble() ?? 2,
        elapsedSeconds: (json['elapsedSeconds'] as num?)?.toDouble() ?? 0,
        active: json['active'] as bool? ?? true,
      );
}

/// Runs a recurring temporary speed and reward bonus during a wave.
class FactorySurgeDirector {
  /// Creates a repeating surge schedule; the first surge starts after [intervalSeconds].
  FactorySurgeDirector({
    this.intervalSeconds = 20,
    this.durationSeconds = 6,
    this.speedMultiplier = 1.5,
    this.scrapBonusPerBot = 5,
    double? secondsUntilSurge,
    this.remainingSeconds = 0,
    this.active = true,
  }) : secondsUntilSurge = secondsUntilSurge ?? intervalSeconds;

  /// Quiet time between the end of one surge and the next surge.
  final double intervalSeconds;

  /// Simulated lifetime of each surge.
  final double durationSeconds;

  /// Belt movement multiplier while the surge is active.
  final double speedMultiplier;

  /// Additional scrap paid for each robot completed during a surge.
  final int scrapBonusPerBot;

  /// Simulated time until the next surge begins.
  double secondsUntilSurge;

  /// Simulated time remaining in the current surge.
  double remainingSeconds;

  /// Whether future and current surges are enabled.
  bool active;

  /// Whether parts and stations currently receive surge effects.
  bool get isSurging => remainingSeconds > 0;

  /// Converts the surge schedule to JSON for world snapshots.
  Map<String, dynamic> toJson() => {
    'intervalSeconds': intervalSeconds,
    'durationSeconds': durationSeconds,
    'speedMultiplier': speedMultiplier,
    'scrapBonusPerBot': scrapBonusPerBot,
    'secondsUntilSurge': secondsUntilSurge,
    'remainingSeconds': remainingSeconds,
    'active': active,
  };

  /// Restores surge state from level or world JSON.
  factory FactorySurgeDirector.fromJson(Map<String, dynamic> json) =>
      FactorySurgeDirector(
        intervalSeconds: (json['intervalSeconds'] as num?)?.toDouble() ?? 20,
        durationSeconds: (json['durationSeconds'] as num?)?.toDouble() ?? 6,
        speedMultiplier: (json['speedMultiplier'] as num?)?.toDouble() ?? 1.5,
        scrapBonusPerBot: json['scrapBonusPerBot'] as int? ?? 5,
        secondsUntilSurge: (json['secondsUntilSurge'] as num?)?.toDouble(),
        remainingSeconds: (json['remainingSeconds'] as num?)?.toDouble() ?? 0,
        active: json['active'] as bool? ?? true,
      );
}

/// Validation schema for the serialized [FactoryTrackNode] component.
const factoryTrackNodeSchema = ComponentSchema('factoryTrackNode', [
  FieldSchema('nodeId', FieldType.string, required: true),
  FieldSchema(
    'kind',
    FieldType.enumeration,
    options: ['spawn', 'belt', 'switch', 'splitter', 'station', 'reject'],
    required: true,
  ),
  FieldSchema(
    'outgoingNodeIds',
    FieldType.list,
    items: FieldSchema('nodeId', FieldType.string),
    required: true,
  ),
  FieldSchema('travelSeconds', FieldType.double, min: 0, defaultValue: 0.5),
]);

/// Validation schema for the serialized [FactoryRouteSwitch] component.
const factoryRouteSwitchSchema = ComponentSchema('factoryRouteSwitch', [
  FieldSchema('routeIndex', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('lockSeconds', FieldType.double, min: 0, defaultValue: 0.18),
  FieldSchema(
    'lockRemainingSeconds',
    FieldType.double,
    min: 0,
    defaultValue: 0,
  ),
]);

/// Validation schema for the serialized [FactoryPart] component.
const factoryPartSchema = ComponentSchema('factoryPart', [
  FieldSchema('partKind', FieldType.string, required: true),
  FieldSchema('currentNodeId', FieldType.string, required: true),
  FieldSchema('edgeProgressSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('speedMultiplier', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('selectedNextNodeId', FieldType.string, optional: true),
]);

/// Validation schema for the serialized [FactoryPartSpawner] component.
const factoryPartSpawnerSchema = ComponentSchema('factoryPartSpawner', [
  FieldSchema(
    'partKinds',
    FieldType.list,
    items: FieldSchema('partKind', FieldType.string),
    required: true,
  ),
  FieldSchema('spawnNodeId', FieldType.string, required: true),
  FieldSchema('intervalSeconds', FieldType.double, min: 0, defaultValue: 1.5),
  FieldSchema('elapsedSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('nextPartIndex', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('active', FieldType.bool, defaultValue: true),
]);

/// Validation schema for the serialized [RobotAssemblyStation] component.
const robotAssemblyStationSchema = ComponentSchema('robotAssemblyStation', [
  FieldSchema('robotKind', FieldType.string, required: true),
  FieldSchema(
    'recipe',
    FieldType.object,
    values: FieldSchema('count', FieldType.int, min: 1),
    required: true,
  ),
  FieldSchema(
    'inventory',
    FieldType.object,
    values: FieldSchema('count', FieldType.int, min: 0),
    defaultValue: const <String, int>{},
  ),
  FieldSchema('assemblySeconds', FieldType.double, min: 0, defaultValue: 0.75),
  FieldSchema(
    'assemblyProgressSeconds',
    FieldType.double,
    min: 0,
    defaultValue: 0,
  ),
  FieldSchema('scrapPerBot', FieldType.int, min: 0, defaultValue: 10),
  FieldSchema('botsCompleted', FieldType.int, min: 0, defaultValue: 0),
]);

/// Validation schema for the serialized [FactoryWaveState] component.
const factoryWaveStateSchema = ComponentSchema('factoryWaveState', [
  FieldSchema('botQuota', FieldType.int, min: 1, required: true),
  FieldSchema('botsAssembled', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema(
    'efficiency',
    FieldType.double,
    min: 0,
    max: 100,
    defaultValue: 100,
  ),
  FieldSchema('combo', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('scrap', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('ended', FieldType.bool, defaultValue: false),
]);

/// Validation schema for serialized active [FactoryGlitch] components.
const factoryGlitchSchema = ComponentSchema('factoryGlitch', [
  FieldSchema(
    'kind',
    FieldType.enumeration,
    options: ['jammedRoller', 'sparkingWire', 'overheatedBot'],
    required: true,
  ),
  FieldSchema('remainingSeconds', FieldType.double, min: 0, required: true),
  FieldSchema(
    'efficiencyDrainPerSecond',
    FieldType.double,
    min: 0,
    defaultValue: 0,
  ),
]);

/// Validation schema for the deterministic [FactoryGlitchDirector].
const factoryGlitchDirectorSchema = ComponentSchema('factoryGlitchDirector', [
  FieldSchema(
    'eligibleNodeIds',
    FieldType.list,
    items: FieldSchema('nodeId', FieldType.string),
    required: true,
  ),
  FieldSchema('maxConcurrent', FieldType.int, min: 0, defaultValue: 1),
  FieldSchema('cooldownSeconds', FieldType.double, min: 0, defaultValue: 12),
  FieldSchema(
    'glitchDurationSeconds',
    FieldType.double,
    min: 0,
    defaultValue: 8,
  ),
  FieldSchema(
    'efficiencyDrainPerSecond',
    FieldType.double,
    min: 0,
    defaultValue: 2,
  ),
  FieldSchema('elapsedSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('active', FieldType.bool, defaultValue: true),
]);

/// Validation schema for serialized [FactorySurgeDirector] state.
const factorySurgeDirectorSchema = ComponentSchema('factorySurgeDirector', [
  FieldSchema('intervalSeconds', FieldType.double, min: 0, defaultValue: 20),
  FieldSchema('durationSeconds', FieldType.double, min: 0, defaultValue: 6),
  FieldSchema('speedMultiplier', FieldType.double, min: 0, defaultValue: 1.5),
  FieldSchema('scrapBonusPerBot', FieldType.int, min: 0, defaultValue: 5),
  FieldSchema('secondsUntilSurge', FieldType.double, min: 0, defaultValue: 20),
  FieldSchema('remainingSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('active', FieldType.bool, defaultValue: true),
]);

/// Validation schema for persistent [FactoryUpgradeProgression] state.
const factoryUpgradeProgressionSchema = ComponentSchema(
  'factoryUpgradeProgression',
  [
    FieldSchema('scrapBalance', FieldType.int, min: 0, defaultValue: 0),
    FieldSchema(
      'levels',
      FieldType.object,
      values: FieldSchema('level', FieldType.int, min: 0),
      defaultValue: const <String, int>{},
    ),
  ],
);

/// Registers factory-puzzle components so level files and world snapshots can load them.
void registerFactoryPuzzleComponents(World world) {
  world.components.register<FactoryTrackNode>(
    'factoryTrackNode',
    (value) => value.toJson(),
    FactoryTrackNode.fromJson,
    schema: factoryTrackNodeSchema,
  );
  world.components.register<FactoryRouteSwitch>(
    'factoryRouteSwitch',
    (value) => value.toJson(),
    FactoryRouteSwitch.fromJson,
    schema: factoryRouteSwitchSchema,
  );
  world.components.register<FactoryPart>(
    'factoryPart',
    (value) => value.toJson(),
    FactoryPart.fromJson,
    schema: factoryPartSchema,
  );
  world.components.register<FactoryPartSpawner>(
    'factoryPartSpawner',
    (value) => value.toJson(),
    FactoryPartSpawner.fromJson,
    schema: factoryPartSpawnerSchema,
  );
  world.components.register<RobotAssemblyStation>(
    'robotAssemblyStation',
    (value) => value.toJson(),
    RobotAssemblyStation.fromJson,
    schema: robotAssemblyStationSchema,
  );
  world.components.register<FactoryWaveState>(
    'factoryWaveState',
    (value) => value.toJson(),
    FactoryWaveState.fromJson,
    schema: factoryWaveStateSchema,
  );
  world.components.register<FactoryGlitch>(
    'factoryGlitch',
    (value) => value.toJson(),
    FactoryGlitch.fromJson,
    schema: factoryGlitchSchema,
  );
  world.components.register<FactoryGlitchDirector>(
    'factoryGlitchDirector',
    (value) => value.toJson(),
    FactoryGlitchDirector.fromJson,
    schema: factoryGlitchDirectorSchema,
  );
  world.components.register<FactorySurgeDirector>(
    'factorySurgeDirector',
    (value) => value.toJson(),
    FactorySurgeDirector.fromJson,
    schema: factorySurgeDirectorSchema,
  );
  world.components.register<FactoryUpgradeProgression>(
    'factoryUpgradeProgression',
    (value) => value.toJson(),
    FactoryUpgradeProgression.fromJson,
    schema: factoryUpgradeProgressionSchema,
  );
}

/// Signals that a player-facing route switch accepted a tap.
class FactorySwitchFlippedEvent {
  /// Creates a notification with the selected destination and switch entity.
  const FactorySwitchFlippedEvent(
    this.switchEntity,
    this.routeIndex,
    this.destinationNodeId,
  );

  /// Entity carrying the selected switch state.
  final EntityId switchEntity;

  /// Newly selected outgoing route index.
  final int routeIndex;

  /// Node ID selected by the switch.
  final String destinationNodeId;
}

/// Signals that a part reached a robot station and entered its ingredient buffer.
class FactoryPartDeliveredEvent {
  /// Creates a station delivery notification.
  const FactoryPartDeliveredEvent(
    this.partEntity,
    this.stationEntity,
    this.partKind,
  );

  /// Entity of the delivered part.
  final EntityId partEntity;

  /// Station entity that accepted the part.
  final EntityId stationEntity;

  /// Content ID of the delivered part kind.
  final String partKind;
}

/// Signals that the wave director created the next part from its spawn plan.
class FactoryPartSpawnedEvent {
  /// Creates a spawn notification for the new part entity.
  const FactoryPartSpawnedEvent(this.partEntity, this.partKind);

  /// Entity created for the part.
  final EntityId partEntity;

  /// Content ID of the spawned part kind.
  final String partKind;
}

/// Signals that a part could not be used by its destination station.
class FactoryPartMisroutedEvent {
  /// Creates a misroute notification.
  const FactoryPartMisroutedEvent(
    this.partEntity,
    this.stationEntity,
    this.partKind,
  );

  /// Entity of the misrouted part.
  final EntityId partEntity;

  /// Station that rejected the ingredient.
  final EntityId stationEntity;

  /// Content ID of the rejected part kind.
  final String partKind;
}

/// Signals that a part reached the reject chute.
class FactoryPartRejectedEvent {
  /// Creates a reject-chute notification.
  const FactoryPartRejectedEvent(this.partEntity, this.partKind);

  /// Entity of the rejected part.
  final EntityId partEntity;

  /// Content ID of the rejected part kind.
  final String partKind;
}

/// Signals that a robot recipe completed at a station.
class FactoryBotAssembledEvent {
  /// Creates a robot-completion notification.
  const FactoryBotAssembledEvent(
    this.stationEntity,
    this.robotKind,
    this.scrap,
    this.combo,
  );

  /// Entity of the station that built the robot.
  final EntityId stationEntity;

  /// Content ID of the completed robot design.
  final String robotKind;

  /// Scrap credited for this robot.
  final int scrap;

  /// Combo count after this completion.
  final int combo;
}

/// Signals that a wave completed its quota or ran out of workshop efficiency.
class FactoryWaveEndedEvent {
  /// Creates a wave result notification.
  const FactoryWaveEndedEvent(
    this.cleared,
    this.botsAssembled,
    this.efficiency,
    this.scrap,
  );

  /// Whether the robot quota was met.
  final bool cleared;

  /// Robots completed before the wave ended.
  final int botsAssembled;

  /// Final workshop efficiency.
  final double efficiency;

  /// Scrap credited during the wave.
  final int scrap;
}

/// Signals that a glitch director placed a fault on a track node or station.
class FactoryGlitchSpawnedEvent {
  /// Creates a notification for a newly active fault.
  const FactoryGlitchSpawnedEvent(this.entity, this.kind, this.durationSeconds);

  /// Entity that carries the active glitch component.
  final EntityId entity;

  /// Fault type that the game should present to the player.
  final FactoryGlitchKind kind;

  /// Initial repair time in simulated seconds.
  final double durationSeconds;
}

/// Signals that a player repaired a fault before its timer expired.
class FactoryGlitchResolvedEvent {
  /// Creates a repair notification.
  const FactoryGlitchResolvedEvent(this.entity, this.kind);

  /// Repaired node or station entity.
  final EntityId entity;

  /// Fault type that was repaired.
  final FactoryGlitchKind kind;
}

/// Signals that an unresolved glitch exhausted its timer.
class FactoryGlitchExpiredEvent {
  /// Creates an expiration notification.
  const FactoryGlitchExpiredEvent(this.entity, this.kind);

  /// Node or station entity where the fault expired.
  final EntityId entity;

  /// Fault type that expired.
  final FactoryGlitchKind kind;
}

/// Signals the start or end of a temporary factory surge.
class FactorySurgeEvent {
  /// Creates a surge state notification.
  const FactorySurgeEvent(this.started, this.speedMultiplier);

  /// Whether the surge has started; `false` means it ended.
  final bool started;

  /// Belt speed multiplier while the surge is active.
  final double speedMultiplier;
}

/// Signals that an upgrade level was purchased with workshop scrap.
class FactoryUpgradePurchasedEvent {
  /// Creates an upgrade purchase notification.
  const FactoryUpgradePurchasedEvent(this.kind, this.level, this.scrapCost);

  /// Upgrade that changed.
  final FactoryUpgradeKind kind;

  /// New purchased level.
  final int level;

  /// Scrap spent for this level.
  final int scrapCost;
}

/// Advances switch input locks before route selection in each simulation tick.
class FactorySwitchSystem implements System {
  /// Creates the route-switch cooldown system.
  const FactorySwitchSystem();

  @override
  String get name => 'factorySwitches';

  @override
  void update(World world, double dt) {
    for (final (_, routeSwitch) in world.query<FactoryRouteSwitch>()) {
      routeSwitch.lockRemainingSeconds = (routeSwitch.lockRemainingSeconds - dt)
          .clamp(0, double.infinity)
          .toDouble();
    }
  }
}

/// Advances glitch timers, applies efficiency drain, and schedules new faults.
class FactoryGlitchSystem implements System {
  /// Creates the deterministic fault timer and director system.
  const FactoryGlitchSystem();

  @override
  String get name => 'factoryGlitches';

  @override
  void update(World world, double dt) {
    final wave = _firstWave(world);
    final expired = <(EntityId, FactoryGlitchKind)>[];
    for (final (entity, glitch) in world.query<FactoryGlitch>()) {
      final activeSeconds = dt.clamp(0, glitch.remainingSeconds).toDouble();
      glitch.remainingSeconds = (glitch.remainingSeconds - dt)
          .clamp(0, double.infinity)
          .toDouble();
      if (wave != null && !wave.ended && activeSeconds > 0) {
        wave.efficiency =
            (wave.efficiency - glitch.efficiencyDrainPerSecond * activeSeconds)
                .clamp(0, 100)
                .toDouble();
      }
      if (glitch.remainingSeconds == 0) expired.add((entity, glitch.kind));
    }
    for (final (entity, kind) in expired) {
      world.componentsOf<FactoryGlitch>().remove(entity);
      world.events.emit(FactoryGlitchExpiredEvent(entity, kind));
    }
    _failIfNeeded(world, wave);

    for (final (_, director) in world.query<FactoryGlitchDirector>()) {
      if (!director.active || director.eligibleNodeIds.isEmpty) continue;
      director.elapsedSeconds += dt;
      if (director.elapsedSeconds < director.cooldownSeconds) continue;
      director.elapsedSeconds = 0;
      var activeCount = 0;
      final occupied = <EntityId>{};
      for (final (entity, _) in world.query<FactoryGlitch>()) {
        activeCount++;
        occupied.add(entity);
      }
      if (activeCount >= director.maxConcurrent || wave?.ended == true)
        continue;
      final eligible = <EntityId>[];
      for (final (entity, node) in world.query<FactoryTrackNode>()) {
        if (director.eligibleNodeIds.contains(node.nodeId) &&
            !occupied.contains(entity)) {
          eligible.add(entity);
        }
      }
      if (eligible.isEmpty) continue;
      final entity = eligible[world.random.nextInt(eligible.length)];
      final kind = FactoryGlitchKind
          .values[world.random.nextInt(FactoryGlitchKind.values.length)];
      final duration =
          director.glitchDurationSeconds *
          (1 +
              factoryUpgradeDefinitions[FactoryUpgradeKind.glitchTolerance]!
                      .effectPerLevel *
                  _upgradeLevel(world, FactoryUpgradeKind.glitchTolerance));
      world.componentsOf<FactoryGlitch>().set(
        entity,
        FactoryGlitch(
          kind: kind,
          remainingSeconds: duration,
          efficiencyDrainPerSecond: director.efficiencyDrainPerSecond,
        ),
      );
      world.events.emit(FactoryGlitchSpawnedEvent(entity, kind, duration));
    }
  }
}

/// Starts recurring surge windows and expires their temporary effects.
class FactorySurgeSystem implements System {
  /// Creates the simulated-time surge scheduler.
  const FactorySurgeSystem();

  @override
  String get name => 'factorySurges';

  @override
  void update(World world, double dt) {
    for (final (_, surge) in world.query<FactorySurgeDirector>()) {
      if (!surge.active) {
        if (surge.isSurging) {
          surge.remainingSeconds = 0;
          world.events.emit(FactorySurgeEvent(false, surge.speedMultiplier));
        }
        continue;
      }
      if (surge.isSurging) {
        surge.remainingSeconds = (surge.remainingSeconds - dt)
            .clamp(0, double.infinity)
            .toDouble();
        if (!surge.isSurging) {
          surge.secondsUntilSurge = surge.intervalSeconds;
          world.events.emit(FactorySurgeEvent(false, surge.speedMultiplier));
        }
      } else {
        surge.secondsUntilSurge = (surge.secondsUntilSurge - dt)
            .clamp(0, double.infinity)
            .toDouble();
        if (surge.secondsUntilSurge == 0) {
          surge.remainingSeconds = surge.durationSeconds;
          world.events.emit(FactorySurgeEvent(true, surge.speedMultiplier));
        }
      }
    }
  }
}

/// Spawns the next scheduled part at a registered track node.
class FactoryPartSpawnerSystem implements System {
  /// Creates the deterministic part-spawn scheduler.
  const FactoryPartSpawnerSystem();

  @override
  String get name => 'factoryPartSpawner';

  @override
  void update(World world, double dt) {
    final nodePositions = <String, Position>{};
    for (final (_, node, position)
        in world.query2<FactoryTrackNode, Position>()) {
      nodePositions[node.nodeId] = position;
    }
    for (final (_, spawner) in world.query<FactoryPartSpawner>()) {
      if (!spawner.active || spawner.nextPartIndex >= spawner.partKinds.length)
        continue;
      spawner.elapsedSeconds += dt;
      if (spawner.elapsedSeconds < spawner.intervalSeconds &&
          spawner.nextPartIndex > 0)
        continue;
      final position = nodePositions[spawner.spawnNodeId];
      if (position == null) continue;
      final partKind = spawner.partKinds[spawner.nextPartIndex++];
      spawner.elapsedSeconds = 0;
      final partEntity = world.spawnWith([
        Position(position.x, position.y),
        FactoryPart(partKind: partKind, currentNodeId: spawner.spawnNodeId),
      ]);
      world.events.emit(FactoryPartSpawnedEvent(partEntity, partKind));
      if (spawner.nextPartIndex >= spawner.partKinds.length)
        spawner.active = false;
    }
  }
}

/// Advances parts through directed nodes and delivers or rejects them at endpoints.
class FactoryPartRoutingSystem implements System {
  /// Creates the deterministic part-routing system.
  const FactoryPartRoutingSystem();

  @override
  String get name => 'factoryPartRouting';

  @override
  void update(World world, double dt) {
    final nodes = <String, (EntityId, FactoryTrackNode, Position)>{};
    for (final (id, node, position)
        in world.query2<FactoryTrackNode, Position>()) {
      nodes[node.nodeId] = (id, node, position);
    }
    final wave = _firstWave(world);

    for (final (partId, part, position)
        in world.query2<FactoryPart, Position>()) {
      final current = nodes[part.currentNodeId];
      if (current == null || wave?.ended == true) continue;
      final (nodeEntity, node, nodePosition) = current;

      if (node.kind == FactoryNodeKind.station) {
        final station = world.componentsOf<RobotAssemblyStation>().get(
          nodeEntity,
        );
        if (station != null && station.recipe.containsKey(part.partKind)) {
          station.inventory[part.partKind] =
              (station.inventory[part.partKind] ?? 0) + 1;
          world.events.emit(
            FactoryPartDeliveredEvent(partId, nodeEntity, part.partKind),
          );
        } else {
          if (wave != null) {
            wave.efficiency = (wave.efficiency - 8).clamp(0, 100).toDouble();
            wave.combo = 0;
          }
          world.events.emit(
            FactoryPartMisroutedEvent(partId, nodeEntity, part.partKind),
          );
          _failIfNeeded(world, wave);
        }
        world.commands.destroy(partId);
        continue;
      }
      if (node.kind == FactoryNodeKind.reject) {
        world.events.emit(FactoryPartRejectedEvent(partId, part.partKind));
        world.commands.destroy(partId);
        continue;
      }
      if (node.outgoingNodeIds.isEmpty) continue;

      final glitch = world.componentsOf<FactoryGlitch>().get(nodeEntity);
      if (glitch?.kind == FactoryGlitchKind.jammedRoller) continue;

      final surge = _firstSurge(world);
      final surgeSpeed = surge?.isSurging == true
          ? surge!.speedMultiplier
          : 1.0;
      part.edgeProgressSeconds += dt * part.speedMultiplier * surgeSpeed;
      part.selectedNextNodeId ??=
          node.outgoingNodeIds[_routeIndex(world, nodeEntity, node)];
      final destinationId = part.selectedNextNodeId!;
      final destination = nodes[destinationId];
      if (destination == null) continue;
      final progress = node.travelSeconds <= 0
          ? 1.0
          : (part.edgeProgressSeconds / node.travelSeconds).clamp(0, 1);
      position.x =
          nodePosition.x + (destination.$3.x - nodePosition.x) * progress;
      position.y =
          nodePosition.y + (destination.$3.y - nodePosition.y) * progress;

      if (part.edgeProgressSeconds >= node.travelSeconds) {
        part.currentNodeId = destinationId;
        part.edgeProgressSeconds = 0;
        part.selectedNextNodeId = null;
        position.x = destination.$3.x;
        position.y = destination.$3.y;
      }
    }
  }

  int _routeIndex(World world, EntityId nodeEntity, FactoryTrackNode node) {
    if (node.kind == FactoryNodeKind.routeSwitch) {
      return (world
                  .componentsOf<FactoryRouteSwitch>()
                  .get(nodeEntity)
                  ?.routeIndex ??
              0)
          .clamp(0, node.outgoingNodeIds.length - 1)
          .toInt();
    }
    if (node.kind == FactoryNodeKind.splitter)
      return world.random.nextInt(node.outgoingNodeIds.length);
    return 0;
  }
}

/// Buffers station ingredients, completes recipes, and updates wave scoring.
class RobotAssemblySystem implements System {
  /// Creates the recipe assembly system.
  const RobotAssemblySystem();

  @override
  String get name => 'robotAssembly';

  @override
  void update(World world, double dt) {
    final wave = _firstWave(world);
    if (wave == null || wave.ended) return;

    for (final (stationId, station) in world.query<RobotAssemblyStation>()) {
      if (world.componentsOf<FactoryGlitch>().get(stationId)?.kind ==
          FactoryGlitchKind.overheatedBot) {
        continue;
      }
      if (!_recipeReady(station)) continue;
      station.assemblyProgressSeconds += dt;
      if (station.assemblyProgressSeconds < station.assemblySeconds) continue;
      for (final entry in station.recipe.entries) {
        station.inventory[entry.key] =
            (station.inventory[entry.key] ?? 0) - entry.value;
      }
      station.assemblyProgressSeconds = 0;
      station.botsCompleted++;
      wave.botsAssembled++;
      wave.combo++;
      final surge = _firstSurge(world);
      final surgeBonus = surge?.isSurging == true
          ? surge!.scrapBonusPerBot +
                factoryUpgradeDefinitions[FactoryUpgradeKind.surgeBonus]!
                        .effectPerLevel
                        .round() *
                    _upgradeLevel(world, FactoryUpgradeKind.surgeBonus)
          : 0;
      final scrap = station.scrapPerBot * (1 + (wave.combo ~/ 3)) + surgeBonus;
      wave.scrap += scrap;
      final progression = _firstUpgradeProgression(world);
      if (progression != null) progression.scrapBalance += scrap;
      wave.efficiency = (wave.efficiency + 4).clamp(0, 100).toDouble();
      world.events.emit(
        FactoryBotAssembledEvent(
          stationId,
          station.robotKind,
          scrap,
          wave.combo,
        ),
      );
      if (wave.botsAssembled >= wave.botQuota) {
        wave.ended = true;
        world.events.emit(
          FactoryWaveEndedEvent(
            true,
            wave.botsAssembled,
            wave.efficiency,
            wave.scrap,
          ),
        );
        return;
      }
    }
  }
}

/// Flips a switch entity on tap and emits the route selected by the player.
bool flipFactoryRouteSwitch(World world, EntityId switchEntity) {
  final node = world.componentsOf<FactoryTrackNode>().get(switchEntity);
  final routeSwitch = world.componentsOf<FactoryRouteSwitch>().get(
    switchEntity,
  );
  if (node == null ||
      routeSwitch == null ||
      node.outgoingNodeIds.length < 2 ||
      routeSwitch.lockRemainingSeconds > 0) {
    return false;
  }
  routeSwitch.routeIndex =
      (routeSwitch.routeIndex + 1) % node.outgoingNodeIds.length;
  var snapMultiplier = 1.0;
  for (
    var level = 0;
    level < _upgradeLevel(world, FactoryUpgradeKind.switchSnapSpeed);
    level++
  ) {
    snapMultiplier *=
        1 -
        factoryUpgradeDefinitions[FactoryUpgradeKind.switchSnapSpeed]!
            .effectPerLevel;
  }
  routeSwitch.lockRemainingSeconds = (routeSwitch.lockSeconds * snapMultiplier)
      .clamp(0.03, double.infinity)
      .toDouble();
  world.events.emit(
    FactorySwitchFlippedEvent(
      switchEntity,
      routeSwitch.routeIndex,
      node.outgoingNodeIds[routeSwitch.routeIndex],
    ),
  );
  return true;
}

/// Repairs a glitch immediately, restoring workshop efficiency and emitting an event.
bool resolveFactoryGlitch(World world, EntityId glitchEntity) {
  final glitch = world.componentsOf<FactoryGlitch>().get(glitchEntity);
  if (glitch == null) return false;
  world.componentsOf<FactoryGlitch>().remove(glitchEntity);
  final wave = _firstWave(world);
  if (wave != null && !wave.ended) {
    wave.efficiency = (wave.efficiency + 6).clamp(0, 100).toDouble();
  }
  world.events.emit(FactoryGlitchResolvedEvent(glitchEntity, glitch.kind));
  return true;
}

/// Returns the escalating scrap price for the next level of [kind].
int factoryUpgradeCost(FactoryUpgradeKind kind, int currentLevel) {
  final baseCost = factoryUpgradeDefinitions[kind]!.baseCost;
  if (currentLevel >= 53) return 9007199254740991;
  final cost = baseCost * (1 << currentLevel.clamp(0, 52).toInt());
  return cost > 9007199254740991 ? 9007199254740991 : cost;
}

/// Purchases an upgrade only between waves and applies it to active systems.
bool purchaseFactoryUpgrade(
  World world,
  EntityId progressionEntity,
  FactoryUpgradeKind kind,
) {
  final progression = world.componentsOf<FactoryUpgradeProgression>().get(
    progressionEntity,
  );
  if (progression == null) return false;
  for (final (_, wave) in world.query<FactoryWaveState>()) {
    if (!wave.ended) return false;
  }

  final currentLevel = progression.levels[kind.name] ?? 0;
  final cost = factoryUpgradeCost(kind, currentLevel);
  if (progression.scrapBalance < cost) return false;

  progression.scrapBalance -= cost;
  final nextLevel = currentLevel + 1;
  progression.levels[kind.name] = nextLevel;
  world.events.emit(FactoryUpgradePurchasedEvent(kind, nextLevel, cost));
  return true;
}

FactoryWaveState? _firstWave(World world) {
  for (final (_, state) in world.query<FactoryWaveState>()) {
    return state;
  }
  return null;
}

FactorySurgeDirector? _firstSurge(World world) {
  for (final (_, surge) in world.query<FactorySurgeDirector>()) {
    return surge;
  }
  return null;
}

FactoryUpgradeProgression? _firstUpgradeProgression(World world) {
  for (final (_, progression) in world.query<FactoryUpgradeProgression>()) {
    return progression;
  }
  return null;
}

int _upgradeLevel(World world, FactoryUpgradeKind kind) =>
    (_firstUpgradeProgression(world)?.levels[kind.name] ?? 0)
        .clamp(0, 52)
        .toInt();

bool _recipeReady(RobotAssemblyStation station) => station.recipe.entries.every(
  (entry) => (station.inventory[entry.key] ?? 0) >= entry.value,
);

void _failIfNeeded(World world, FactoryWaveState? wave) {
  if (wave == null || wave.ended || wave.efficiency > 0) return;
  wave.ended = true;
  world.events.emit(
    FactoryWaveEndedEvent(
      false,
      wave.botsAssembled,
      wave.efficiency,
      wave.scrap,
    ),
  );
}
