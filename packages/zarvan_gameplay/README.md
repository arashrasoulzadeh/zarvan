# zarvan_gameplay

Flutter game features grouped by gameplay domain. Import the feature library you need:

- `package:zarvan_gameplay/platformer.dart`
- `package:zarvan_gameplay/strategy.dart`
- `package:zarvan_gameplay/idle.dart`
- `package:zarvan_gameplay/quiz.dart`
- `package:zarvan_gameplay/factory_puzzle.dart`
- `package:zarvan_gameplay/achievements.dart`

Generic physics and renderer implementations remain in `zarvan_physics` and `zarvan_rendering`. The feature package supplies genre-specific rules, systems, visual adapters, and UI.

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
world.addSystem(const FactoryPartSpawnerSystem());
world.addSystem(const FactoryPartRoutingSystem());
world.addSystem(const RobotAssemblySystem());
world.validateSystemOrder();

// In Scene.handleTap, after hit-testing the physical switch entity:
flipFactoryRouteSwitch(world, named['switch_main']!);
```

`FactoryTrackNode` stores stable directed node IDs, `FactoryPart` stores its
current edge progress, and `FactoryRouteSwitch` chooses among the node's
outgoing edges. `RobotAssemblyStation` buffers required parts and emits
`FactoryBotAssembledEvent` after its recipe timer. `FactoryWaveState` tracks
quota, efficiency, combo, and Scrap. A node with kind `reject` consumes parts
through `FactoryPartRejectedEvent`; it has no station recipe.

`FactoryPartSpawner` consumes its ordered part-kind list on simulated time.
The first item spawns immediately; subsequent items follow `intervalSeconds`.
All simulation uses `World.step(dt)` and `world.random`, so replaying a saved
world preserves part, switch, and splitter state.
