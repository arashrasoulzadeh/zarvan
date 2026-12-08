---
title: "Factory puzzle gameplay"
description: "Build deterministic conveyor, switch, glitch, surge, and robot-assembly loops with zarvan_gameplay."
---

# Factory puzzle gameplay

`package:zarvan_gameplay/factory_puzzle.dart` supplies simulation rules for conveyor-routing games. The project owns its track artwork, hit testing, layout generation, and screens; this library owns part movement, switches, recipes, glitch timers, surge effects, and wave scoring.

## Install and order the systems

Register the components before loading a level or restoring a world snapshot. Add systems in the order below so cooldowns and timed events update before routing and assembly:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart';

registerFactoryPuzzleComponents(world);
final named = Level.loadInto(world, levelJson, strict: true);
world.addSystem(const FactorySwitchSystem());
world.addSystem(const FactoryGlitchSystem());
world.addSystem(const FactorySurgeSystem());
world.addSystem(const FactoryPartSpawnerSystem());
world.addSystem(const FactoryPartRoutingSystem());
world.addSystem(const RobotAssemblySystem());
world.validateSystemOrder();

// Call these from the game's hit-tested tap handlers.
flipFactoryRouteSwitch(world, named['switch_main']!);
resolveFactoryGlitch(world, named['glitch_point']!);
```

`FactoryTrackNode` connects stable node IDs. Each outgoing ID must exist in the level. Switches select an outgoing edge; splitters choose an edge from `world.random`, so the seeded world snapshot can replay the same route. A reject node consumes unwanted parts without affecting wave efficiency.

## Glitches and repairs

Attach `FactoryGlitchDirector` to one director entity. It samples eligible node IDs from the seeded world RNG after each simulated cooldown, while respecting `maxConcurrent`. It emits `FactoryGlitchSpawnedEvent`; active `FactoryGlitch` components count down and drain the first `FactoryWaveState` in the world. An expired fault is removed and emits `FactoryGlitchExpiredEvent`. Efficiency reaching zero ends the wave as a failure.

The glitch kinds have simulation effects:

| Kind | Effect |
|---|---|
| `jammedRoller` | Parts stop advancing while they occupy the affected node. |
| `sparkingWire` | The active glitch drains efficiency at its configured rate. |
| `overheatedBot` | The affected station pauses recipe assembly. |

Use `resolveFactoryGlitch` after hit-testing the visible fault. It removes the active component, restores up to six efficiency points, and emits `FactoryGlitchResolvedEvent`. It returns `false` if the node has no active fault.

## Surges and assembly rewards

`FactorySurgeDirector` starts recurring speed windows on simulated time. While `isSurging` is true, `FactoryPartRoutingSystem` multiplies belt progress by `speedMultiplier`; `RobotAssemblySystem` adds `scrapBonusPerBot` to each completion. The system emits `FactorySurgeEvent` at each transition. Keep the surge system before routing and assembly so one tick has a consistent effect.

`RobotAssemblyStation` buffers recipe parts and completes a robot after `assemblySeconds`. `FactoryBotAssembledEvent` reports the robot, combo, and scrap award. Completing a robot increases combo and restores efficiency. Misrouting a part to a station without the required ingredient reduces efficiency and resets combo; if efficiency reaches zero, the wave ends. `FactoryWaveEndedEvent` reports clear or failure.

Attach `FactoryUpgradeProgression` to a persistent player entity. Robot scrap is added to this balance as robots complete. `purchaseFactoryUpgrade` spends scrap only when every wave has ended; the next level costs twice the prior level. The built-in definitions cover:

| Upgrade | Effect per level |
|---|---|
| `glitchTolerance` | Extends glitch timer duration by 15%. |
| `switchSnapSpeed` | Reduces switch lock time by 20%, down to 0.03 seconds. |
| `surgeBonus` | Adds 5 scrap to each robot completed during a surge. |

Purchases emit `FactoryUpgradePurchasedEvent`. Read `FactoryUpgradeProgression.levels` to render the upgrade page and `factoryUpgradeCost` to display the next price.

## Listen to presentation events

The systems queue typed events through `world.events`; `World.step` flushes them after systems run. Subscribe from game presentation code, not from the simulation systems themselves:

```dart
world.events.on<FactorySwitchFlippedEvent>((event) {
  // Animate the lever toward event.destinationNodeId.
});
world.events.on<FactoryGlitchSpawnedEvent>((event) {
  // Show a timed repair marker at event.entity.
});
world.events.on<FactoryGlitchResolvedEvent>((event) {
  // Play the repair effect for event.kind.
});
world.events.on<FactoryBotAssembledEvent>((event) {
  // Show event.robotKind and award event.scrap.
});
world.events.on<FactoryWaveEndedEvent>((event) {
  // Open the result panel using event.cleared and event.efficiency.
});
```

## Current scope

The glitch director schedules one fault attempt per elapsed cooldown and chooses uniformly from eligible, currently unglitched nodes. It has no per-level wave profile or weighted fault table; games can change serialized director values between waves. Track layouts and level-specific wave schedules remain game-owned while the shared simulation remains reusable.
