import 'field_schema.dart';

// Schemas for components registered by zarvan_core. The field lists are data
// the studio and CLI read; each must match its component's toJson keys (see
// the drift tests in zarvan_core).

const _stringItem = FieldSchema('item', FieldType.string);
const _intItem = FieldSchema('item', FieldType.int);
const _intMapValue = FieldSchema('value', FieldType.int);
const _doubleMapValue = FieldSchema('value', FieldType.double);
const _stringMapValue = FieldSchema('value', FieldType.string);
const _intListMapValue = FieldSchema('value', FieldType.list, items: _intItem);
const _objectMapValue = FieldSchema('value', FieldType.object);

const _statusEffectFields = [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('turns', FieldType.int, defaultValue: 1),
  FieldSchema('attack', FieldType.int, defaultValue: 0),
  FieldSchema('defense', FieldType.int, defaultValue: 0),
];

const _dialogueChoiceFields = [
  FieldSchema('textKey', FieldType.string, required: true),
  FieldSchema('conditionEventFlag', FieldType.string, optional: true),
  FieldSchema('conditionInventory', FieldType.string, optional: true),
  FieldSchema('conditionExpression', FieldType.string, optional: true),
  FieldSchema('nextNodeId', FieldType.string, optional: true),
  FieldSchema('onSelectAudioKey', FieldType.string, optional: true),
  FieldSchema('portrait', FieldType.string, optional: true),
];

const _dialogueNodeFields = [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('textKey', FieldType.string, required: true),
  FieldSchema('speaker', FieldType.string, optional: true),
  FieldSchema('portrait', FieldType.string, optional: true),
  FieldSchema('portraitAtlasId', FieldType.string, optional: true),
  FieldSchema('portraitRegion', FieldType.string, optional: true),
  FieldSchema('audioKey', FieldType.string, optional: true),
  FieldSchema(
    'localizedAudioKeys',
    FieldType.object,
    optional: true,
    values: _stringMapValue,
  ),
  FieldSchema('typewriterDuration', FieldType.double),
  FieldSchema('typewriterSpeed', FieldType.double, defaultValue: 1),
  FieldSchema('skippable', FieldType.bool, defaultValue: true),
  FieldSchema('autoAdvance', FieldType.bool, defaultValue: false),
  FieldSchema('autoAdvanceDelay', FieldType.double, defaultValue: 1),
  FieldSchema(
    'choices',
    FieldType.list,
    required: true,
    items: FieldSchema(
      'choice',
      FieldType.object,
      properties: _dialogueChoiceFields,
    ),
  ),
];

const positionSchema = ComponentSchema('position', [
  FieldSchema('x', FieldType.double, required: true, defaultValue: 0),
  FieldSchema('y', FieldType.double, required: true, defaultValue: 0),
]);

const velocitySchema = ComponentSchema('velocity', [
  FieldSchema('x', FieldType.double, required: true, defaultValue: 0),
  FieldSchema('y', FieldType.double, required: true, defaultValue: 0),
]);

const colliderSchema = ComponentSchema('collider', [
  FieldSchema('radius', FieldType.double, required: true, min: 0),
  FieldSchema('blocksLight', FieldType.bool, defaultValue: false),
  FieldSchema('pushable', FieldType.bool, defaultValue: true),
  FieldSchema('collisionGroup', FieldType.int, defaultValue: 1),
  FieldSchema('collisionMask', FieldType.int, defaultValue: -1),
]);

const aiStateSchema = ComponentSchema('aiState', [
  FieldSchema('behaviorId', FieldType.string, required: true),
  FieldSchema('memory', FieldType.object, optional: true),
]);

const buttonSchema = ComponentSchema('button', [
  FieldSchema('actionId', FieldType.string, required: true),
]);

const buttonHitBoxSchema = ComponentSchema('buttonHitBox', [
  FieldSchema('width', FieldType.double, required: true, min: 0),
  FieldSchema('height', FieldType.double, required: true, min: 0),
]);

const roomExitSchema = ComponentSchema('roomExit', [
  FieldSchema('targetSceneId', FieldType.string, required: true),
  FieldSchema('spawnPoint', FieldType.string, required: true),
]);

