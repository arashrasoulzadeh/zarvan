---
title: "Recipe: save and restore a turn-based game"
description: "Capture a turn-based strategy world snapshot with World.toJson() and restore entities, TurnState, OrderQueue, and FogOfWar cleanly in ZARVAN."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Turn-based strategy · Snapshot &amp; restore · Test-verified</p>

# Recipe: save and restore a turn-based game

The whole game — units, hit points, turn clock, fog — is world state, so a
snapshot is just `World.toJson()`.
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Serialize a turn-based strategy match (`TurnState`, units, `OrderQueue`, `FogOfWar`) and restore it into a fresh `World` |
| **Packages** | `zarvan_core`, `zarvan_flutter`, `zarvan_strategy` |
| **Imports** | `package:zarvan_core/zarvan_core.dart`, `package:zarvan_flutter/zarvan_flutter.dart`, `package:zarvan_strategy/zarvan_strategy.dart` |
| **Registrations** | `registerCoreComponents(restored)`, `registerFlutterComponents(restored)` |

## Capture and restore a snapshot

```dart
final snapshot = world.toJson();            // Map<String, dynamic> — jsonEncode it to a file
```

Restoring has one catch: **`applyPatch` only updates entities that are alive**
(it never creates them). So rebuild the same entity ids first, then patch:

```dart
final restored = World(width: 384, height: 384);
registerCoreComponents(restored);
registerFlutterComponents(restored);

for (final _ in world.entities.all) {
  restored.spawn();                         // ids come back in the same order
}
restored.applyPatch(snapshot);

turnStateOf(restored)!.activeTeam;          // 'blue' — exactly where you left off
```

This assumes no entity was destroyed before the snapshot (so ids are dense).
If some were, `spawn()` then `destroy()` the gaps, or keep the entity ids in
your save file and spawn until they match.

Then register your systems (`installStrategySystems(restored, …)`) — systems
are code, not data, so they aren't part of a snapshot. Don't call
`startTurnBasedGame` again; the clock is already restored.

## How the pieces work together

1. **Snapshot format:** `world.toJson()` emits `{'tick': ..., 'width': ..., 'height': ..., 'entities': [{'id': ..., 'components': {...}}, ...]}` for every living entity. Because `TurnState`, `FogOfWar`, `ActionPoints`, `OrderQueue`, `UnitStats`, `GridPosition`, `Team`, and `Selected` are all registered core components, they serialize automatically.
2. **Restoring sparse entity IDs from JSON:** When loading from disk (where the original `world` is gone), spawn entities up to the highest saved `id`, track which IDs exist in `snapshot['entities']`, destroy the unused gap IDs, then apply `restored.applyPatch(snapshot, strict: true)` and `restored.setTick(snapshot['tick'] as int)`:

```dart
void restoreFromSnapshotJson(World restored, Map<String, dynamic> snapshot) {
  final entities = (snapshot['entities'] as List).cast<Map<String, dynamic>>();
  final liveIds = {for (final e in entities) e['id'] as int};
  final maxId = liveIds.isEmpty ? 0 : liveIds.reduce((a, b) => a > b ? a : b);

  for (var i = 0; i < maxId; i++) {
    final id = restored.spawn();
    if (!liveIds.contains(id)) restored.destroy(id);
  }
  restored.applyPatch(snapshot, strict: true);
  restored.setTick((snapshot['tick'] as num).toInt());
}
```

3. **System re-registration:** Call `installStrategySystems` (without calling `startTurnBasedGame`) after patching so `OrderSystem`, `TurnSystem`, `WinConditionSystem`, `GridToWorldSystem`, and `installCombat` start reacting to restored components immediately.

## What is and isn't saved

| Saved | Not saved |
|---|---|
| Positions, hp, action points, teams | Systems and event handlers (re-register them) |
| `TurnState` (active team, round, winner) | Pending (unflushed) events |
| `OrderQueue` contents | Sprites' loaded images (reload assets) |
| `FogOfWar` visible + explored | `Selected` is saved too — clear it on load if you prefer (`clearSelection(restored)`) |

For the player-facing save UI (slots, versioning, migration), see the
[save/load recipe](save-load.md); this page is the turn-based specifics.

## Expected result & headless testing

This recipe is verified by `packages/zarvan_strategy/test/doc_examples_test.dart`:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_strategy/zarvan_strategy.dart';

void main() {
  test('save and restore a turn-based game', () {
    final world = World(width: 384, height: 384);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    installStrategySystems(
      world,
      navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
      cellSize: 48,
    );
    spawnStrategyUnit(world, team: 'red', col: 1, row: 1, cellSize: 48);
    spawnStrategyUnit(world, team: 'blue', col: 5, row: 5, cellSize: 48);
    startTurnBasedGame(world, ['red', 'blue']);
    endTurn(world);

    final snapshot = world.toJson();

    // A fresh world needs the same entity ids alive before a patch applies.
    final restored = World(width: 384, height: 384);
    registerCoreComponents(restored);
    registerFlutterComponents(restored);
    for (final _ in world.entities.all) {
      restored.spawn();
    }
    restored.applyPatch(snapshot);

    expect(turnStateOf(restored)!.activeTeam, 'blue');
    expect(turnStateOf(restored)!.round, 1);
  });
}
```

Run the test suite:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## Common pitfalls & variations

!!! warning "Avoid duplicate `TurnState` or `FogOfWar` entities on restore"
    - **Never call `startTurnBasedGame` on a restored world:** `TurnState` is already inside the snapshot; calling `startTurnBasedGame` spawns a second `TurnState` entity and refills action points out of sequence.
    - **Restoring a `fog: true` match:** `installStrategySystems(restored, ..., fog: true)` spawns a fresh `FogOfWar` entity on top of the one already restored from the snapshot (and `fogOf(restored)` reads `denseAt(0)`). Either destroy any pre-existing duplicate or wire `VisionSystem` + `OrderSystem.withNavigator` + `TurnSystem` + `WinConditionSystem` + `GridToWorldSystem` + `installCombat` directly without spawning a second `FogOfWar`.

!!! tip "Strict validation & clearing selection"
    - Pass `strict: true` to `restored.applyPatch(snapshot, strict: true)` during development or tests so malformed IDs or component payloads throw a detailed `WorldPatchException` instead of being skipped silently.
    - Call `clearSelection(restored)` right after `applyPatch` if you do not want a stale selection marker from the previous session to appear on load.

## Related recipes & tutorials

- [Save / load (slots & migrations)](save-load.md)
- [Fog of war with walls](fog-of-war.md)
- [Tutorial 2 · Turn-based strategy](../tutorials/02-turn-based-strategy.md)
- [Turn-based strategy concepts](../concepts/turn-based-strategy.md)

*Verified by `doc_examples_test.dart` ("save and restore a turn-based game").*
