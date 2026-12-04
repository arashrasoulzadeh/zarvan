---
title: "Recipe: spawn an enemy with patrol AI"
description: "Register PatrolBehavior, FollowBehavior, and AvoidanceBehavior in BehaviorRegistry and spawn gravity-aware enemies with spawnEnemy and AISystem in ZARVAN."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">Platformer AI · Source-verified recipe</p>

# Recipe: spawn an enemy with patrol AI

Register a `PatrolBehavior` in `BehaviorRegistry`, attach it to an enemy via `spawnEnemy`, and let `AISystem` drive horizontal velocity each tick while respecting authored bounds and platform ledges.
</div>

## Goal & prerequisites

| Requirement | Details |
|---|---|
| **Goal** | Spawn a platformer enemy that patrols between bounds, avoids walking off ledges, or chases the player |
| **Packages** | `zarvan_core`, `zarvan_flutter`, `zarvan_platformer` |
| **Imports** | `package:zarvan_core/zarvan_core.dart`, `package:zarvan_flutter/zarvan_flutter.dart`, `package:zarvan_platformer/zarvan_platformer.dart` |
| **Registrations** | `registerCoreComponents(world)`, `registerFlutterComponents(world)`, `registerPlatformerComponents(world)` |

## Patrolling between bounds

```dart
final behaviors = BehaviorRegistry();
behaviors.register(
  'guard-patrol',
  PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
);

final guard = spawnEnemy(
  world,
  x: 300, y: 300,
  behaviorId: 'guard-patrol',
  affectedByGravity: true, // attaches Gravity + PlatformerController too
  maxHealth: 30,
  atlasId: 'characters',
  spriteRegion: 'guard_idle',
);

// AISystem must be running for AIState-tagged entities to actually move —
// installPlatformerSystems(world, behaviors: behaviors) wires this for you,
// or add it directly: world.addSystem(AISystem(behaviors));
```

`spawnEnemy` attaches `AIState('guard-patrol')` under the hood, which
is what tells `AISystem` which registered `Behavior` drives this
entity — see [concepts/agent-api.md](../concepts/agent-api.md).

`PatrolBehavior.avoidLedges: true` makes the guard turn around at a gap
in the ground even if the gap is inside its `[minX, maxX]` range,
instead of only turning at the authored bounds — a safety net on top of
the range, not a replacement for it.

## How the pieces work together

1. **`BehaviorRegistry` + `AISystem`:** `AISystem(behaviors)` wraps the `World` in a `WorldView`, calls `behavior.decide(view, id)` for every entity carrying `AIState`, and executes the returned `Action.apply(world)` after all decisions are collected.
2. **Gravity-safe horizontal velocity:** `PatrolBehavior` updates only `Velocity.x` (via `setVelocityX`) and persists the current facing sign in `AIState.memory['dir']` (`1.0` or `-1.0`), leaving `Velocity.y` untouched so `GravitySystem` and `TileCollisionSystem` still make the guard fall and land on floors.
3. **Grounded ledge probe:** When `affectedByGravity: true`, `spawnEnemy` attaches `PlatformerController`. `PatrolBehavior` checks `controller.grounded` before probing for a ledge ahead (`ledgeCheckAheadDistance`), so an enemy falling through mid-air does not flip back and forth before touching the ground.
4. **Per-entity overrides via `AIState.memory`:** You can register `'guard-patrol'` once and tune individual enemies with `memory: {'minX': 120, 'maxX': 260, 'speed': 40}` in `spawnEnemy` (or in level JSON).

### Built-in behavior options

| Behavior | Key parameters & defaults | What it does |
|---|---|---|
| `PatrolBehavior` | `minX`, `maxX`, `speed = 60`, `avoidLedges = false`, `ledgeCheckAheadDistance = 24` | Walks back and forth between bounds; optionally flips before solid-tile gaps |
| `FollowBehavior` | `target`, `speed = 80`, `maxDistance`, `stopDistance = 4`, `requireLineOfSight = false`, `jumpAcrossGaps = false`, `jumpCheckAheadDistance = 64` | Chases `target` horizontally, stops at gaps (or jumps if `jumpAcrossGaps: true`) |
| `AvoidanceBehavior` | `inner`, `avoidRadius = 40`, `avoidStrength = 80` | Decorator that adds horizontal separation away from other `AIState` entities |

## Full scene wiring context

Inside `Scene.populate`, register `behaviors`, call `installPlatformerSystems`, add a solid `TileMap` floor, and spawn enemies with contact damage if touching them should hurt the player:

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_platformer/zarvan_platformer.dart';

