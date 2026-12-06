---
title: "Core · Component schemas"
description: "Zero-dependency pure-Dart component schemas (114 built-in components) for JSON validation, default templates, and Studio inspector layouts."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">PURE DART · ZERO DEPENDENCIES · 114 COMPONENT SCHEMAS</p>

# Component schemas

Hand-written component schemas for every built-in component registered across `zarvan_core`, `zarvan_flutter`, `zarvan_gameplay`, and `zarvan_gameplay`. Because `zarvan_core/schemas.dart` has zero runtime or Flutter dependencies, `zarvan studio validate`, `zarvan_core`'s `LevelValidator`, and external authoring tools can validate level JSON, generate default component templates, and render typed inspector controls without importing Flutter.

**Runtime:** Pure Dart (`sdk: ^3.9.0`) · **Audience:** tool builders, agents · **Depends on:** nothing
</div>

## Install and import

Usually pulled in transitively via `zarvan_core` or `zarvan_tools`. Depend on it directly when building standalone validators or level tooling without the engine:

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

```dart
import 'package:zarvan_core/schemas.dart';
```

## Quick start: validate component JSON and generate templates

```dart
import 'package:zarvan_core/schemas.dart';

void main() {
  // 1. Look up a built-in schema by its registered component name.
  final collider = allComponentSchemas['collider']!;

  // 2. Validate full component JSON (collects every error, not just the first).
  final errors = collider.validate({'radius': -4, 'pushable': 'yes'});
  print(errors);
  // => ['radius must be at least 0', 'pushable must be true or false']

  // 3. Validate a single field edit inside an inspector.
  final fieldError = collider.validateField('radius', 16.0);
  print(fieldError); // => null (valid)

  // 4. Generate starting values or declared defaults for a new component.
  print(collider.template); // => {'radius': 0.0, 'blocksLight': false, ...}
  print(collider.defaults); // => {'blocksLight': false, 'pushable': true, ...}

  // 5. Suggest fixes for misspelled component or enum names.
  print(didYouMean('positon', allComponentSchemas.keys));
  // => ' (did you mean "position"?)'
}
```

## Why hand-written schemas

The schemas are **plain Dart data**. Each `ComponentSchema` must match its runtime component's `toJson` keys, and drift tests inside the engine packages fail automatically if a component and its schema diverge. See [ADR 0001](../adr/0001-hand-written-component-schemas.md) and [ADR 0004](../adr/0004-schemas-in-engine-schema.md).

## Key exported APIs

| Symbol / Module | What it does |
|---|---|
| `allComponentSchemas` | `const Map<String, ComponentSchema>` containing all **114** registered components keyed by `World.components` name. |
| `ComponentSchema` | Holds `name` and `fields`; provides `validate(json)`, `validateField(fieldName, value, {siblings})`, `fieldNamed(name)`, `fieldNames`, `defaults`, and `template`. |
| `FieldSchema` | Describes one field (`type`, `min`, `max`, `options`, `defaultValue`, `required`, `optional`, `items`, `minItems`, `maxItems`, `properties`, `discriminator`, `variants`, `values`, `sameLengthAs`, `lengthEqualsProductOf`) and `validate(value)`. |
| `FieldType` | Coarse JSON type enum: `int`, `double`, `bool`, `string`, `enumeration`, `vector2`, `list`, `object`. |
| `closestMatch` / `didYouMean` | Levenshtein-based typo matcher (`<= 2` edits, or `input.length ~/ 3` for names of 9+ characters) used in validation messages. |
| `src/core_schemas.dart` | Exports individual core component schemas (`positionSchema`, `velocitySchema`, `colliderSchema`, `tileMapSchema`, `dialogueGraphSchema`, etc.). |
| `src/flutter_schemas.dart` | Exports rendering & shell component schemas (`spriteSchema`, `animationStateSchema`, `light2dSchema`, `shaderEffectSchema`, etc.). |
| `src/platformer_schemas.dart` | Exports platformer schemas (`gravitySchema`, `platformerControllerSchema`, `healthSchema`, `weaponSchema`, `parrySchema`, etc.). |
| `src/idle_schemas.dart` & `src/idle_game_schemas.dart` | Exports idle economy & wave-combat schemas (`generatorSchema`, `upgradeSchema`, `prestigeRuleSchema`, `combatRoleSchema`, `enemyPowersSchema`, etc.). |

## `FieldType` reference

| `FieldType` | Accepted JSON shape | Validation rules & notes |
|---|---|---|
| `int` | JSON integer (`is int`) | Rejects `1.5`; enforces inclusive `min` / `max`. |
| `double` | JSON number (`is num`) | Accepts `int` or `double`; enforces inclusive `min` / `max`. |
| `bool` | `true` or `false` | Rejects numbers or strings like `"true"`. |
| `string` | JSON string | Checked when present (unless `optional: true` and `null`). |
| `enumeration` | String in `options` | Appends `didYouMean(value, options)` when a string typo is close. |
| `vector2` | 2-element number list `[x, y]` | Requires `value is List && value.length == 2` with `num` elements. |
| `list` | JSON array | Checks `minItems`, `maxItems`, recursive `items` schema, `sameLengthAs`, and `lengthEqualsProductOf`. |
| `object` | JSON object (`Map`) | Checks `properties`, dynamic-key `values`, and `discriminator` + `variants` (e.g., idle generator `geometric`/`linear`/`table` cost curves). |

## Custom schema & discriminated variants example

```dart
import 'package:zarvan_core/schemas.dart';

const abilitySchema = ComponentSchema('ability', [
  FieldSchema('cooldown', FieldType.double, min: 0, defaultValue: 1.0),
  FieldSchema(
    'cost',
    FieldType.object,
    required: true,
    discriminator: 'kind',
    variants: {
      'mana': [FieldSchema('amount', FieldType.int, min: 1, required: true)],
      'cooldownOnly': [],
    },
  ),
]);

void main() {
  print(abilitySchema.validate({
    'cost': {'kind': 'mana', 'amount': 0},
  }));
  // => ['cost.amount must be at least 1']
}
```

!!! note "Optional vs omitted fields"
    By default (`required: false`, `optional: false`), a field may be **omitted** from JSON (because `fromJson` applies a fallback), while an explicit `null` is rejected. Set `optional: true` when a component omits or serializes `null` for an unset field. Set `required: true` when `fromJson` cannot load without the key.

## Next steps

- [Component reference](../reference/components.md) — auto-generated table of all 114 components derived from `zarvan_core/schemas.dart`
- [Custom component & system recipe](../examples/custom-component-system.md) — registering a new component and wiring its schema
- [`zarvan_core`](../packages/zarvan_core.md) and [`zarvan_tools`](../packages/zarvan_tools.md) — `LevelValidator` and `zarvan studio validate`
- [Source and README](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_core/lib/src/schemas) · [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_core/CHANGELOG.md) · [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_core/) · [All packages](../packages.md)
