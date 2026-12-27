# The ECS: World, Entity, Component, System

`zarvan_core`'s simulation model, in `packages/zarvan_core/lib/src/ecs/`.

## Entity

An `EntityId` is just an id (see `packages/zarvan_core/lib/src/ecs/entity.dart`)
— an entity has no data or behavior of its own; it's only ever the key
components are stored under.

```dart
final id = world.spawn(); // EntityId
```

## Component

A component is plain data with `toJson`/`fromJson` — e.g. `Position`,
`Velocity`, `Collider` (`packages/zarvan_core/lib/src/world/`). Each
component type lives in its own `ComponentStore<T>`. Use the per-entity calls
for one entity and `world.componentsOf<T>()` when you loop over all of them:

```dart
world.setComponent(id, Position(100, 100));          // throws if the entity is dead
final pos = world.getComponent<Position>(id);        // Position?
final has = world.hasComponent<Position>(id);        // bool
final all = world.componentsOf<Position>();          // the whole collection
```

A component type must be **registered** before it participates in
`World.toJson()`/`applyPatch()`/`Level.loadInto()` — see
[content-as-data.md](content-as-data.md). Engine built-ins are
registered by `registerCoreComponents`/`registerFlutterComponents`/
`registerPlatformerComponents`; your own game-specific components are
registered the same way via `world.components.register<T>(id, toJson,
fromJson)`. An unregistered component silently can't be serialized —
this is a documented common mistake (see `CLAUDE.md`'s ECS section).

## System

A `System` is one unit of simulation logic that runs every tick over
whichever entities it cares about (`packages/zarvan_core/lib/src/ecs/system.dart`):

```dart
abstract class System {
  void update(World world, double dt);
}
```

Add one with `world.addSystem(YourSystem())`. **System phase and registration order
matter** — a system that reads state another system produces this
tick must run after it. `zarvan_gameplay`'s `installPlatformerSystems`
exists specifically because getting this order right by hand is a real,
easy-to-get-wrong problem (see its own doc comment in
`packages/zarvan_gameplay/lib/src/system_pack.dart` for the concrete
bug this caused once: jump consumption running before tile-based
grounding was resolved).

## World

`World` owns every `ComponentStore`, the system list, and the fixed-
timestep tick counter:

```dart
final world = World(width: 800, height: 600);
registerCoreComponents(world); // Position, Velocity, ... (needed once per world)
world.addSystem(MovementSystem());
final id = world.spawn();
world.componentsOf<Position>().set(id, Position(0, 0));
world.componentsOf<Velocity>().set(id, Velocity(50, 0));
```

`GameRunner` (in `zarvan_flutter`) creates one `World` per `Scene` and
drives its systems on a fixed timestep each frame — you don't call
`update` yourself in a normal Flutter game; you only add systems and
spawn entities in `Scene.populate`.

## Queries

For ad-hoc iteration outside a hand-written system loop (typically in a
`Behavior`, see [agent-api.md](agent-api.md)), `WorldView` provides
`entitiesWith<T>()` and `entitiesWithAll<A, B>()` — see
`packages/zarvan_core/lib/src/ecs/world_view.dart`.

## Events

`EventBus` (`packages/zarvan_core/lib/src/ecs/event_bus.dart`) is the
decoupling mechanism between systems that shouldn't directly call each
other — e.g. a collision system emitting a "damage" event a combat
system subscribes to, rather than the collision system importing and
calling combat logic directly. See `packages/zarvan_core/README.md`'s
"Events" section for the concrete API and `event_helpers.dart` for the
common-case wrappers.

## See also

- [content-as-data.md](content-as-data.md) — serializing/patching a `World` as JSON.
- [agent-api.md](agent-api.md) — the cooperative `Behavior`/`WorldView` interface for trusted runtime agents.
- [`packages/zarvan_core/README.md`](../../packages/zarvan_core/README.md) — full API reference.

## Time scale, hit-stop, pooling and spawners

**Time scale.** `world.timeScale` (1 normal, `0.25` slow motion, `0` pause) multiplies the `dt` every system and timer
receives. A system that must keep real time (UI, camera, input) adds `implements RealTimeSystem`. Events still flush
every step, so a paused world can react to input. `world.hitStop(0.07)` freezes simulated time for that many *real*
seconds, then resumes at the current scale: one call for a heavy blow. Neither is part of a save.

**Pooling.** `EntityPool(world)` recycles the component *objects* of short-lived entities (bullets, sparks):
`pool.acquire()` returns a `PooledEntity` whose `recycled` flag says whether it carries stale components from an earlier
use (set every field you rely on) or is brand new (build it as usual); `pool.release(id)` strips the entity into the
stash. The pool's `created` and `recycled` counters show whether it is working.

**Spawners.** A `Spawner` component on an entity with a `Position`, plus a `SpawnerSystem(prefabRegistry)`, spawns a
prefab on a schedule as pure data: `{"prefab": "coin", "every": 2, "delay": 1, "maxAlive": 5, "total": 20, "radius": 30}`,
or timed bursts with `"waves": [{"at": 5, "count": 3}]`. The first periodic spawn is at `delay`; `maxAlive` counts the
spawner's live spawns (each is tagged `SpawnedBy`) and a blocked spawner waits instead of banking a burst; `total`
retires it; spawns are deterministic for the world's seed. Each emits a `Spawned` event.

## Joints

A `Joint` component ties its entity to another entity (`other`) or to a fixed world point (`anchorX`, `anchorY`) by
distance, and `JointSystem` solves it each step: `{"kind": "spring", "other": 12, "length": 50, "stiffness": 40,
"damping": 4}`. The kinds: `spring` pulls toward `length` both ways, `rope` only pulls when stretched past it, `rod`
holds exactly that distance (a pendulum is a rod to a fixed point). `breakDistance` snaps the joint (removing it and
emitting `JointBroken`). Springs and ropes push the ends' `Velocity`; a rod corrects `Position` directly and removes the
speed along the rod. Register `JointSystem` **before** `MovementSystem` so the change is integrated in the same step. A
destroyed far end leaves the joint inert.

## Developer console

`DevConsole` is a Flutter-free command console: `run(line)` parses (quotes supported), executes and logs; `previous()`/`next()` walk history; `complete(typed)` suggests command, prefab and component names; unknown commands get a "did you mean". Built-ins: `help`, `timescale`, `pause`, `resume`, `step`, `hitstop`, `entities`, `inspect`, `systems`, `spawn`, `kill`, `teleport`, `set`. Games add cheats with `addCommand(ConsoleCommand(...))`. In Flutter, show `DevConsoleOverlay(console: console)` (for example behind a debug-only toggle).

## Incremental observation

`WorldDeltaExporter` can export trusted `dirtyEntities` with
`compareValues: false`. When entity membership is stable, the exporter skips
the live-entity scan. `world.entities.revision` changes on creation,
destruction and ID reuse and is not serialized. Call `reset()` before
starting a new baseline. Mark every changed entity dirty when using this mode.
See the [benchmark](../benchmarks.md#performance-tuning).

If an ID is destroyed and reused between exports, it appears in both
`removed` and `entities`. Remove the old receiver entity and recreate it
before applying the replacement components. `World.applyPatch` alone does
not handle entity removal or creation. Switching worlds emits a full baseline.

## Adaptive and filtered observations

`AdaptiveWorldExporter` chooses an entity baseline when the trusted dirty
fraction reaches `fullThreshold` or the export interval expires. A result with
`full: true` replaces the receiver's entity baseline. The envelope follows
`WorldDeltaExporter` and excludes world variables. Include every changed ID in
`dirtyEntities`. Switching worlds or tracking modes starts a new baseline.

```dart
final exporter = AdaptiveWorldExporter(fullThreshold: 0.75, fullInterval: 60);
final update = exporter.export(world, dirtyEntities: changedIds);
```

For independent read-only observations, select component names and an inclusive
world-space rectangle. The returned JSON is detached from live component data
and marked `partial`. It is unsuitable as a synchronization baseline.
For a small `entities` selection, snapshots visit the requested live IDs
directly and preserve the insertion order of `world.entities.all`.

```dart
final view = WorldObservation.snapshot(
  world,
  components: {'position'},
  region: ObservationRegion(0, 0, 400, 300),
);
```

The `world.snapshot` operation accepts the same `components` and `region`
selectors. A region object contains `x`, `y`, `width` and `height`.
The caller controls authorization and visibility policy. A rectangular
selection alone does not enforce fog-of-war or access permissions.

## Level mechanics

`ConveyorZone` drags bodies inside its rectangle at a velocity; `Teleporter` moves bodies to a point or entity with a per-body cooldown and emits `Teleported`. Register `ConveyorZoneSystem` before movement and `TeleporterSystem` anywhere. `DestructibleTiles(map, {tileId: DestructibleTile(hits:, becomes:)})` breaks tiles via `hit(col,row)` or `blast(x,y,radius)`. Both components have schemas, so the studio can place them.

Large sparse conveyor and teleporter workloads use a tick-local spatial index. Candidates retain dense component order and moved bodies are updated for later zones. Small, clustered or unsupported coordinate layouts use the ordered scan. See the [zone benchmark](../performance-baseline.md#level-zones-spatial-filtering) for measured tradeoffs.

## UI toolkit models

Pure-Dart building blocks for in-game UI: `layoutStack(bounds, [40, null, null], gap:, padding:, vertical:)` splits space between fixed and flexible children; `anchorRect(parent, UiAnchor.bottomRight, w, h, dx:, dy:)` pins a box to a corner, edge or centre; `ScrollListModel` handles clamped scrolling, fling inertia, hit-testing and keyboard selection; `TextInputModel` holds text, caret, length limit and character filter. `zarvan_flutter` renders them as widgets: `ModelScrollList` (drag, fling, wheel, arrow-key selection, tap hit-testing; builds only visible rows), `ModelTextField`, `GameTabs`, `showGamePopup` (pinned with `anchorRect`) and `GameTooltip`.