const tileMapSchema = ComponentSchema('tileMap', [
  FieldSchema('cols', FieldType.int, required: true, min: 1),
  FieldSchema('rows', FieldType.int, required: true, min: 1),
  FieldSchema('tileWidth', FieldType.double, required: true, min: 0),
  FieldSchema('tileHeight', FieldType.double, required: true, min: 0),
  FieldSchema(
    'tiles',
    FieldType.list,
    required: true,
    items: _intItem,
    lengthEqualsProductOf: ['cols', 'rows'],
  ),
  FieldSchema('solidTileIds', FieldType.list, items: _intItem),
  FieldSchema('oneWayTileIds', FieldType.list, items: _intItem),
  FieldSchema('slopeUpRightTileIds', FieldType.list, items: _intItem),
  FieldSchema('slopeUpLeftTileIds', FieldType.list, items: _intItem),
  FieldSchema('ladderTileIds', FieldType.list, items: _intItem),
  FieldSchema(
    'conveyorSpeedByTileId',
    FieldType.object,
    values: _doubleMapValue,
  ),
  FieldSchema('frictionByTileId', FieldType.object, values: _doubleMapValue),
  FieldSchema('atlasId', FieldType.string, optional: true),
  FieldSchema('regionByTileId', FieldType.object, values: _stringMapValue),
  FieldSchema('zIndex', FieldType.int, defaultValue: 0),
  FieldSchema(
    'backgroundTiles',
    FieldType.list,
    optional: true,
    items: _intItem,
    lengthEqualsProductOf: ['cols', 'rows'],
  ),
  FieldSchema(
    'foregroundTiles',
    FieldType.list,
    optional: true,
    items: _intItem,
    lengthEqualsProductOf: ['cols', 'rows'],
  ),
  FieldSchema(
    'tileAnimations',
    FieldType.object,
    optional: true,
    values: _intListMapValue,
  ),
  FieldSchema('tileAnimationFps', FieldType.double, min: 0, defaultValue: 6),
  FieldSchema(
    'collisionGroups',
    FieldType.object,
    optional: true,
    values: _intMapValue,
  ),
]);

const particleSchema = ComponentSchema('particle', [
  FieldSchema('age', FieldType.double, min: 0),
  FieldSchema('lifetime', FieldType.double, required: true, min: 0),
  FieldSchema('startScale', FieldType.double, min: 0),
  FieldSchema('endScale', FieldType.double, min: 0),
  FieldSchema('startAlpha', FieldType.double, min: 0, max: 1),
  FieldSchema('endAlpha', FieldType.double, min: 0, max: 1),
  FieldSchema('colorArgb', FieldType.int),
  FieldSchema('zIndex', FieldType.int),
  FieldSchema('followEmitter', FieldType.bool),
  FieldSchema('emitterEntityId', FieldType.int, optional: true),
]);

const particleEmitterSchema = ComponentSchema('particleEmitter', [
  FieldSchema('rate', FieldType.double, min: 0),
  FieldSchema('burstCount', FieldType.int, min: 0),
  FieldSchema('speedMin', FieldType.double, min: 0),
  FieldSchema('speedMax', FieldType.double, min: 0),
  FieldSchema('angleMin', FieldType.double),
  FieldSchema('angleMax', FieldType.double),
  FieldSchema('lifetimeMin', FieldType.double, min: 0),
  FieldSchema('lifetimeMax', FieldType.double, min: 0),
  FieldSchema('startScale', FieldType.double, min: 0),
  FieldSchema('endScale', FieldType.double, min: 0),
  FieldSchema('startAlpha', FieldType.double, min: 0, max: 1),
  FieldSchema('endAlpha', FieldType.double, min: 0, max: 1),
  FieldSchema('colorArgb', FieldType.int),
  FieldSchema('zIndex', FieldType.int),
  FieldSchema(
    'emissionShape',
    FieldType.enumeration,
    options: ['point', 'circle', 'rect', 'edge'],
    defaultValue: 'point',
  ),
  FieldSchema('emissionRadius', FieldType.double, min: 0),
  FieldSchema('emissionHalfWidth', FieldType.double, min: 0),
  FieldSchema('emissionHalfHeight', FieldType.double, min: 0),
  FieldSchema('edgeStartX', FieldType.double),
  FieldSchema('edgeStartY', FieldType.double),
  FieldSchema('edgeEndX', FieldType.double),
  FieldSchema('edgeEndY', FieldType.double),
  FieldSchema('followEmitter', FieldType.bool),
  FieldSchema('accumulator', FieldType.double, min: 0),
]);

