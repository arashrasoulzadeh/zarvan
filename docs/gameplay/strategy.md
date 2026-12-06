---
title: "zarvan_gameplay"
description: "Turn-based and real-time grid strategy assembly in ZARVAN over core turn clock, orders, flow fields, fog of war, and multiplayer views."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · GENRE PACKAGE · DEPENDS ON zarvan_core, zarvan_flutter, `zarvan_core/schemas.dart`</p>

# Gameplay · Strategy

**Runtime:** Flutter · **Audience:** developers · **Depends on:** `zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter`

Turn-based and real-time grid strategy assembly. The genre-general rules and data (turn clock, orders, grid navigation, flow fields, combat, fog of war, selection) live in `zarvan_core` under `lib/src/turn/` so headless tests and external agents can run them without Flutter. This package wires those systems in the exact order required and adds rendering/input helpers.

</div>

## What's inside

| Export | Kind | What it does |
|---|---|---|
| `installStrategySystems` | Setup function | Installs `VisionSystem` (with `fog: true`), `OrderSystem.withNavigator`, `AITurnSystem`, `TurnSystem`, `WinConditionSystem`, `GridToWorldSystem`, `SelectionMarkerSystem`, optional `FogShadeSystem` / `MoveRangeHighlightSystem`, and `installCombat` in exact order. |
| `installRealtimeStrategySystems` | Setup function | Real-time counterpart returning `RealtimeInstall` (`FlowFieldCache`, `LastTeamStandingSystem`, optional fog entity) with optional `ConstructionSystem`, `ProductionSystem`, `GatherSystem`, `BuildSystem`, `RealtimeAISystem`, `RealtimeOrderSystem`, and `SmoothGridToWorldSystem`. |
| `TurnGame` | Facade class | High-level turn-based helper (`TurnGame.setup`, `spawnUnit`, `start`, `moveTo`, `endTurn`, `activeTeam`, `round`, `winner`). |
| `spawnStrategyUnit` | Spawn helper | Spawns a unit with `Team`, `GridPosition`, `Position`, `UnitStats`, optional `ActionPoints` or `RealtimeStats`, `AttackProfile`, `Vision`, and `Sprite`. |
| `SmoothGridToWorldSystem` | System | Glides visual `Position` toward cell centers (snapping past `snapDistanceCells`) while keeping `GridPosition` as the authoritative simulation state. |
| `MoveRangeHighlightSystem`, `MoveRangeMarker` | System & component | Highlights reachable cells for the currently selected unit using `ActionPoints` and `GridNavigator`. |
| `FogShadeSystem`, `FogShadeCell`, `FogHidden` | System & components | Draws unknown/explored/clear fog tiles for a team and hides enemies outside visible cells. |
| `OnlineStrategyView` | Flutter widget | Multiplayer client screen backed by `ClientSession` and `NetEndpoint`, mirroring host state and converting `tapCell` taps into server-validated orders. |

## Quick example

```dart
import 'package:flutter/rendering.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/strategy.dart';

void setupTurnMatch() {
  final world = World(width: 384, height: 384);
  registerCoreComponents(world);
  registerFlutterComponents(world);

  const cellSize = 48.0;
  final navigator = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);

  installStrategySystems(
    world,
    navigator: navigator,
    cellSize: cellSize,
    fog: true,
    aiTeams: {'blue': AggressiveAI()},
  );

  // Spawn units BEFORE starting the turn clock
  spawnStrategyUnit(world, team: 'red', col: 1, row: 6, cellSize: cellSize, visionRange: 3);
  spawnStrategyUnit(world, team: 'blue', col: 5, row: 1, cellSize: cellSize, visionRange: 3);
  startTurnBasedGame(world, ['red', 'blue']);

  // In Scene.handleTap:
  final taps = GridTapController(cellSize);
  taps.handleTap(world, const Offset(1.5 * cellSize, 6.5 * cellSize)); // select
  taps.handleTap(world, const Offset(1.5 * cellSize, 4.5 * cellSize)); // order move
  world.step(1 / 60);
}
```

## Caveats and best practices

!!! warning "Spawn units before calling `startTurnBasedGame`"
    `spawnStrategyUnit` initializes `ActionPoints` with `current: 0` so units spawned mid-game cannot act on the same turn they appear. `startTurnBasedGame(world, teams)` refills the first team's action points — calling it before spawning units leaves the starting army with zero action points on turn 1.

!!! note "Core vs Flutter split and system order"
    All simulation data (`TurnState`, `ActionPoints`, `OrderQueue`, `Selected`, `FogOfWar`) and rules (`submitOrder`, `endTurn`, `canSee`, `GridNavigator`) live in `zarvan_core` and serialize cleanly with `World.toJson()`. In `installStrategySystems`, `VisionSystem` runs before `OrderSystem` so attack visibility checks are fresh, and `GridToWorldSystem` runs after `OrderSystem` so visuals never lag behind `GridPosition`.

!!! tip "Real-time strategy requires a fixed timestep"
    When using `installRealtimeStrategySystems`, configure `GameConfig.fixedTimestepSeconds` (e.g., `1 / 20`). Real-time orders and flow fields are deterministic only for identical `dt` steps; variable frame deltas break replays, rollback, and lockstep networking. Call `install.fields.invalidate()` whenever terrain changes at runtime.

## Agents

All turn state is world state and serializes with `World.toJson()`. An external or AI agent acts through `submitOrder(world, unit, MoveOrder(c, r) | AttackOrder(id))`, the exact same path a player tap uses, and reads `canSee` / `FogOfWar` so it has only its team's visibility. Scaffold a starter with:

```bash
zarvan create my_game --template strategy_game
```

## Install

Not on pub.dev yet (pre-1.0). Depend on it through git, the same way `zarvan create` wires generated projects:

```yaml
dependencies:
  zarvan_gameplay:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_gameplay
      ref: main
```

## Next steps

- Understand the rules and data model in [Turn-based strategy](../concepts/turn-based-strategy.md) and [Real-time strategy](../concepts/realtime-strategy.md).
- Follow [Tutorial 2: Turn-based strategy](../tutorials/02-turn-based-strategy.md) and [Tutorial 4: Multiplayer](../tutorials/04-multiplayer.md).
- See [Source and README](../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay)), [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md), and [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_gameplay/).
- Browse [All packages](../packages.md).
