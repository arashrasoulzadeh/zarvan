import 'field_schema.dart';

// Serializable combat and presentation components registered by zarvan_gameplay.

const _statusEffectFields = [
  FieldSchema(
    'kind',
    FieldType.enumeration,
    required: true,
    options: ['bleed', 'poison', 'stun'],
  ),
  FieldSchema('remaining', FieldType.double, required: true, min: 0),
  FieldSchema('stacks', FieldType.int, min: 1, defaultValue: 1),
  FieldSchema('dpsFraction', FieldType.double, min: 0, defaultValue: 0),
];

const combatRoleSchema = ComponentSchema('combatRole', [
  FieldSchema(
    'side',
    FieldType.enumeration,
    required: true,
    options: ['hero', 'enemy'],
  ),
]);

const enemyPowersSchema = ComponentSchema('enemyPowers', [
  FieldSchema('rageBelowHp', FieldType.double, min: 0, max: 1, defaultValue: 0),
  FieldSchema('rageAttackSpeed', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('rageAttack', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('dodge', FieldType.double, min: 0, max: 1, defaultValue: 0),
  FieldSchema('firstStrike', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('firstStrikeUsed', FieldType.bool, defaultValue: false),
  FieldSchema('bleedFraction', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('bleedSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('poisonFraction', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('poisonSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('poisonMaxStacks', FieldType.int, min: 1, defaultValue: 1),
  FieldSchema('stunChance', FieldType.double, min: 0, max: 1, defaultValue: 0),
  FieldSchema('stunSeconds', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('volleyEvery', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('volleyArrows', FieldType.int, min: 0, defaultValue: 0),
  FieldSchema('volleyDamage', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('attacksMade', FieldType.int, min: 0, defaultValue: 0),
]);

const combatStatsSchema = ComponentSchema('combatStats', [
  FieldSchema('maxHp', FieldType.double, required: true, min: 0),
  FieldSchema('attack', FieldType.double, required: true, min: 0),
  FieldSchema('attackSpeed', FieldType.double, required: true, min: 0),
  FieldSchema('armor', FieldType.double, required: true, min: 0),
  FieldSchema('cooldown', FieldType.double, min: 0, defaultValue: 0),
  FieldSchema('critChance', FieldType.double, min: 0, max: 1, defaultValue: 0),
  FieldSchema('critMultiplier', FieldType.double, min: 0, defaultValue: 1.5),
]);

const conditionsSchema = ComponentSchema('conditions', [
  FieldSchema(
    'active',
    FieldType.list,
    items: FieldSchema('effect', FieldType.object, properties: _statusEffectFields),
  ),
]);

const hitRecoilSchema = ComponentSchema('hitRecoil', [
  FieldSchema('direction', FieldType.double, required: true, min: -1, max: 1),
  FieldSchema('amplitude', FieldType.double, required: true, min: 0),
  FieldSchema('life', FieldType.double, required: true, min: 0),
  FieldSchema('age', FieldType.double, min: 0, defaultValue: 0),
]);

const screenFlashSchema = ComponentSchema('screenFlash', [
  FieldSchema('rgb', FieldType.int, required: true, min: 0, max: 16777215),
  FieldSchema('peak', FieldType.double, required: true, min: 0, max: 1),
  FieldSchema('life', FieldType.double, required: true, min: 0),
  FieldSchema('age', FieldType.double, min: 0, defaultValue: 0),
]);

const windupTintSchema = ComponentSchema('windupTint', [
  FieldSchema('remaining', FieldType.double, required: true, min: 0),
  FieldSchema('tintArgb', FieldType.int, required: true),
]);

const damageNumberSchema = ComponentSchema('damageNumber', [
  FieldSchema('life', FieldType.double, required: true, min: 0),
  FieldSchema('riseSpeed', FieldType.double, required: true),
  FieldSchema('colorArgb', FieldType.int, required: true),
  FieldSchema('popScale', FieldType.double, min: 0, defaultValue: 1),
  FieldSchema('popSeconds', FieldType.double, min: 0, defaultValue: 0.15),
  FieldSchema('driftX', FieldType.double, defaultValue: 0),
  FieldSchema('age', FieldType.double, min: 0, defaultValue: 0),
]);
