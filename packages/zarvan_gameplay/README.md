# zarvan_gameplay

Flutter game features grouped by gameplay domain. Import the feature library you need:

- `package:zarvan_gameplay/platformer.dart`
- `package:zarvan_gameplay/strategy.dart`
- `package:zarvan_gameplay/idle.dart`
- `package:zarvan_gameplay/quiz.dart`
- `package:zarvan_gameplay/match3.dart`
- `package:zarvan_gameplay/factory_puzzle.dart`
- `package:zarvan_gameplay/achievements.dart`

Generic physics and renderer implementations remain in `zarvan_physics` and `zarvan_rendering`. The feature package supplies genre-specific rules, systems, visual adapters, and UI.

## Match-3 board matching

Import `package:zarvan_gameplay/match3.dart` to find horizontal and vertical
equal-value runs on a row-major board. `Match3Matcher.findMatches` merges
overlapping runs, such as a T or L intersection, into one group. It leaves
swapping, special pieces, clearing, scoring, refill, and animation to the game:

```dart
final matches = Match3Matcher.findMatches(
  board,
  width: boardWidth,
);
```

See the [match-3 API guide](../../docs/gameplay/match-3.md) for grid indexing
and behavior details.

## Factory puzzles

Import `package:zarvan_gameplay/factory_puzzle.dart` for directed conveyor
routing and recipe-based robot assembly. These systems are intended for
casual factory and sorting games; graph generation and presentation remain
game-owned so projects can build levels from their own reusable assets.

Register the serializable feature components before calling `Level.loadInto`,
then add the systems in dependency order:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_gameplay/factory_puzzle.dart';

registerFactoryPuzzleComponents(world);
final named = Level.loadInto(world, generatedLevelJson, strict: true);
world.addSystem(const FactorySwitchSystem());
world.addSystem(const FactoryGlitchSystem());
world.addSystem(const FactorySurgeSystem());
world.addSystem(const FactoryPartSpawnerSystem());
world.addSystem(const FactoryPartRoutingSystem());
world.addSystem(const RobotAssemblySystem());
world.validateSystemOrder();

// In Scene.handleTap, after hit-testing the physical switch entity:
flipFactoryRouteSwitch(world, named['switch_main']!);
```

`FactoryTrackNode` stores stable directed node IDs, `FactoryPart` stores its
current edge progress, and `FactoryRouteSwitch` chooses among the node's
outgoing edges. `FactoryGlitchDirector` schedules bounded, seeded faults;
`resolveFactoryGlitch` repairs them, restoring efficiency. Jammed rollers pause
parts and overheated stations pause assembly. `FactorySurgeDirector` schedules
temporary belt speed and scrap bonuses. `RobotAssemblyStation` buffers recipe
parts and emits `FactoryBotAssembledEvent` after its recipe timer.
`FactoryWaveState` tracks quota, efficiency, combo, and Scrap. A node with kind
`reject` consumes parts through `FactoryPartRejectedEvent`; it has no station
recipe. `FactoryUpgradeProgression` saves the cross-wave scrap balance and
upgrade levels; `purchaseFactoryUpgrade` applies escalating-cost glitch
tolerance, switch snap, and surge bonus upgrades only between waves.

`FactoryPartSpawner` consumes its ordered part-kind list on simulated time.
The first item spawns immediately; subsequent items follow `intervalSeconds`.
All timers use `World.step(dt)` and splitters and glitch directors use
`world.random`, so replaying a saved world preserves part, switch, glitch, and
surge state. See the [factory puzzle gameplay guide](../../docs/gameplay/factory-puzzle.md)
for typed events, system order, and simulation behavior.
