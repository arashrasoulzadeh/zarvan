---
title: "Gameplay variables"
description: "Define, use and inspect scoped gameplay variables in Dart, Studio and agent tools."
---

# Gameplay variables

ZARVAN variables hold typed gameplay state shared by rules, Dart systems and
Studio. A definition has a stable ID, display name, scope, type and default.
Values are validated on write. Renaming a display name preserves ID references.

## Choose a scope

| Scope | Lifetime | Example |
|---|---|---|
| Game | Shared across scenes and saved with game state | Coins, unlocked levels |
| Scene | Starts from its default on a fresh scene load | Wave number, door state |
| Entity | Independent for each bound entity, released on destruction | Enemy alert state, ammunition |

Types are boolean, integer, decimal and string. Optional bounds, string length
limits and writer IDs constrain writes. Integer values can be normalized to
decimal values. Invalid writes leave the previous value intact.

## Use variables from Dart

This example installs a rule that opens a door when the coin count reaches ten.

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

A rule without a signal fires when its conditions change from false to true.
It rearms when they become false. Actions support set, increment, decrement
and toggle. Use `world.signalVariables('coin.touch')` to queue a named signal.
A signal rule evaluates its conditions on event flush. The physics
`installTriggerZones` integration sends a signal on contact entry using the
zone's trigger ID.

## Entity values and snapshots

Define entity variables with `VariableScope.entity` and an `entityTemplate`.
Bind a spawned entity with `store.bindEntity(entity, 'enemy')`. The optional
`overrides` map uses definition IDs as keys. Read with
`VariableAddress('alert', entity: entity)`. Each entity receives its own value.

`World.toJson` includes definitions, rules, bindings and values when present.
`Level.loadInto` restores them and remaps entity IDs. For a scene-only restore,
pass `restoreGameVariables: false` to preserve current game values. Full save
restoration uses the default behavior.

In Flutter, pass the game state to both save and load when using
`SaveGame.save` and `SaveGame.load`. The game runner shares game values through
`GameState.variables`. A standalone host can share that map between stores
using the `gameValues` constructor argument and call `refreshGameValues` when
resuming a suspended store.

## Hooks, batches and inspection

Before hooks can transform or reject a proposed value. After hooks and
listeners observe committed changes. Batch writes validate before committing
and notify after the whole batch. Writes requested by callbacks are queued
and bounded. Trusted hook factories can be registered with
`VariableHookRegistry`; the built-in `clamp` hook accepts integer `min` and
`max` parameters. Hook failures and callback diagnostics are available through
the store's diagnostics buffer.

## Author in Studio

1. Open a level and choose **More actions → Variables and rules**.
2. Add game integer **Coins** with default 0 and scene boolean **Door open**
   with default false.
3. Give a pickup a Position, Collider and TriggerZone with ID `coin.touch`.
   Use collision masks to restrict the touching entities as needed.
4. Add a signal rule for `coin.touch` that increments Coins by 1. Add a second
   rule with condition Coins ≥ 10 and an action setting Door open to true.
5. Apply the edits, then playtest and open **Inspect variables**. Edit live
   values or inspect the bounded change history. Stopping playtest leaves
   authored defaults unchanged.

For entity templates, select an entity and choose **More actions → Entity
variables**. The editor supports instance overrides and undo. A collision
system must be installed for trigger zones to produce signals.

## Agent operations

In a persistent agent session, discover the registry with `engine.operations`
and `engine.operation`. Use `variable.list` to inspect definitions, values
and registered hook schemas. `variable.read` reads an address.
`variable.preview` checks a proposed write without changing state or running
custom hooks. `variable.write` applies it to the sandbox world.

For example, after `world.build` returns a world ID, call
`variable.preview` with these arguments

```json
{"worldId":"WORLD_ID","id":"coins","value":10}
```

Use `variable.preview_batch` and `variable.write_batch` for batches of
`{"id":"coins","value":10}` entries. Writer permissions are checked using
the host's operation actor. See the [operation reference](../reference/operations.md)
and [Studio guide](../studio/user-guide.md) for details.
