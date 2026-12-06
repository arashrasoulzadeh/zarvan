---
title: "zarvan_gameplay"
description: "Platformer-genre gameplay in ZARVAN: ordered physics systems, movement feel, combat, AI behaviors, pathfinding, and animation."
---

<div class="zv-hero-panel" markdown>
<p class="zv-kicker">FLUTTER · GENRE PACKAGE · DEPENDS ON zarvan_core, zarvan_flutter, `zarvan_core/schemas.dart`</p>

# Gameplay · Platformer

**Runtime:** Flutter · **Audience:** developers · **Depends on:** `zarvan_core`, `zarvan_physics`, `zarvan_rendering`, `zarvan_flutter`

Platformer-genre gameplay built on the core ECS and Flutter shell. Genre-general data (such as `TileMap`) stays in `zarvan_core`; this package provides the platformer **components, systems, AI behaviors, combat helpers, and spawn helpers** that operate on it.

</div>

## What's inside

| Area | Key exports | What it gives you |
|---|---|---|
| Setup & wiring | `registerPlatformerComponents`, `installPlatformerSystems` | Registers all 16 platformer components and installs physics, combat, HUD, and animation systems in the exact required order. |
| Movement & physics | `PlatformerController`, `Gravity`, `PlatformBody`, `WaterZone`, `PlatformerSystem`, `TileCollisionSystem`, `JumpSystem`, `LadderSystem`, `LedgeGrabSystem`, `DashSystem`, `WaterPhysicsSystem` | Coyote time, jump buffering, air jumps, wall slide/jump, jump cut, asymmetric fall gravity, dash, ladders, ledge grab, water buoyancy, conveyors, slopes, and per-tile friction. |
| Spawn helpers | `spawnPlayer`, `spawnEnemy`, `spawnBody` | Wires `Position`, `Velocity`, `Collider`, `Gravity`, `PlatformerController`, `InputState`, `Sprite`, `MovementAnimationSet`, `Health`, `LastCheckpoint`, and `Inventory` without boilerplate. |
| Combat & health | `Health`, `Weapon`, `WeaponKind`, `Projectile`, `Parry`, `damageEntity`, `healEntity`, `dealDamageOnTouch`, `installProjectileDamage`, `spawnProjectile`, `BossPhase`, `BossPhaseSystem` | Explicit damage/heal calls, invincibility windows, hitstun/knockback, guard/stability (poise), parry deflects, melee combos, swept projectiles, and boss phase cutscenes. |
| Checkpoints & pickups | `Checkpoint`, `LastCheckpoint`, `trackCheckpoints`, `respawnOnDeath`, `respawnPlayer`, `collectItem`, `dealPickupOnTouch` | Automatic checkpoint tracking, death respawn wiring, and inventory pickup helpers emitting `ItemCollectedEvent`. |
| AI & pathfinding | `PatrolBehavior`, `FollowBehavior`, `InvestigateBehavior`, `PathFollowBehavior`, `AvoidanceBehavior`, `EnemyCombat`, `findPlatformerPath`, `PlatformerPathfinderConfig` | Horizontal patrol, line-of-sight chase, sound investigation, separation avoidance, telegraphed enemy combat state machine, and jump/ladder/drop-aware A* pathfinding. |
| Animation & HUD | `MovementAnimationSet`, `JumpAnimationSet`, `FacingSystem`, `MovementAnimationSystem`, `JumpAnimationSystem`, `spawnHealthHudBar`, `HealthHudLink`, `HealthHudSystem` | Velocity- and phase-driven animation switching, sprite facing flips, and automatic `HudBar` syncing. |

## Quick example

