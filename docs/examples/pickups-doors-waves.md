---
title: "Recipe: pickups, doors, patrols and waves"
description: "Four pure-Dart gameplay recipes built only from zarvan_core APIs: coin pickups, event-driven doors, bounded patrols, and timed enemy waves."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Core ECS · Pure Dart · Source-verified</p>

# Pickups, doors, patrols and waves

Four compact gameplay patterns built solely from `zarvan_core` primitives — zero Flutter or genre-package dependencies. Each recipe is exercised headlessly by [doc_examples_pickups_test.dart](../../packages/zarvan_core/test/doc_examples_pickups_test.dart).
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Implement proximity pickups, event-driven doors, bounded patrol movement, and scheduled spawn waves using core ECS APIs |
| **Package** | `zarvan_core` (pure Dart, runs with `dart test`) |
| **Import** | `import 'package:zarvan_core/zarvan_core.dart';` |
| **Registrations** | `registerCoreComponents(world)` |

## 1. Coin pickup

Tag the coins with `EntityTags`, query what is near the player using `world.findNear`, and destroy collected entities through `world.commands` so nothing is removed mid-loop:

```dart
final player = world.spawnAt(0, 0);
world.spawnWith([Position(3, 0), EntityTags(['coin'])]);
var coins = 0;
world.addSystemFn('pickup', (world, dt) {
  final p = world.getComponent<Position>(player)!;
  for (final id in world.findNear(p.x, p.y, 8, exclude: player)) {
    if (world.hasTag(id, 'coin')) {
      world.commands.destroy(id);
      coins++;
    }
  }
});
```

**Why `world.commands.destroy` matters:** ZARVAN stores components in packed dense arrays that swap-remove on deletion. Queuing destruction on `world.commands` defers the removal until immediately after the system finishes, so `World.step` applies every command cleanly without skipping entities or invalidating loops.

## 2. Door and key

Pick-ups announce themselves with an event; the door listens and tears down every entity tagged `'door'`:

```dart
world.on<KeyPicked>((_) {
  for (final id in world.withTag('door').toList()) {
    world.commands.destroy(id);
  }
});
world.events.emit(KeyPicked());
```

**How it runs:** `world.events.emit(...)` queues the event until the end-of-tick `events.flush()` in `World.step(dt)` (followed by another `commands.apply()`). Calling `.toList()` snapshots `withTag('door')` before queuing destructions, keeping the subscription safe even if multiple doors share the tag.

## 3. Patrol

A function system that flips velocity at the bounds. `query2` joins the two components; `SystemPresets.core` supplies movement:

```dart
world.addSystemFn('patrol', (world, dt) {
  for (final (_, pos, vel) in world.query2<Position, Velocity>()) {
    if (pos.x > 20 && vel.x > 0 || pos.x < 0 && vel.x < 0) vel.x = -vel.x;
  }
}, phase: SystemPhase.prePhysics);
SystemPresets.core(world);
```

**Why `SystemPhase.prePhysics`:** `SystemPresets.core(world)` registers `MovementSystem` in `SystemPhase.physics`. Placing `'patrol'` in `SystemPhase.prePhysics` guarantees `vel.x` flips *before* `MovementSystem` integrates `pos.x += vel.x * dt` on that same tick.

## 4. Enemy wave

`world.sequence` runs actions and waits on simulated time:

```dart
world.sequence([
  SeqStep.run(() => world.spawnAt(0, 0)),
  const SeqStep.wait(2),
  SeqStep.run(() => world.spawnAt(10, 0)),
]);
```

**How simulated time advances:** `world.sequence` advances by the `dt` passed into `world.step(dt)` (scaled by `world.timeScale`, and paused during `world.hitStop`). It never reads the wall clock, so waves stay deterministic in headless tests and replays.

## How the pieces work together

| Pattern | Core primitive | Execution point in `world.step(dt)` |
|---|---|---|
| Proximity check | `world.findNear(x, y, radius, exclude: ...)` | Inside your system's `update` |
| Tag grouping | `EntityTags(['coin'])`, `world.hasTag`, `world.withTag` | Queryable anytime; serialized automatically |
| Safe removal | `world.commands.destroy(id)` | Applied after each system and after `events.flush()` |
| Event decoupling | `world.events.emit(...)` + `world.on<T>(...)` | Flushed at the end of `World.step(dt)` |
| Velocity integration | `SystemPresets.core(world)` (`MovementSystem`) | `SystemPhase.physics` |
| Scripted timing | `world.sequence([...])` with `SeqStep.run` / `SeqStep.wait` | Advanced by `WorldTimers` at the start of `World.step` |

