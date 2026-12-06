import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_core/schemas.dart';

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

      part.edgeProgressSeconds += dt * part.speedMultiplier;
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
      final scrap = station.scrapPerBot * (1 + (wave.combo ~/ 3));
      wave.scrap += scrap;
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
  routeSwitch.lockRemainingSeconds = routeSwitch.lockSeconds;
  world.events.emit(
    FactorySwitchFlippedEvent(
      switchEntity,
      routeSwitch.routeIndex,
      node.outgoingNodeIds[routeSwitch.routeIndex],
    ),
  );
  return true;
}

FactoryWaveState? _firstWave(World world) {
  for (final (_, state) in world.query<FactoryWaveState>()) {
    return state;
  }
  return null;
}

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
