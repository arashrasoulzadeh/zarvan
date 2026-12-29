# zarvan_core

Pure-Dart 2D game engine core: entities, components, systems, and the
agent-facing snapshot/content/behavior API. Zero Flutter dependency —
this package must build and run on the plain Dart VM, since it's used
by `zarvan_flutter` (which does target web) and could in principle be
tested or driven headlessly (CI, an agent's own tooling) without a
Flutter runtime at all.

## Install

```yaml
dependencies:
  zarvan_core:
    git:
      url: https://github.com/arashrasoulzadeh/zarvan.git
      path: packages/zarvan_core
      ref: main
```

(Normally you don't add this directly — `zarvan create` wires it up
for you. See [zarvan_tools](../zarvan_tools/README.md).)

## Core concepts

### World, entities, components

```dart
final world = World(width: 800, height: 480);
registerCoreComponents(world); // Position, Velocity, Collider, AIState, TileMap

final id = world.spawn();
world.componentsOf<Position>().set(id, Position(100, 50));
world.componentsOf<Velocity>().set(id, Velocity(0, 0));
```

Entities are plain integer ids. Components are plain data classes,
stored in a sparse-set `ComponentStore<T>` per type — `world.componentsOf<T>()`
gets you the store for `T`, with `.get(id)`, `.set(id, value)`,
`.has(id)`, `.remove(id)`, and dense iteration (`.length`, `.entityAt(i)`,
`.denseAt(i)`) for systems that scan every instance of a component.

### Systems

Physics systems are an optional dependency. Add
[`zarvan_physics`](../zarvan_physics/README.md) to the game package when it
needs movement or collision, then import its public library as shown below.

```dart
import 'package:zarvan_physics/zarvan_physics.dart';

class MyGravitySystem implements System {
  @override
  String get name => 'myGravity';

  @override
  void update(World world, double dt) { /* ... */ }
}

world.addSystem(MovementSystem());
world.addSystem(MyGravitySystem());
world.step(dt); // runs every registered system, in registration order
```

Systems run in the order they're registered — `world.systemOrder` lists
that order. This is deliberate: a bug is "read the list top to bottom,"
not "trace which system's `initState` ran first."

`MovementSystem` (integrates position by velocity, bounces off world
bounds) and `CollisionSystem` (circle-vs-circle, emits `CollisionEvent`)
come from `zarvan_physics`; import that package and install its systems
explicitly. Rendering components and systems, including particles, live in [`zarvan_rendering`](../zarvan_rendering/README.md). Generic tween values, `TweenSystem`, and `AdaptiveResolutionScaler` remain in Core. Gravity,
jump, and platform/tile *collision* logic (which needs `TileMap` data
but adds platformer-specific semantics like `grounded`) live in
[`zarvan_gameplay`](../zarvan_gameplay/README.md), including the
system-ordering rules for a platformer (`GravitySystem` →
`MovementSystem` → `PlatformerSystem`/`TileCollisionSystem` →
`JumpSystem` — order matters, see that package's README).

### Components reference

| Component | Purpose |
|---|---|
| `Position(x, y)` | World-space position |
| `Velocity(x, y)` | Per-second velocity, integrated by `MovementSystem` |
| `Collider(radius)` | Circle collider for entity-vs-entity collision |
| `TileMap(cols, rows, tileWidth, tileHeight, tiles, solidTileIds, oneWayTileIds)` | A tile grid for level geometry; attach to an entity with a `Position` (the grid's origin). The data type is genre-general (RPGs/puzzle games use tile grids too); only platformer *collision* against it lives in `zarvan_gameplay` |
| `AIState(behaviorId, memory)` | Marks an entity as driven by a registered `Behavior` |
| `Tween(from, to, duration, ...)` | Interpolates one `double`; advanced by `TweenSystem`, read via `.value` — see Tweening/easing below |

### Tweening/easing

```dart
world.addSystem(TweenSystem());

final shake = world.spawn();
world.componentsOf<Tween>().set(shake, Tween(
  from: -4, to: 4, duration: 0.08,
  pingPong: true, easing: EasingType.easeInOutQuad,
));
```

`Tween` interpolates one `double` from `from` to `to` — it doesn't
write into any other component itself; read `.value` each tick and
apply it to whatever it's driving (a `Position.x` offset for a screen
shake, a UI opacity, a menu slide). `EasingType` is a plain enum
(`linear`, `easeInQuad`, `easeOutQuad`, `easeInOutQuad`) rather than a
closure, so `Tween` stays JSON-plain like everything else. `loop`
restarts from `from`; `pingPong` reverses direction at each end
instead (wins over `loop` if both are set). A plain (non-looping,
non-ping-pong) tween fires `TweenCompleteEvent` exactly once when it
finishes:

```dart
world.events.on<TweenCompleteEvent>((e) {
  if (e.entity == shake) world.destroy(shake);
});
```

### Events

```dart
world.events.on<CollisionEvent>((e) {
  // e.a, e.b — the two colliding entity ids
});
```

Typed pub/sub so systems don't call each other directly. Events queued
during `update()` are flushed once per `world.step()`, after all
systems have run.

**Collision convenience helpers** — `zarvan_physics` provides
`onCollisionBetween`, `onCollisionInvolving`, and `onCollisionWithAny`.
`CollisionEvent.a`/`.b` are
unordered, so "did the player touch this coin" always means checking
both orderings; these extension methods on `World` do that for you:

```dart
import 'package:zarvan_physics/zarvan_physics.dart';

world.onCollisionBetween(a, b, () { ... });                 // exactly this pair
world.onCollisionInvolving(player, (other) { ... });        // player + anything
world.onCollisionWithAny(coinIds, (coin, other) { ... });   // any coin + anything
```

## Turn-based strategy (`lib/src/turn/`)

Genre-general turn data and rules, usable headless (no Flutter): `TurnState`
/ `Team` / `ActionPoints` and `startTurnBasedGame` / `endTurn` /
`trySpendActionPoints`; JSON `Order`s (`MoveOrder`, `AttackOrder`),
`OrderQueue`, `submitOrder` and `OrderSystem`; `GridNavigator` (weighted
8-way A*, `reachable`); `UnitStats`, `installCombat`, `WinConditionSystem`;
`Vision`, `FogOfWar`, `VisionSystem`, `canSee`; selection helpers
(`selectAtCell`, `selectInBox`, `commandSelected`); and `TurnAI` /
`AggressiveAI` / `AITurnSystem`. `zarvan_gameplay` wires these together in the
correct order.

Guide: <https://meetarash.ir/zarvan/concepts/turn-based-strategy/> · Tutorial:
<https://meetarash.ir/zarvan/tutorials/02-turn-based-strategy/>

## The agent-facing API

The project operation group can also create, patch, and delete UTF-8 files
through `project.write_file`, `project.patch_file`, and `project.delete_file`.
Binary assets can be written as base64 with `project.write_binary` and removed
with `project.delete_file`.
These operations are available to MCP and CLI clients, return a diff preview,
require a confirmation token, and join the same undo journal as structured
content edits. Protected credentials, signing keys, and
repository metadata are excluded. Prefer structured operations such as
`level.*` and `graph.*` when available so their domain validation runs.


This is the part that makes the engine "AI-agent-friendly," not just a
physics loop:

### 1. Content as data — `Level`

```dart
Level.loadInto(world, {
  'entities': [
    {'components': {'position': {'x': 10, 'y': 20}, 'collider': {'radius': 5}}},
  ],
});
```

Spawns entities from plain JSON via the same `ComponentRegistry` used
by `World.toJson()`/`applyPatch()`. `Level.validate(json)` checks the
shape and throws a specific `LevelLoadException` (e.g.
`entities[2].components["position"] must be an object`) rather than
silently accepting garbage — exposed as `zarvan lint <file>` in the
CLI.

### 2. Full state as JSON — `World.toJson()` / `applyPatch()`

```dart
final snapshot = world.toJson(); // {tick, width, height, entities: [...]}
```

Any component type registered via `world.components.register<T>(...)`
(as `registerCoreComponents`/`registerFlutterComponents` do for the
built-ins) is automatically included. `SaveGame` (in `zarvan_flutter`)
builds directly on this.

### 3. Runtime agents/NPCs — `WorldView` + `Behavior` + `AISystem`

```dart
class ChaseBehavior implements Behavior {
  @override
  Action decide(WorldView view, EntityId self) {
    final pos = view.component<Position>(self);
    final target = view.nearestWithPosition(pos!.x, pos.y, exclude: self);
    if (target == null) return const NoOpAction();
    final t = view.component<Position>(target)!;
    return SetVelocityAction(self, t.x - pos.x, t.y - pos.y);
  }
}

final behaviors = BehaviorRegistry()..register('chase', ChaseBehavior());
world.addSystem(AISystem(behaviors));
world.componentsOf<AIState>().set(enemyId, AIState('chase'));
```

A `Behavior` receives a live `WorldView` and returns an `Action` for `AISystem` to apply. Trusted behaviors should observe rather than mutate the world directly (except documented state such as `AIState.memory`). The view exposes `WorldView.world` and mutable components; it is not a security sandbox for untrusted Dart. Actions are applied sequentially. See [the agent API](../../docs/concepts/agent-api.md).

Define your own `Action` subclasses for game-specific effects — see
`zarvan_gameplay`'s `PatrolBehavior` for one that writes into the
entity's own `AIState.memory` blackboard through its `Action`.

`WorldView` also has query helpers beyond `nearestWithPosition` above:

```dart
for (final id in view.entitiesWithAll<AIState, Collider>()) { ... }
for (final id in view.entitiesWithinRadius(x, y, 100, exclude: self)) { ... }
if (view.hasLineOfSight(x, y, targetX, targetY)) { ... }
```

`entitiesWithAll<A, B>()` scans whichever of the two component stores
is smaller and checks the other directly — for three or more, chain a
`.where(...)` using `hasComponent<C>` on the result. `entitiesWithinRadius`
is the "what's near this point" query (AI perception, an explosion's
area of effect) — both this and `nearestWithPosition` are a linear scan,
fine at the entity counts a single query needs; reach for `SpatialHash`
directly in a `System` for scale across many simultaneous queriers per
tick. `hasLineOfSight` is built on `raycastTileMap` — the primitive
`zarvan_gameplay`'s `FollowBehavior.requireLineOfSight` reads directly
so "chasing" doesn't mean chasing through walls.

### Built-in Behaviors

`zarvan_core` ships with a few ready-to-use `Behavior` implementations:

#### `FleeBehavior`

```dart
final behaviors = BehaviorRegistry()
  ..register('flee', FleeBehavior(
    target: playerEntityId,
    speed: 100,
    minDistance: 80,         // stop fleeing once this far from target
    stopDistance: 5,         // avoid jitter at the boundary
    requireLineOfSight: true, // don't flee through walls
  ));
world.addSystem(AISystem(behaviors));
world.componentsOf<AIState>().set(enemyId, AIState('flee'));
```

Flees horizontally from `target` at `speed`. Only touches `Velocity.x` (leaves `.y` alone so it doesn't fight gravity/jump). `minDistance` stops the flee once the entity is far enough; `requireLineOfSight` makes it pause when a `TileMap` wall blocks the view to the target.

#### Behavior Trees (serializable, visual-editor-friendly)

```dart
final registry = BehaviorRegistry()
  ..register('moveToPlayer', MoveToPlayerBehavior())
  ..register('attack', AttackBehavior());

final tree = BTSequence(id: 'root', children: [
  BTSelector(id: 'combat', children: [
    BTLeaf(id: 'attack', behaviorId: 'attack'),
    BTSequence(id: 'chase', children: [
      BTWait(id: 'windup', duration: 0.3),
      BTLeaf(id: 'move', behaviorId: 'moveToPlayer'),
    ]),
  ]),
  BTRepeater(count: null, child: BTWait(id: 'idle', duration: 2.0)),
]);

world.componentsOf<AIState>().set(enemyId, AIState(
  'behaviorTree',
  memory: {'_bt_root': tree.toJson()},
));
world.addSystem(BehaviorTreeSystem());
```

A **Behavior Tree** replaces ad-hoc `Behavior` implementations with a
serializable, composable structure:

- **Composite nodes**: `Sequence` (all succeed), `Selector` (first succeeds), `Parallel` (N of M)
- **Decorators**: `Inverter` (flip success/failure), `Repeater` (repeat N times or forever), `Succeeder`/`Failer` (force result)
- **Leaf nodes**: `BTLeaf` (executes a registered `Behavior`), `BTWait` (succeeds after N seconds)

**Key features**:
- **Serializable**: `toJson()`/`fromJson()` round-trips the entire tree — export from a visual node-graph editor, load at runtime
- **Blackboard**: Per-entity state stored in `AIState.memory['_bt_blackboard']` — persists across ticks, survives save/load
- **No custom code**: Game logic stays in registered `Behavior` implementations; the tree only *orchestrates* them
- **AI-agent-friendly**: An LLM can output the JSON tree; a visual editor can drag-drop nodes

**Nodes** (all in `zarvan_core/src/ai/behavior_tree.dart`):
| Node | Type | Behavior |
|---|---|---|
| `BTSequence` | Composite | Ticks children in order; fails on first failure; succeeds if all succeed |
| `BTSelector` | Composite | Ticks children in order; succeeds on first success; fails if all fail |
| `BTParallel` | Composite | Ticks all children; needs `requiredSuccess` successes |
| `BTInverter` | Decorator | Flips child's success ↔ failure |
| `BTRepeater` | Decorator | Repeats child `count` times (or forever if null) |
| `BTSucceeder` | Decorator | Always returns success |
| `BTFailer` | Decorator | Always returns failure |
| `BTLeaf` | Leaf | Executes a `Behavior` by `behaviorId` from registry |
| `BTWait` | Leaf | Returns running for `duration` seconds, then success |

Register the tree in `AIState.memory['_bt_root']` and add `BehaviorTreeSystem()` to your world (or call `BehaviorTreeBehavior(root, registry).decide(...)` manually for single-entity control).

Additional platformer-specific behaviors (`PatrolBehavior`, `FollowBehavior`, `PathFollowBehavior`, `AvoidanceBehavior`) live in `zarvan_gameplay`.

### Pathfinding

```dart
final waypoints = findPath(tileMap, mapOrigin, fromX, fromY, toX, toY);
for (final p in waypoints) { /* p.x, p.y -- world-space cell centers */ }
```

A* over a `TileMap`'s grid, 4-directional (no diagonal movement —
avoids "can I actually fit through this diagonal gap" corner-cutting
questions). Only `solidTileIds` block; one-way and slope tiles are
walkable surfaces, not walls, same reasoning `raycastTileMap` uses.
Returns waypoints from the step *after* the start cell through the goal
cell — empty if the goal is already in the start cell, the goal cell is
blocked, or no path exists. Uses a binary min-heap as its open set:
O(log n) insert/extract-min per iteration.

### Localized strings (`StringTable`)

```dart
final strings = StringTable({
  'greeting': {'en': 'Hello, {name}!', 'es': '¡Hola, {name}!'},
}, locale: 'es');
strings.resolve('greeting', params: {'name': 'Ada'}); // '¡Hola, Ada!'
```

A small, standalone primitive for *what text to show*, independent of
`Text`/anything that actually renders it. `resolve` falls back to
`defaultLocale`'s string, then the raw key itself, for a locale/key with
no translation yet — a missing translation reads as a visible,
debuggable key in-game rather than silently blank or throwing. `params`
does simple `{name}`-style substitution. JSON-authorable the same
"content as data" way as `Level`:
`{"greeting": {"en": "Hello, {name}!", "es": "¡Hola, {name}!"}}`.

## Testing

```bash
dart test
dart analyze --fatal-infos
```

Test coverage is 100% (line coverage via `package:coverage`):

```bash
dart pub global activate coverage
dart pub global run coverage:test_with_coverage
# coverage/lcov.info
```

## Scoped variable store

[Gameplay variables guide](../../docs/concepts/variables.md)

Use `VariableStore` for declared gameplay values shared by actions and
conditions. Each world owns its scene and entity values. Pass a shared
`gameValues` map when constructing stores for the same game. Call
`refreshGameValues` when resuming a suspended world to publish changes made
by another scene. Bind entity templates after spawning and let
`World.destroy` release their values.

```dart
final vars = VariableStore([
  VariableDefinition(
    id: 'coins', name: 'Coins', scope: VariableScope.game,
    type: VariableType.integer, defaultValue: 0, min: 0,
  ),
]);
final world = World(width: 100, height: 100, variables: vars);
const coins = VariableAddress('coins');
final subscription = vars.trigger(
  {coins}, () => (vars.read(coins) as int) >= 10,
  () => print('Door unlocked'),
);
vars.increment(coins, 10);
subscription.cancel();
world.dispose();
```

Definitions support boolean, integer, decimal and string values, numeric
bounds, string length limits and optional writer identities. Before hooks may
transform values. Batch writes validate before committing and notifications
run after the whole batch. Hooks must avoid external side effects during
validation. Writes requested by callbacks are queued, with a chain limit.
Callback failures are recorded in the bounded `diagnostics` buffer.

Writer identities are trusted host context and are not a security boundary
against arbitrary Dart code. World snapshots include values and template
bindings when a store is attached. Restore with the same definitions using
`Level.loadInto`. Level documents carry definitions, rules, hook bindings and
entity overrides. Flutter's game runner shares game values through
`GameState.variables` and restores scene snapshots through `SaveGame` when
the caller passes the game state.

Use `World.signalVariables` to queue a named signal. A `VariableRule` can
listen for that signal or fire on a false-to-true condition transition.
`installTriggerZones` connects collision zones to signals on entry.
Register trusted hook factories with `VariableHookRegistry` and pass the
registry to the world. The default registry includes a numeric clamp.
For a scene-only snapshot restore, pass `restoreGameVariables: false`
to `Level.loadInto` to preserve current game values. Full save restoration
uses the default behavior.
The [Studio guide](../../docs/studio/user-guide.md) covers authoring.

For a persistent agent server, pass definitions to `world.build` and use
`variable.list`, `variable.read`, `variable.preview`, `variable.write`,
`variable.preview_batch`, `variable.write_batch` and `variable.bind`. Preview does not run custom hooks. See the
[operation reference](../../docs/reference/operations.md).

## Benchmarks

`benchmark/` holds `package:benchmark_harness` micro-benchmarks for
this package's hot paths — a baseline for *future* performance work
(TODO.md tracks specific findings), not something every change needs
to re-run. Each file scales entity count over a few sizes so you can
see how a change affects scaling, not just absolute speed at one size:

```bash
dart run benchmark/world_step_benchmark.dart       # per-tick floor (MovementSystem only)
dart run benchmark/collision_system_benchmark.dart # CollisionSystem under crowding
dart run benchmark/particle_system_benchmark.dart  # steady-state particle emission/aging
dart run benchmark/entity_churn_benchmark.dart     # spawn/destroy throughput
dart run benchmark/variable_store_benchmark.dart   # reads, writes, triggers and entity lifecycle
```

`collision_system_benchmark.dart` already found a real scaling problem
worth fixing (see TODO.md's Performance section). `entity_churn_benchmark.dart`
is literally how a real bug in `ComponentStore.remove` was caught —
it crashed with a `RangeError` on its very first run, since churning
entities constantly hits the "just removed the last/only dense entry"
path unit tests hadn't happened to exercise. Already fixed, with a
regression test (`component_store_test.dart`) — worth remembering as a
case for keeping benchmarks around even when nothing is actively being
optimized: they're also just more code paths a fuzzing-adjacent stress
test walks that unit tests might not think to.


## Agent observations

`WorldObservation.snapshot` selects component names and an inclusive
`ObservationRegion` for detached, entity-only views. The `world.snapshot`
operation exposes the same selectors. Apply game-specific visibility and
authorization before returning data to untrusted clients.

`AdaptiveWorldExporter` sends full entity baselines at a configurable dirty
fraction or export interval. Receivers must replace their baseline on
`full: true`. Supply every changed ID when using dirty tracking.
See the [ECS guide](../../docs/concepts/ecs.md).

## Incremental world export

`WorldDeltaExporter` supports a full initial baseline followed by changes.
For a trusted dirty set, call
`exporter.export(world, dirtyEntities: changedIds, compareValues: false)`.
Include every changed entity in `changedIds`. The exporter detects entity
membership changes and skips the membership scan when
`world.entities.revision` is unchanged. Call `reset()` to start a new baseline.
The revision is runtime-only and is not serialized.
Reused IDs appear in both `removed` and `entities`. Remove and recreate the
receiver entity before applying its replacement components. Switching worlds
starts a full baseline.

See the [export benchmark](benchmark/agent_export_benchmark.dart) and
[performance results](../../docs/benchmarks.md#performance-tuning).

## Core modules

Schemas, structured document storage, and asset formats are separate public
libraries inside this package, so consumers share one engine dependency:

| Import | Responsibility |
|---|---|
| `package:zarvan_core/schemas.dart` | Component field definitions, editor metadata, and JSON validation. |
| `package:zarvan_core/database.dart` | Portable JSON collections, transactions, migrations, and optional AES-GCM snapshots. |
| `package:zarvan_core/assets.dart` | `.zarvanasset` archive inspection and deterministic pack builders. |
| `package:zarvan_core/assets_runtime.dart` | Web-safe runtime catalogs, remote pack loading, and worker helpers. |

### Shared Calendar, Text Formatting & Diagnostics

Re-exported from `package:zarvan_core/zarvan_core.dart`:

- **Calendar dates (`calendar_dates.dart`)**: `dayKey`, `parseDayKey`, `daysBetween`, and zero-dependency Solar Hijri conversion `jalaliDayKey`.
- **Text formatting (`text_format.dart`)**: `localizeDigits`, BiDi-safe `formatPercent`, and `fitFontSize`.
- **Diagnostics (`diagnostics.dart`)**: lightweight `PerformanceDiagnostics` and `AudioDiagnostics` telemetry counters.

All four libraries are pure Dart. Detailed guides live in
[`docs/core`](../../docs/core/).
