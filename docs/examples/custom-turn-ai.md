---
title: "Recipe: write your own turn-based AI"
description: "Implement TurnAI for turn-based strategy opponents with fog-aware targeting, submitOrder, and automatic turn handoff via AITurnSystem in ZARVAN."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Turn-based strategy · Custom AI · Test-verified</p>

# Recipe: write your own turn-based AI

A `TurnAI` plays one team's whole turn by calling `submitOrder` — the same
function a tap uses. Those orders are subject to turn and gameplay rules. A custom `TurnAI` receives a mutable `World` and must voluntarily follow this convention; it is trusted Dart code, not an isolation boundary.
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Write a custom `TurnAI` policy (`FocusFireAI`), wire it into `installStrategySystems`, and let `AITurnSystem` execute and end the AI's turn |
| **Packages** | `zarvan_core`, `zarvan_flutter`, `zarvan_strategy` |
| **Imports** | `package:zarvan_core/zarvan_core.dart`, `package:zarvan_flutter/zarvan_flutter.dart`, `package:zarvan_strategy/zarvan_strategy.dart` |
| **Registrations** | `registerCoreComponents(world)`, `registerFlutterComponents(world)` |

## Implementing `TurnAI`

```dart
/// Targets the visible enemy with the fewest hit points.
class FocusFireAI implements TurnAI {
  @override
  void playTurn(World world, String team) {
    final teams = world.componentsOf<Team>();
    final stats = world.componentsOf<UnitStats>();

    // 1. Pick a target among enemies this team can actually see.
    EntityId? weakest;
    for (var i = 0; i < teams.length; i++) {
      final e = teams.entityAt(i);
      if (teams.denseAt(i).id == team || !canSee(world, team, e)) continue;
      final hp = stats.get(e)?.hp;
      if (hp == null) continue;
      if (weakest == null || hp < stats.get(weakest)!.hp) weakest = e;
    }
    if (weakest == null) return;            // nothing in sight: hold position

    // 2. Everyone attacks it. Units walk into range automatically.
    for (var i = 0; i < teams.length; i++) {
      if (teams.denseAt(i).id != team) continue;
      submitOrder(world, teams.entityAt(i), AttackOrder(weakest));
    }
  }
}
```

Register it:

```dart
installStrategySystems(world, navigator: nav, cellSize: 48,
    aiTeams: {'blue': FocusFireAI()});
```

## How the pieces work together

`installStrategySystems` registers `OrderSystem.withNavigator` *before* `AITurnSystem(aiTeams)`. Because of that order, an AI turn unfolds across consecutive ticks:

1. **Planning tick:** When `TurnState.activeTeam` matches an entry in `aiTeams`, `AITurnSystem` sees a new `'${state.round}:${state.activeTeam}'` key, calls `ai.playTurn(world, state.activeTeam)`, and returns immediately so queued orders run next tick.
2. **Execution tick(s):** `OrderSystem.withNavigator` steps each queued `Order` (walking into `attackRange` automatically on `AttackOrder`, spending `ActionPoints` per cell/attack).
3. **Turn handoff:** Once `AITurnSystem` sees `_canStillAct == false` (no unit on that team has both a non-empty `OrderQueue` and `ActionPoints.current > 0`), it calls `endTurn(world)` automatically.

### Built-in `TurnAI` policies vs. custom

| Policy | Package | Behavior summary |
|---|---|---|
| `AggressiveAI` | `zarvan_core` | Every unit attacks the nearest visible enemy (`canSee`) |
| `TacticalAI` | `zarvan_core` | Focus fire, low-HP retreat (`retreatBelow`), fog exploration (`explore`), optional `DefendOrder` when idle |
| `ObjectiveAI` | `zarvan_core` | Captures/holds `Objective`s, escorts `Flag`s, keeps `Vip` out of range |
| Your `TurnAI` | Game code | Any team-wide policy via `submitOrder`; also works in real-time via `RealtimeAISystem` |

## How the turn ends

You don't call `endTurn`. `AITurnSystem` ends the turn once none of the team's
queued orders can still make progress (they're waiting for points that arrive
next turn). A unit that is out of points and has an order simply resumes next
round.