```dart
import 'package:zarvan_core/zarvan_core.dart';
import 'package:zarvan_flutter/zarvan_flutter.dart';
import 'package:zarvan_gameplay/platformer.dart';

class PlatformerScene extends Scene {
  PlatformerScene(this.input);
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
      x: 40,
      y: 40,
      input: input,
      jumpSpeed: 500,
      maxHealth: 100,
      startingInventory: {'coin': 0},
      atlasId: 'atlas',
      spriteRegion: 'idle',
      animations: MovementAnimationSet.fromSequences(
        idleRegion: 'idle',
        walkPrefix: 'walk',
        walkFrameCount: 8,
        jumpPrefix: 'jump',
        jumpFrameCount: 4,
      ),
    );

    // Opt-in movement feel on PlatformerController (all off by default)
    final controller = world.componentsOf<PlatformerController>().get(player)!;
    controller.coyoteTimeSeconds = 0.1;
    controller.jumpBufferSeconds = 0.15;
    controller.maxAirJumps = 1;
    controller.jumpCutMultiplier = 0.5;

    final behaviors = BehaviorRegistry()
      ..register(
        'patrol',
        AvoidanceBehavior(PatrolBehavior(minX: 100, maxX: 300, speed: 60)),
      )
      ..register(
        'chase',
        FollowBehavior(target: player, speed: 90, maxDistance: 200),
      );

    installPlatformerSystems(world, player: player, behaviors: behaviors);
    installProjectileDamage(world);
    trackCheckpoints(world, player);
    respawnOnDeath(world, player, fallbackX: 40, fallbackY: 40);

    final enemy = spawnEnemy(
      world,
      x: 180,
      y: 40,
      behaviorId: 'patrol',
      maxHealth: 30,
      atlasId: 'atlas',
      spriteRegion: 'enemy_idle',
    );
    dealDamageOnTouch(world, {enemy}, 10, knockbackSpeed: 180, hitstunSeconds: 0.25);
  }
}
```

## Caveats and best practices

!!! warning "Always use `installPlatformerSystems` for system order"
    `JumpSystem` **must** run after both `PlatformerSystem` (`PlatformBody` entities) and `TileCollisionSystem` (`TileMap` tiles), because grounded state can come from either source. Adding systems manually in the wrong order can cause jumps off tile-only ground to silently fail (a bug caught by the package's regression tests). Pass `additionalPlayers` for local multiplayer with `SplitScreenView`.

!!! note "Damage and projectiles are opt-in calls"
    `installPlatformerSystems` runs `HealthSystem` (invincibility countdown), `HitstunSystem`, `ProjectileSystem`, and `AttackSystem`, but does **not** automatically deal damage on contact. Call `installProjectileDamage(world)` if you attach `Weapon` components or call `spawnProjectile`, and use `dealDamageOnTouch` or `damageEntity` in your collision listeners.

!!! tip "Opt-in movement feel and `TileMap` terrain"
    A bare `PlatformerController()` preserves strict grounded-only jumping with zero forgiveness windows. Enable `coyoteTimeSeconds`, `jumpBufferSeconds`, `maxAirJumps`, `wallJumpPushSpeed`, `dashSpeed`, `climbSpeed`, or `ledgeGrabEnabled` directly on the component after `spawnPlayer`. For slippery ice or moving belts, configure `TileMap.frictionByTileId`, `TileMap.conveyorSpeedByTileId`, and `TileMap.ladderTileIds` on your `TileMap`.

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

- Read [Platformer gameplay](../concepts/platformer.md) for system-by-system physics, combat, and pathfinding details.
- Follow [Tutorial 1: Hello World](../tutorials/01-hello-world.md) to build your first playable scene.
- See [Source and README](../../packages/zarvan_gameplay/README.md) ([GitHub](https://github.com/arashrasoulzadeh/zarvan/tree/main/packages/zarvan_gameplay)), [Changelog](https://github.com/arashrasoulzadeh/zarvan/blob/main/packages/zarvan_gameplay/CHANGELOG.md), and [Generated API reference](https://meetarash.ir/zarvan/api/zarvan_gameplay/).
- Browse [All packages](../packages.md).
