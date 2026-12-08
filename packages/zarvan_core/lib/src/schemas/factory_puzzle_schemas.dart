import 'field_schema.dart';

/// Validation schema for the serialized `factoryTrackNode` component.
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

/// Validation schema for the serialized `factoryRouteSwitch` component.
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

/// Validation schema for the serialized `factoryPart` component.
const factoryPartSchema = ComponentSchema('factoryPart', [
  FieldSchema('partKind', FieldType.string, required: true),
  FieldSchema('currentNodeId', FieldType.string, required: true),
  FieldSchema('edgeProgressSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('speedMultiplier', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('selectedNextNodeId', FieldType.string, optional: true),
]);

/// Validation schema for the serialized `factoryPartSpawner` component.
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

/// Validation schema for the serialized `robotAssemblyStation` component.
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

/// Validation schema for the serialized `factoryWaveState` component.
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

/// Validation schema for serialized active `factoryGlitch` components.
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

/// Validation schema for the deterministic `factoryGlitchDirector` component.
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

/// Validation schema for serialized `factorySurgeDirector` state.
const factorySurgeDirectorSchema = ComponentSchema('factorySurgeDirector', [
  FieldSchema('intervalSeconds', FieldType.double, min: 0, defaultValue: 20),
  FieldSchema('durationSeconds', FieldType.double, min: 0, defaultValue: 6),
  FieldSchema('speedMultiplier', FieldType.double, min: 0, defaultValue: 1.5),
  FieldSchema('scrapBonusPerBot', FieldType.int, min: 0, defaultValue: 5),
  FieldSchema('secondsUntilSurge', FieldType.double, min: 0, defaultValue: 20),
  FieldSchema('remainingSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('active', FieldType.bool, defaultValue: true),
]);

/// Validation schema for persistent `factoryUpgradeProgression` state.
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
