import 'field_schema.dart';

// Schemas for components registered by zarvan_gameplay. Big numbers are written as strings
// ("1.5e300") in JSON, so those fields are `object`/`string` here.

const _stringItem = FieldSchema('item', FieldType.string);
const _stringValue = FieldSchema('value', FieldType.string);
const _intValue = FieldSchema('value', FieldType.int);

const _costCurveProperties = [
  FieldSchema(
    'type',
    FieldType.enumeration,
    required: true,
    defaultValue: 'geometric',
    options: ['geometric', 'linear', 'table'],
  ),
];

const _costCurveVariants = {
  'geometric': [
    FieldSchema('base', FieldType.string, required: true),
    FieldSchema('growth', FieldType.double, required: true, min: 1),
  ],
  'linear': [
    FieldSchema('base', FieldType.string, required: true),
    FieldSchema('step', FieldType.string, required: true),
  ],
  'table': [
    FieldSchema(
      'prices',
      FieldType.list,
      required: true,
      minItems: 1,
      items: FieldSchema('price', FieldType.string, defaultValue: '1'),
    ),
    FieldSchema(
      'tailGrowth',
      FieldType.double,
      min: 1,
      defaultValue: 1,
      optional: true,
    ),
  ],
};

const generatorSchema = ComponentSchema('generator', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('owned', FieldType.int, min: 0),
  FieldSchema('maxOwned', FieldType.int, min: 1, optional: true),
  FieldSchema('costResource', FieldType.string),
  FieldSchema(
    'cost',
    FieldType.object,
    required: true,
    properties: _costCurveProperties,
    discriminator: 'type',
    variants: _costCurveVariants,
  ),
  FieldSchema('output', FieldType.object, values: _stringValue),
  FieldSchema('requires', FieldType.list, items: _stringItem),
  FieldSchema(
    'milestones',
    FieldType.list,
    items: FieldSchema(
      'milestone',
      FieldType.object,
      properties: [
        FieldSchema('owned', FieldType.int, required: true),
        FieldSchema('multiplier', FieldType.string, required: true),
      ],
    ),
  ),
]);

const upgradeSchema = ComponentSchema('upgrade', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('cost', FieldType.object, values: _stringValue),
  FieldSchema('target', FieldType.string),
  FieldSchema('multiplier', FieldType.string),
  FieldSchema('bonusPerOwned', FieldType.string, optional: true),
  FieldSchema('synergyOf', FieldType.string, optional: true),
  FieldSchema('purchased', FieldType.bool),
  FieldSchema('requires', FieldType.list, items: _stringItem),
]);

const idleModifiersSchema = ComponentSchema('idleModifiers', [
  FieldSchema('additive', FieldType.object, values: _stringValue),
  FieldSchema('multiplicative', FieldType.object, values: _stringValue),
]);

const idleStatsSchema = ComponentSchema('idleStats', [
  FieldSchema('runEarned', FieldType.object, values: _stringValue),
  FieldSchema('lifetimeEarned', FieldType.object, values: _stringValue),
  FieldSchema('prestigeCount', FieldType.int, min: 0),
  FieldSchema('taps', FieldType.int, min: 0),
  FieldSchema('secondsPlayed', FieldType.double, min: 0),
  FieldSchema('eventCounts', FieldType.object, values: _intValue),
]);

const prestigeRuleSchema = ComponentSchema('prestigeRule', [
  FieldSchema('currency', FieldType.string, required: true),
  FieldSchema('basedOn', FieldType.string, required: true),
  FieldSchema('divisor', FieldType.string),
  FieldSchema('exponent', FieldType.double, min: 0),
  FieldSchema('bonusPerUnit', FieldType.double, min: 0),
  FieldSchema('startingAmounts', FieldType.object, values: _stringValue),
  FieldSchema('keepUpgrades', FieldType.bool),
  FieldSchema('keepGenerators', FieldType.list, items: _stringItem),
  FieldSchema('id', FieldType.string),
  FieldSchema('resetsCurrencies', FieldType.list, items: _stringItem),
]);

const achievementSchema = ComponentSchema('achievement', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('stat', FieldType.string, required: true),
  FieldSchema('atLeast', FieldType.string, required: true),
  FieldSchema('reward', FieldType.string),
  FieldSchema('unlocked', FieldType.bool),
]);

const researchNodeSchema = ComponentSchema('researchNode', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('cost', FieldType.object, values: _stringValue),
  FieldSchema('requires', FieldType.list, items: _stringItem),
  FieldSchema('unlocks', FieldType.list, items: _stringItem),
  FieldSchema('purchased', FieldType.bool),
]);

const timeWarpOfferSchema = ComponentSchema('timeWarpOffer', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('seconds', FieldType.int, min: 1, required: true),
  FieldSchema('cost', FieldType.object, values: _stringValue),
]);

const seasonPassSchema = ComponentSchema('seasonPass', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('nameKey', FieldType.string, optional: true),
  FieldSchema('xpStat', FieldType.string, required: true),
  FieldSchema(
    'tiers',
    FieldType.list,
    items: FieldSchema(
      'tier',
      FieldType.object,
      properties: [
        FieldSchema('at', FieldType.string, required: true),
        FieldSchema('grant', FieldType.object, values: _stringValue),
        FieldSchema('multiplier', FieldType.string, optional: true),
        FieldSchema('tech', FieldType.string, optional: true),
      ],
    ),
  ),
  FieldSchema('claimed', FieldType.int, min: 0),
]);

const boostSchema = ComponentSchema('boost', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('multiplier', FieldType.string, required: true),
  FieldSchema('remaining', FieldType.double, min: 0, required: true),
]);

const goldenEventsSchema = ComponentSchema('goldenEvents', [
  FieldSchema('meanInterval', FieldType.double, min: 1, required: true),
  FieldSchema('lifetime', FieldType.double, min: 0, required: true),
  FieldSchema(
    'rewards',
    FieldType.list,
    required: true,
    items: FieldSchema(
      'reward',
      FieldType.object,
      properties: [
        FieldSchema(
          'kind',
          FieldType.enumeration,
          options: ['boost', 'payout'],
          required: true,
        ),
        FieldSchema('multiplier', FieldType.string, required: true),
        FieldSchema('seconds', FieldType.double, required: true),
        FieldSchema('weight', FieldType.double),
      ],
    ),
  ),
  FieldSchema('countdown', FieldType.double),
  FieldSchema('offered', FieldType.int, min: 0, optional: true),
  FieldSchema('offerRemaining', FieldType.double, min: 0),
]);

const autoBuyerSchema = ComponentSchema('autoBuyer', [
  FieldSchema('enabled', FieldType.bool),
  FieldSchema('intervalSeconds', FieldType.double, min: 0.01),
  FieldSchema('mainResource', FieldType.string),
  FieldSchema('maxPerRun', FieldType.int, min: 1),
  FieldSchema('elapsed', FieldType.double, min: 0),
]);

const challengeSchema = ComponentSchema('challenge', [
  FieldSchema('id', FieldType.string, required: true),
  FieldSchema('name', FieldType.string, optional: true),
  FieldSchema('rules', FieldType.list, items: _stringItem),
  FieldSchema('goalStat', FieldType.string, required: true),
  FieldSchema('goalAtLeast', FieldType.string, required: true),
  FieldSchema('reward', FieldType.string),
  FieldSchema('active', FieldType.bool),
  FieldSchema('completed', FieldType.bool),
]);