const tweenSchema = ComponentSchema('tween', [
  FieldSchema('from', FieldType.double, required: true),
  FieldSchema('to', FieldType.double, required: true),
  FieldSchema('duration', FieldType.double, required: true, min: 0),
  FieldSchema('elapsed', FieldType.double, min: 0),
  FieldSchema('loop', FieldType.bool),
  FieldSchema('pingPong', FieldType.bool),
  FieldSchema(
    'easing',
    FieldType.enumeration,
    options: ['linear', 'easeInQuad', 'easeOutQuad', 'easeInOutQuad'],
    defaultValue: 'linear',
  ),
  FieldSchema('reversed', FieldType.bool),
]);

const triggerZoneSchema = ComponentSchema('triggerZone', [
  FieldSchema('triggerId', FieldType.string, required: true),
  FieldSchema('data', FieldType.object, optional: true),
]);

const pushableSchema = ComponentSchema('pushable', [
  FieldSchema('pushSpeed', FieldType.double, min: 0),
]);

const dialogueGraphSchema = ComponentSchema('dialogueGraph', [
  FieldSchema(
    'nodes',
    FieldType.object,
    required: true,
    values: FieldSchema(
      'node',
      FieldType.object,
      properties: _dialogueNodeFields,
    ),
  ),
  FieldSchema('startNodeId', FieldType.string, required: true),
  FieldSchema('metadata', FieldType.object, optional: true),
]);

const gameStateSchema = ComponentSchema('gameState', [
  FieldSchema('data', FieldType.object),
  FieldSchema('migrationVersion', FieldType.int, min: 1, defaultValue: 1),
]);

const inventorySchema = ComponentSchema('inventory', [
  FieldSchema('items', FieldType.object, values: _intMapValue),
]);

const particleForcesSchema = ComponentSchema('particleForces', [
  FieldSchema('radius', FieldType.double, min: 0, defaultValue: 100),
  FieldSchema('strength', FieldType.double, defaultValue: 500),
  FieldSchema('isWind', FieldType.bool, defaultValue: false),
  FieldSchema('windDirection', FieldType.double, defaultValue: 0),
  FieldSchema('falloffExponent', FieldType.double, min: 0, defaultValue: 2),
]);

const hearingSchema = ComponentSchema('hearing', [
  FieldSchema('range', FieldType.double, required: true, min: 0),
]);

const soundEventSchema = ComponentSchema('soundEvent', [
  FieldSchema('x', FieldType.double, required: true),
  FieldSchema('y', FieldType.double, required: true),
  FieldSchema('loudness', FieldType.double, required: true, min: 0),
  FieldSchema('tag', FieldType.string, optional: true),
  FieldSchema('data', FieldType.object, optional: true),
]);

const teamSchema = ComponentSchema('team', [
  FieldSchema('id', FieldType.string, required: true),
]);

const actionPointsSchema = ComponentSchema('actionPoints', [
  FieldSchema('max', FieldType.int, min: 0, required: true),
  FieldSchema('current', FieldType.int, min: 0),
]);

const turnStateSchema = ComponentSchema('turnState', [
  FieldSchema('order', FieldType.list, required: true, items: _stringItem),
  FieldSchema('activeIndex', FieldType.int, min: 0),
  FieldSchema('round', FieldType.int, min: 1),
  FieldSchema('eliminated', FieldType.list, items: _stringItem),
  FieldSchema('winner', FieldType.string, optional: true),
]);

const gridPositionSchema = ComponentSchema('gridPosition', [
  FieldSchema('col', FieldType.int, required: true),
  FieldSchema('row', FieldType.int, required: true),
]);

const gridFootprintSchema = ComponentSchema('gridFootprint', [
  FieldSchema('size', FieldType.int, min: 1),
]);

const orderQueueSchema = ComponentSchema('orderQueue', [
  FieldSchema(
    'orders',
    FieldType.list,
    items: FieldSchema(
      'order',
      FieldType.object,
      discriminator: 'type',
      properties: [
        FieldSchema(
          'type',
          FieldType.enumeration,
          required: true,
          defaultValue: 'move',
          options: ['move', 'attack', 'defend', 'overwatch'],
        ),
      ],
      variants: {
        'move': [
          FieldSchema('col', FieldType.int, required: true),
          FieldSchema('row', FieldType.int, required: true),
        ],
        'attack': [
          FieldSchema('target', FieldType.int, required: true, min: 0),
        ],
        'defend': [],
        'overwatch': [],
      },
    ),
  ),
]);

const selectedSchema = ComponentSchema('selected', []);