### Full headless wiring example

Combine all four patterns in one pure-Dart world:

```dart
import 'package:zarvan_core/zarvan_core.dart';

class KeyPicked {}

World buildCoreWorld() {
  final world = World(width: 200, height: 100);
  registerCoreComponents(world);

  final player = world.spawnWith([Position(0, 0), Velocity(0, 0)]);
  world.spawnWith([Position(50, 0), EntityTags(['door'])]);
  world.spawnWith([Position(0, 0), Velocity(60, 0)]);

  var coins = 0;
  world.addSystemFn('pickup', (world, dt) {
    final p = world.getComponent<Position>(player)!;
    for (final id in world.findNear(p.x, p.y, 8, exclude: player)) {
      if (world.hasTag(id, 'coin')) {
        world.commands.destroy(id);
        coins++;
      }
    }
  });

  world.addSystemFn('patrol', (world, dt) {
    for (final (_, pos, vel) in world.query2<Position, Velocity>()) {
      if (pos.x > 20 && vel.x > 0 || pos.x < 0 && vel.x < 0) vel.x = -vel.x;
    }
  }, phase: SystemPhase.prePhysics);

  SystemPresets.core(world);

  world.on<KeyPicked>((_) {
    for (final id in world.withTag('door').toList()) {
      world.commands.destroy(id);
    }
  });

  world.sequence([
    SeqStep.run(() => world.spawnWith([Position(3, 0), EntityTags(['coin'])])),
    const SeqStep.wait(2),
    SeqStep.run(() => world.spawnWith([Position(10, 0), EntityTags(['coin'])])),
  ]);

  return world;
}
```

## Expected result & headless testing

Every snippet on this page is verified directly in `packages/zarvan_core/test/doc_examples_pickups_test.dart`:

```dart
import 'package:test/test.dart';
import 'package:zarvan_core/zarvan_core.dart';

void main() {
  test('wave: a sequence spawns enemies on a schedule', () {
    final world = World(width: 200, height: 100);
    registerCoreComponents(world);

    world.sequence([
      SeqStep.run(() => world.spawnAt(0, 0)),
      const SeqStep.wait(2),
      SeqStep.run(() => world.spawnAt(10, 0)),
    ]);

    world.step(0.5);
    expect(world.componentsOf<Position>().length, 1);

    world.step(1.5);
    expect(world.componentsOf<Position>().length, 2);
  });
}
```

Run the test suite:

```bash
cd packages/zarvan_core
dart test test/doc_examples_pickups_test.dart
```

## Common pitfalls & variations

!!! warning "Never use `const` on `Position`, `Velocity`, or `Collider`"
    `Position`, `Velocity`, and `Collider` are mutable ECS components and do not have `const` constructors. Only `SeqStep.wait(...)` and `SeqStep.run(...)` can be `const` (when wrapping a static/tear-off, `SeqStep.wait(2)` is `const`).

!!! tip "When you need saves, prefabs, or platformer inventory"
    - **Waves that survive save/load:** `world.sequence` holds Dart closures, so it is runtime-only and is not included in `world.toJson()`. For data-driven waves that save and restore mid-schedule, use the `Spawner` component (`SpawnWave`) together with `SpawnerSystem`.
    - **Platformer pickups:** If you are already using `zarvan_platformer`, `dealPickupOnTouch(world, {coinId}, 'coin')` and `collectItem(world, player, 'coin')` integrate directly with `Inventory` and `ItemCollectedEvent`.
    - **Large entity counts:** `world.findNear` performs a linear scan over `Position` components; for hundreds of colliding entities per frame, let `CollisionSystem` (via `SpatialHash`) emit `CollisionEvent`s and subscribe with `world.onCollisionWithAny`.

## Related recipes & tutorials

- [Tutorial 7 · A top-down collection game](../tutorials/07-top-down-game.md)
- [The ECS](../concepts/ecs.md)
- [Spawn an enemy with patrol AI](spawn-enemy-with-patrol-ai.md)
- [Custom component and system](custom-component-system.md)