class PatrolScene extends Scene {
  PatrolScene(this.input);
  final InputState input;

  @override
  Future<void> populate(
    World world,
    SceneController scenes,
    GameState state,
  ) async {
    registerPlatformerComponents(world);

    final player = spawnPlayer(
      world,
      x: 80,
      y: 260,
      input: input,
      maxHealth: 100,
    );

    final behaviors = BehaviorRegistry()
      ..register(
        'guard-patrol',
        AvoidanceBehavior(
          PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
        ),
      )
      ..register(
        'chase',
        FollowBehavior(
          target: player,
          speed: 80,
          maxDistance: 250,
          requireLineOfSight: true,
        ),
      );

    installPlatformerSystems(world, player: player, behaviors: behaviors);

    final guard = spawnEnemy(
      world,
      x: 300,
      y: 300,
      behaviorId: 'guard-patrol',
      affectedByGravity: true,
      maxHealth: 30,
      atlasId: 'characters',
      spriteRegion: 'guard_idle',
    );

    dealDamageOnTouch(world, {guard}, 15, knockbackSpeed: 180, hitstunSeconds: 0.25);
  }
}
```

## Chase instead of patrol: `FollowBehavior`

```dart
behaviors.register('chase', FollowBehavior(target: player, speed: 80, maxDistance: 250));
```

`maxDistance` (default: unlimited) caps how far the follower engages
from; `stopDistance` (default `4`) is how close it stops approaching;
`requireLineOfSight` (default `false`) additionally requires a clear
raycast to the target before following — see
[follow_behavior.dart](../../packages/zarvan_platformer/lib/src/ai/follow_behavior.dart).

## Expected result & headless testing

Verify patrol movement, component attachment, and behavior registration headlessly:

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart' hide Text;
import 'package:zarvan_platformer/zarvan_platformer.dart';

void main() {
  test('patrolling guard moves within its range once AISystem runs', () {
    final world = World(width: 800, height: 600);
    registerCoreComponents(world);
    registerFlutterComponents(world);
    registerPlatformerComponents(world);

    final behaviors = BehaviorRegistry();
    behaviors.register(
      'guard-patrol',
      PatrolBehavior(minX: 200, maxX: 400, speed: 50, avoidLedges: true),
    );

    final guard = spawnEnemy(
      world,
      x: 300,
      y: 300,
      behaviorId: 'guard-patrol',
      affectedByGravity: true,
      maxHealth: 30,
      atlasId: 'characters',
      spriteRegion: 'guard_idle',
    );
    world.addSystem(AISystem(behaviors));

    expect(world.componentsOf<Gravity>().has(guard), isTrue);
    expect(world.componentsOf<PlatformerController>().has(guard), isTrue);
    expect(world.componentsOf<Health>().get(guard)!.max, 30);

    world.step(1 / 60);
    expect(world.componentsOf<Velocity>().get(guard)!.x.abs(), 50);
  });
}
```

Run the verified recipe suite:

```bash
cd packages/zarvan_platformer
flutter test test/doc_examples_recipes_test.dart
```

## Common pitfalls & variations

!!! warning "Common setup mistakes"
    - **Enemy stands frozen:** `spawnEnemy` only attaches `AIState(behaviorId)`. You must still pass `behaviors` to `installPlatformerSystems(world, behaviors: behaviors)` or add `AISystem(behaviors)` manually.
    - **`avoidLedges: true` with no `TileMap`:** `PatrolBehavior` probes `TileMap` solid tiles below the enemy's feet. If there is no `TileMap` in the world (for example, if your floor uses only `PlatformBody`), a grounded enemy sees "no solid tile ahead" and turns every tick; leave `avoidLedges: false` when not using `TileMap` floors.

!!! tip "Variations: jumping followers & non-stacking packs"
    - Pass `jumpAcrossGaps: true` to `FollowBehavior` and give the enemy a non-zero `jumpSpeed` on its `PlatformerController` so chasing enemies leap over pits instead of stopping at the edge.
    - Wrap any behavior in `AvoidanceBehavior(...)` so packs of patrolling or chasing enemies spread out horizontally instead of stacking onto the same pixel.

## Writing your own instead

If neither built-in fits, implement `Behavior` directly — see
[custom-behavior.md](custom-behavior.md).

## Related recipes & tutorials

- [Custom Behavior](custom-behavior.md)
- [Tutorial 1 · A tiny platformer](../tutorials/01-hello-world.md)
- [Platformer gameplay concepts](../concepts/platformer.md)
- [The agent API](../concepts/agent-api.md)