const countdownTimerSchema = ComponentSchema('countdownTimer', [
  FieldSchema('name', FieldType.string, required: true),
  FieldSchema('remaining', FieldType.double, required: true, min: 0),
  FieldSchema('interval', FieldType.double, min: 0, optional: true),
]);

const tagsSchema = ComponentSchema('tags', [
  FieldSchema('tags', FieldType.list, required: true, items: _stringItem),
]);

const prefabRefSchema = ComponentSchema('prefabRef', [
  FieldSchema('name', FieldType.string, required: true),
]);

const nameSchema = ComponentSchema('name', [
  FieldSchema('value', FieldType.string, required: true),
]);

const parentSchema = ComponentSchema('parent', [
  FieldSchema('entity', FieldType.int, min: 0, required: true),
]);

const unitStatsSchema = ComponentSchema('unitStats', [
  FieldSchema('maxHp', FieldType.int, min: 1, required: true),
  FieldSchema('hp', FieldType.int, min: 0),
  FieldSchema('attack', FieldType.int, min: 0, defaultValue: 1),
  FieldSchema('defense', FieldType.int, min: 0, defaultValue: 0),
]);

const visionSchema = ComponentSchema('vision', [
  FieldSchema('range', FieldType.int, min: 0, required: true),
]);

const fogOfWarSchema = ComponentSchema('fogOfWar', [
  FieldSchema('cols', FieldType.int, min: 1, required: true),
  FieldSchema('rows', FieldType.int, min: 1, required: true),
  FieldSchema('visible', FieldType.object, values: _intListMapValue),
  FieldSchema('explored', FieldType.object, values: _intListMapValue),
]);

const attackProfileSchema = ComponentSchema('attackProfile', [
  FieldSchema('range', FieldType.int, min: 1, defaultValue: 1),
  FieldSchema('cost', FieldType.int, min: 0, defaultValue: 1),
]);

const statusEffectsSchema = ComponentSchema('statusEffects', [
  FieldSchema(
    'effects',
    FieldType.list,
    items: FieldSchema(
      'effect',
      FieldType.object,
      properties: _statusEffectFields,
    ),
  ),
]);

const objectiveSchema = ComponentSchema('objective', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('col', FieldType.int, required: true),
  FieldSchema('row', FieldType.int, required: true),
  FieldSchema('owner', FieldType.string, optional: true),
]);

const objectiveRulesSchema = ComponentSchema('objectiveRules', [
  FieldSchema('holdTurnsToWin', FieldType.int, min: 1, required: true),
  FieldSchema('holds', FieldType.object, values: _intMapValue),
]);

const realtimeStatsSchema = ComponentSchema('realtimeStats', [
  FieldSchema('speed', FieldType.double, min: 0, defaultValue: 2),
  FieldSchema('attackInterval', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('moveProgress', FieldType.double, min: 0),
  FieldSchema('cooldown', FieldType.double, min: 0),
]);

const vipSchema = ComponentSchema('vip', []);

const flagSchema = ComponentSchema('flag', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('homeTeam', FieldType.string, required: true),
  FieldSchema('homeCol', FieldType.int, required: true),
  FieldSchema('homeRow', FieldType.int, required: true),
  FieldSchema('col', FieldType.int),
  FieldSchema('row', FieldType.int),
  FieldSchema('carrier', FieldType.int, optional: true),
]);

const deliveryZoneSchema = ComponentSchema('deliveryZone', [
  FieldSchema('team', FieldType.string, required: true),
  FieldSchema('col', FieldType.int, required: true),
  FieldSchema('row', FieldType.int, required: true),
]);

const flagRulesSchema = ComponentSchema('flagRules', [
  FieldSchema('capturesToWin', FieldType.int, min: 1, required: true),
  FieldSchema('captures', FieldType.object, values: _intMapValue),
]);

const treasurySchema = ComponentSchema('treasury', [
  FieldSchema('team', FieldType.string, required: true),
  FieldSchema('amounts', FieldType.object, values: _intMapValue),
  FieldSchema('incomePerSecond', FieldType.object, values: _doubleMapValue),
  FieldSchema('carry', FieldType.object, values: _doubleMapValue),
]);

const producerSchema = ComponentSchema('producer', [
  FieldSchema('cost', FieldType.object, values: _intMapValue),
  FieldSchema('seconds', FieldType.double, min: 0, required: true),
  FieldSchema('template', FieldType.object, values: _objectMapValue),
  FieldSchema('queued', FieldType.int, min: 0),
  FieldSchema('progress', FieldType.double, min: 0),
  FieldSchema('paid', FieldType.bool),
  FieldSchema('requires', FieldType.list, items: _stringItem),
]);

