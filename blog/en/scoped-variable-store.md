---
title: "Scoped gameplay variables in ZARVAN"
description: "Build coin pickups and doors with typed game, scene and entity variables, then inspect them in Studio and through agents."
date: "2026-12-26"
---

# Scoped gameplay variables in ZARVAN

A coin counter, a door switch and an enemy's alert state all need a place to
live. ZARVAN now gives them typed definitions, explicit lifetimes and a shared
way to change and inspect values. Creators can author rules in Studio and
developers can use the same store from Dart.

## Choose the lifetime

| Scope | Example | What happens |
|---|---|---|
| Game | Coins | Carries across scenes and is included in game state saves |
| Scene | Door open | Starts from its default on a fresh scene load |
| Entity | Enemy alert | Each bound entity has its own value, released on destruction |

Definitions have stable IDs, names, types and defaults. Boolean, integer,
decimal and string values are supported. Add numeric bounds, string length
limits or allowed writer IDs where appropriate. Renaming a display name keeps
references attached to the same ID.

## Build a pickup and a door in Studio

1. Open a level and choose **More actions → Variables and rules**.
2. Create game integer **Coins** with default 0 and minimum 0. Create scene
   boolean **Door open** with default false.
3. Give the pickup a Position, Collider and TriggerZone with ID `coin.touch`.
   Use collision masks to restrict which entities can touch it. The game needs
   a CollisionSystem and trigger-zone integration. Studio's default platformer
   preview installs them for rules with signals.
4. Add a rule with signal `coin.touch` and an increment action of 1 on Coins.
   The signal fires on entry. To prevent repeat collection after reentry, add a
   scene boolean **Coin claimed**, require it to be false and set it to true
   in the same rule. Use a separate flag and rule for each pickup as needed.
5. Add a rule with condition **Coins ≥ 10** and an action setting **Door open**
   to true. A rule without a signal fires when its conditions change from
   false to true. Your door system can read the flag to control its behavior.
6. Apply the edits, then playtest. Open **Inspect variables** to change live
   values and view the bounded change history. Stop or restart playtest to
   discard live edits. Authored defaults remain in the level document.

Entity variables can be grouped into templates. Select an entity and choose
**More actions → Entity variables** to bind a template and override defaults.
Two enemies can then have different alert values. Studio records authored
changes in undo history and shows indexed references when editing definitions.

## Use the same rules in Dart

This example installs the door rule and observes a coin change. It uses the
public core library and can run as a small Dart program.

```dart
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  final world = World(width: 100, height: 100);
  world.defineVariables([
    VariableDefinition(
      id: 'coins', name: 'Coins', scope: VariableScope.game,
      type: VariableType.integer, defaultValue: 0, min: 0,
    ),
    VariableDefinition(
      id: 'doorOpen', name: 'Door open', scope: VariableScope.scene,
      type: VariableType.boolean, defaultValue: false,
    ),
  ]);
  world.installVariableRules([
    VariableRule(
      id: 'openDoor',
      conditions: const [
        VariableCondition(VariableReference('coins'),
          VariableComparison.greaterOrEqual, 10),
      ],
      actions: const [
        VariableAction(VariableReference('doorOpen'),
          VariableOperation.set, value: true),
      ],
    ),
  ], {});

  final store = world.variables!;
  const coins = VariableAddress('coins');
  final listener = store.listen(coins, (change) {
    print('${change.oldValue} → ${change.newValue}');
  });
  store.increment(coins, 10);
  print(store.read(const VariableAddress('doorOpen'))); // true
  listener.cancel();
  world.dispose();
}
```

Rules support set, increment, decrement and toggle. Numeric comparisons and
equality checks are available. A signal can also be queued from game code with
`world.signalVariables('coin.touch')` and is delivered when events flush.

## Hooks and safe writes

Before hooks can transform or reject a proposed value. After hooks and
listeners observe committed changes. Studio includes a numeric `clamp` hook
with integer `min` and `max` parameters. Hosts can register additional trusted
factories and schemas through `VariableHookRegistry` and
`StudioPlugin.variableHooks`. Register the same hook IDs in the game runtime.

Batch writes validate before committing and notify after the whole batch.
Writes requested during callbacks are queued with a chain limit. Change records
include a source and, when available, causal IDs that help trace a chain in
the playtest history. Custom Dart code is trusted, so writer IDs are not a
security boundary against arbitrary code.

## Save and restore

The game runner shares game values through `GameState.variables`. Pass the
same game state to `SaveGame.save` and `SaveGame.load` for game-wide continuity.
World snapshots include scene and entity values and bindings. For a scene-only
restore, use `Level.loadInto` with `restoreGameVariables: false` to preserve
current game values. Older levels without variable data still load normally.

## Inspect through an agent

Use a persistent agent session and discover the available operations with
`engine.operations` and `engine.operation`. After `world.build` returns a
world ID, `variable.list` lists definitions, values and hook schemas.
`variable.read` reads one value. A `variable.preview` request can use these
arguments.

```json
{"worldId":"WORLD_ID","id":"coins","value":10}
```

Preview checks permissions and constraints without mutating state or running
custom hooks. If hooks are required, the final value may be unknown. Use
`variable.write` to apply the change in the sandbox, or
`variable.preview_batch` and `variable.write_batch` for multiple writes.
These operations work on the sandbox world in the current server process.

## Where to go next

Read the [gameplay variables guide](https://meetarash.ir/zarvan/concepts/variables/),
the [Studio guide](https://meetarash.ir/zarvan/studio/user-guide/) and the
[operation reference](https://meetarash.ir/zarvan/reference/operations/).
The [benchmark notes](https://meetarash.ir/zarvan/benchmarks/) include local
measurements and their limits.