## Full scene wiring context

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_strategy/zarvan_strategy.dart';

void setupSkirmish(World world) {
  registerCoreComponents(world);
  registerFlutterComponents(world);

  final nav = GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1);
  installStrategySystems(
    world,
    navigator: nav,
    cellSize: 48,
    fog: true,
    aiTeams: {'blue': FocusFireAI()},
  );

  spawnStrategyUnit(world, team: 'red', col: 1, row: 1, cellSize: 48, maxHp: 20, visionRange: 4);
  spawnStrategyUnit(world, team: 'red', col: 1, row: 2, cellSize: 48, maxHp: 5, visionRange: 4);
  spawnStrategyUnit(world, team: 'blue', col: 3, row: 2, cellSize: 48, attack: 4, visionRange: 5);

  startTurnBasedGame(world, ['red', 'blue']);
}
```

## Ideas to build from this

| Behaviour | Hint |
|---|---|
| Retreat when hurt | If `hp / maxHp < 0.3`, `MoveOrder` toward your side of the map instead of attacking. |
| Hold a choke point | `MoveOrder` to fixed cells, never `AttackOrder` unless an enemy is adjacent. |
| Explore | When nothing is visible, `MoveOrder` toward the nearest cell not in `fog.explored[team]`. |
| Different personalities per team | `aiTeams: {'blue': FocusFireAI(), 'green': AggressiveAI()}`. |

## Expected result & headless testing

Verify `FocusFireAI` queues an `AttackOrder` targeting the weakest visible enemy as soon as the AI's turn starts:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_strategy/zarvan_strategy.dart';

void main() {
  test('custom TurnAI: focus fire on the weakest visible enemy', () {
    final world = World(width: 384, height: 384);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    installStrategySystems(
      world,
      navigator: GridNavigator(cols: 8, rows: 8, terrainCost: (c, r) => 1),
      cellSize: 48,
      aiTeams: {'blue': FocusFireAI()},
    );

    spawnStrategyUnit(world, team: 'red', col: 0, row: 0, cellSize: 48, maxHp: 20);
    final weak = spawnStrategyUnit(world, team: 'red', col: 0, row: 1, cellSize: 48, maxHp: 5);
    final bot = spawnStrategyUnit(world, team: 'blue', col: 1, row: 1, cellSize: 48, attack: 2);

    startTurnBasedGame(world, ['red', 'blue']);
    endTurn(world);
    world.step(1 / 60);

    final order = world.componentsOf<OrderQueue>().get(bot)!.orders.single;
    expect((order as AttackOrder).target, weak);
  });
}
```

Run the test suite:

```bash
cd packages/zarvan_strategy
flutter test test/doc_examples_test.dart
```

## Notes & common pitfalls

- `playTurn` runs once per round per team. It can queue several orders per
  unit; they run in order.
- Clear a unit's old orders first (`world.componentsOf<OrderQueue>().get(unit)?.orders.clear()`)
  if it may still hold one from last turn — `AggressiveAI` does this.
- To use an LLM, build a team-filtered observation from `world.toJson()` and parse the
  reply with `Order.fromJson` — see [Tutorial 3](../tutorials/03-agent-driven-game.md).

!!! warning "Determinism & fog fairness"
    - Component stores use dense packed arrays whose order changes when entities are destroyed. If your AI breaks ties between equal targets or claims cells in a loop, collect and `.sort()` entity IDs first (just like `AggressiveAI` and `TacticalAI` do) so replays stay deterministic.
    - Always check `canSee(world, team, enemy)` before targeting an enemy so your AI respects `FogOfWar` just like a human player.

## Related recipes & tutorials

- [Tutorial 2 · Turn-based strategy](../tutorials/02-turn-based-strategy.md)
- [Tutorial 3 · An agent-driven game](../tutorials/03-agent-driven-game.md)
- [Fog of war with walls](fog-of-war.md)
- [Move-range overlay](move-range-overlay.md)
- [Custom Behavior (real-time / platformer)](custom-behavior.md)

*Verified by `doc_examples_test.dart` ("custom TurnAI").*