const resourceNodeSchema = ComponentSchema('resourceNode', [
  FieldSchema('resource', FieldType.string, required: true),
  FieldSchema('amount', FieldType.int, min: 0, required: true),
]);

const depotSchema = ComponentSchema('depot', [
  FieldSchema('accepts', FieldType.list, items: _stringItem),
]);

const gathererSchema = ComponentSchema('gatherer', [
  FieldSchema('capacity', FieldType.int, min: 1),
  FieldSchema('secondsPerUnit', FieldType.double, min: 0),
  FieldSchema('node', FieldType.int, optional: true),
  FieldSchema(
    'phase',
    FieldType.enumeration,
    options: ['idle', 'toNode', 'harvesting', 'toDepot'],
  ),
  FieldSchema('carrying', FieldType.string, optional: true),
  FieldSchema('carried', FieldType.int, min: 0),
  FieldSchema('progress', FieldType.double, min: 0),
]);

const constructionSchema = ComponentSchema('construction', [
  FieldSchema('remaining', FieldType.double, min: 0, required: true),
  FieldSchema('needsBuilder', FieldType.bool),
]);

const builderSchema = ComponentSchema('builder', [
  FieldSchema('site', FieldType.int, optional: true),
]);

const techStateSchema = ComponentSchema('techState', [
  FieldSchema('team', FieldType.string, required: true),
  FieldSchema('researched', FieldType.list, items: _stringItem),
]);

const providesSchema = ComponentSchema('provides', [
  FieldSchema('tech', FieldType.list, items: _stringItem),
]);

const bigTreasurySchema = ComponentSchema('bigTreasury', [
  FieldSchema('amounts', FieldType.object, values: _stringMapValue),
  FieldSchema('incomePerSecond', FieldType.object, values: _stringMapValue),
]);

const spawnerSchema = ComponentSchema('spawner', [
  FieldSchema('prefab', FieldType.string, required: true),
  FieldSchema('every', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('count', FieldType.int, min: 1, defaultValue: 1),
  FieldSchema('maxAlive', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('total', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('delay', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('radius', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('active', FieldType.bool, defaultValue: true),
  FieldSchema(
    'waves',
    FieldType.list,
    items: FieldSchema(
      'wave',
      FieldType.object,
      properties: [
        FieldSchema('at', FieldType.double, required: true),
        FieldSchema('count', FieldType.int),
      ],
    ),
  ),
  FieldSchema('elapsed', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('spawned', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('cycles', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('waveIndex', FieldType.int, min: 0, defaultValue: 0),
]);

const spawnedBySchema = ComponentSchema('spawnedBy', [
  FieldSchema('spawner', FieldType.int, required: true),
]);

const jointSchema = ComponentSchema('joint', [
  FieldSchema(
    'kind',
    FieldType.enumeration,
    options: ['spring', 'rope', 'rod'],
    defaultValue: 'spring',
  ),
  FieldSchema('other', FieldType.int, optional: true),
  FieldSchema('anchorX', FieldType.double, defaultValue: 0),
  FieldSchema('anchorY', FieldType.double, defaultValue: 0),
  FieldSchema('length', FieldType.double, min: 0, defaultValue: 50),
  FieldSchema('stiffness', FieldType.double, min: 0, defaultValue: 40),
  FieldSchema('damping', FieldType.double, min: 0, defaultValue: 4),
  FieldSchema('breakDistance', FieldType.double, min: 0, defaultValue: 0),
]);

const conveyorZoneSchema = ComponentSchema('conveyorZone', [
  FieldSchema('width', FieldType.double, min: 0, defaultValue: 64),
  FieldSchema('height', FieldType.double, min: 0, defaultValue: 16),
  FieldSchema('speedX', FieldType.double, defaultValue: 60),
  FieldSchema('speedY', FieldType.double, defaultValue: 0),
]);

const teleporterSchema = ComponentSchema('teleporter', [
  FieldSchema('width', FieldType.double, min: 0, defaultValue: 32),
  FieldSchema('height', FieldType.double, min: 0, defaultValue: 32),
  FieldSchema('targetX', FieldType.double, defaultValue: 0),
  FieldSchema('targetY', FieldType.double, defaultValue: 0),
  FieldSchema('targetEntity', FieldType.int, optional: true),
  FieldSchema('cooldown', FieldType.double, min: 0, defaultValue: 0.5),
]);
