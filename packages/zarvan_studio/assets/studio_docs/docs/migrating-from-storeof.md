---
title: "Migrating from World.storeOf"
description: "Rename and modernize World.storeOf<T>() calls to getComponent, setComponent, componentsOf, query/query2/query3, and WorldCommands."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">MIGRATION GUIDE · ZARVAN_CORE · ECS ACCESSORS &amp; QUERIES</p>

# Migrating from `World.storeOf`

`World.storeOf<T>()` was removed; this guide shows the rename and the modern ECS query and component accessors (the project pinned `ref: main`, so the deprecation shipped first). Everything it did now has a clearer, safer name.
</div>

## Quick lookup table

| Before | After | Notes |
|---|---|---|
| `world.storeOf<T>()` | `world.componentsOf<T>()` | Same collection, same `ComponentStore<T>` object. Rename only. |
| `world.storeOf<T>().get(id)` | `world.getComponent<T>(id)` | Returns `null` when absent, also for dead entities. |
| `world.storeOf<T>().set(id, v)` | `world.setComponent(id, v)` | **Throws `StateError`** on a dead or never-spawned entity, which `.set` silently accepted. |
| `world.storeOf<T>().has(id)` | `world.hasComponent<T>(id)` | Checks whether `id` currently has a `T`. |
| `world.storeOf<T>().remove(id)` | `world.removeComponent<T>(id)` | No-op when absent or not alive. |
| Manual loop over `entityAt(i)` / `denseAt(i)` + `.get(id)` | `world.query<T>()` / `query2<A, B>()` / `query3<A, B, C>()` | Joins multiple components lazily without nested lookups. |

## Before vs. after examples

All examples below use `package:zarvan_core/zarvan_core.dart` (verified against `World`, `WorldQuery`, and `WorldCommands`).

### 1. Single-entity read, write, check, and remove

**Before:**

```dart
final pos = world.storeOf<Position>().get(playerId);
if (pos != null && world.storeOf<Velocity>().has(playerId)) {
  world.storeOf<Position>().set(playerId, Position(pos.x + 10, pos.y));
  world.storeOf<Velocity>().remove(playerId);
}
```

**After:**

```dart
final pos = world.getComponent<Position>(playerId);
if (pos != null && world.hasComponent<Velocity>(playerId)) {
  world.setComponent(playerId, Position(pos.x + 10, pos.y));
  world.removeComponent<Velocity>(playerId);
}
```

!!! warning
    `world.setComponent(id, value)` throws `StateError` if `id` is dead or never spawned, preventing recycled entity IDs from silently receiving stale data. Use `world.commands.set(id, value)` when queuing writes inside an iteration loop.

### 2. Multi-component iteration (`query`, `query2`, `query3`)

**Before:**

```dart
final positions = world.storeOf<Position>();
final velocities = world.storeOf<Velocity>();
final colliders = world.storeOf<Collider>();

for (var i = 0; i < velocities.length; i++) {
  final id = velocities.entityAt(i);
  final pos = positions.get(id);
  final col = colliders.get(id);
  if (pos == null || col == null) continue;
  final vel = velocities.denseAt(i);
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
}
```

**After:**

```dart
for (final (id, pos, vel, col) in world.query3<Position, Velocity, Collider>()) {
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
  if (pos.x - col.radius < 0) {
    vel.x = vel.x.abs();
  }
}
```

`world.query<A>()`, `world.query2<A, B>()`, and `world.query3<A, B, C>()` automatically iterate the smallest store and look up the other components by `EntityId`, returning Dart records `(id, a)`, `(id, a, b)`, or `(id, a, b, c)`.

### 3. Mutating entities safely while iterating

Because `ComponentStore<T>` uses a swap-remove dense array, removing a component or destroying an entity directly inside a query loop reorders the store and skips elements (in debug builds, `world.query*` asserts if the driving store changes size).

**Before:**

```dart
final healths = world.storeOf<Health>();
for (var i = healths.length - 1; i >= 0; i--) {
  final id = healths.entityAt(i);
  if (healths.denseAt(i).current <= 0) {
    world.destroy(id);
  }
}
```

**After:**

```dart
for (final (id, health) in world.query<Health>()) {
  if (health.current <= 0) {
    world.commands.destroy(id);
  }
}
```

`World.step` automatically runs `world.commands.apply()` after each system and after flushing events. `WorldCommands` also checks each entity's generation before applying, so queued `set`, `remove`, and `destroy` calls safely skip entities already destroyed earlier in the same step.

### 4. Hot-loop dense iteration (kept intentionally)

Hot simulation loops that want raw index access with zero iterator wrapper overhead can keep `componentsOf<T>()` and call `length`, `entityAt(i)`, and `denseAt(i)` directly — that remains the fastest path and is **not** deprecated:

```dart
final positions = world.componentsOf<Position>();
final velocities = world.componentsOf<Velocity>();

for (var i = 0; i < velocities.length; i++) {
  final entity = velocities.entityAt(i);
  final pos = positions.get(entity);
  if (pos == null) continue;
  final vel = velocities.denseAt(i);
  pos.x += vel.x * dt;
  pos.y += vel.y * dt;
}
```

## Safe order of migration

1. **Rename `storeOf<T>()` to `componentsOf<T>()` everywhere.** Behavior is identical, so this is a pure search-and-replace and can land on its own.
2. **Move single-entity call sites to `getComponent` / `setComponent` / `hasComponent` / `removeComponent`.** Do this one directory at a time and run its tests: `setComponent` rejecting dead entities can surface a latent bug (writing to an entity destroyed earlier in the same step). The fix is usually to use `world.commands` for deferred changes.
3. **Replace manual multi-store `.get(id)` joins with `world.query` / `query2` / `query3`** wherever code reads cleaner, keeping `componentsOf<T>()` only for tight inner loops.

!!! note
    `ComponentRegistry.storeOf` (`world.components.storeOf<T>()`) is unchanged.

## Next steps

- Review all ECS primitives in [The ECS](concepts/ecs.md).
- See full headless patterns in [For developers](guides/for-developers.md).
- Browse all core exports in the [API reference](api-reference.md).
