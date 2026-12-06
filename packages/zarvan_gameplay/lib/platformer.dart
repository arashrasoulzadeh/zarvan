export 'src/platformer/physics/platformer_pathfinding.dart';
export 'src/platformer/ai/avoidance_behavior.dart';
export 'src/platformer/ai/enemy_combat.dart';
export 'src/platformer/ai/follow_behavior.dart';
export 'src/platformer/ai/investigate_behavior.dart';
export 'src/platformer/ai/path_follow_behavior.dart';
export 'src/platformer/ai/patrol_behavior.dart';
export 'src/platformer/logic/checkpoint_helpers.dart';
export 'src/platformer/physics/collision_math.dart';
export 'src/platformer/logic/boss_phase_system.dart';
export 'src/platformer/logic/combat_helpers.dart';
export 'src/platformer/logic/checkpoint.dart';
export 'src/platformer/physics/gravity.dart';
export 'src/platformer/logic/health.dart';
export 'src/platformer/logic/parry.dart';
export 'src/platformer/ui/health_hud_link.dart';
export 'src/platformer/logic/last_checkpoint.dart';
export 'src/platformer/rendering/movement_animation_set.dart';
export 'src/platformer/rendering/jump_animation_set.dart';
export 'src/platformer/physics/platform_body.dart';
export 'src/platformer/physics/platformer_controller.dart';
export 'src/platformer/logic/projectile.dart';
export 'src/platformer/ui/hud_helpers.dart';
export 'src/platformer/logic/pickup_helpers.dart';
export 'src/platformer/logic/projectile_helpers.dart';
export 'src/platformer/logic/weapon.dart';
export 'src/platformer/spawn_helpers.dart';
export 'src/platformer/system_pack.dart';
export 'src/platformer/physics/attack_system.dart';
export 'src/platformer/physics/dash_system.dart';
export 'src/platformer/rendering/facing_system.dart';
export 'src/platformer/physics/gravity_system.dart';
export 'src/platformer/ui/health_hud_system.dart';
export 'src/platformer/logic/health_system.dart';
export 'src/platformer/physics/hitstun_system.dart';
export 'src/platformer/physics/jump_system.dart';
export 'src/platformer/physics/ladder_system.dart';
export 'src/platformer/physics/ledge_grab_system.dart';
export 'src/platformer/rendering/movement_animation_system.dart';
export 'src/platformer/rendering/jump_animation_system.dart';
export 'src/platformer/physics/platformer_input_system.dart';
export 'src/platformer/physics/platformer_system.dart';
export 'src/platformer/logic/projectile_system.dart';
export 'src/platformer/physics/tile_collision_system.dart';
export 'src/platformer/physics/water_zone.dart';
export 'src/platformer/physics/water_physics_system.dart';

import 'package:zarvan_core/zarvan_core.dart';

import 'src/platformer/logic/checkpoint.dart';
import 'src/platformer/physics/gravity.dart';
import 'src/platformer/logic/health.dart';
import 'src/platformer/logic/parry.dart';
import 'src/platformer/ui/health_hud_link.dart';
import 'src/platformer/ai/enemy_combat.dart';
import 'src/platformer/logic/last_checkpoint.dart';
import 'src/platformer/rendering/movement_animation_set.dart';
import 'src/platformer/rendering/jump_animation_set.dart';
import 'src/platformer/physics/platform_body.dart';
import 'src/platformer/physics/platformer_controller.dart';
import 'src/platformer/logic/projectile.dart';
import 'src/platformer/logic/weapon.dart';
import 'src/platformer/physics/water_zone.dart';
import 'package:zarvan_core/schemas.dart';

/// Registers this package's genre-specific components on [world],
/// alongside `registerCoreComponents`/`registerFlutterComponents`.
/// `TileMap` itself is registered by `registerCoreComponents` (it's
/// genre-general, not platformer-specific) — only the collision
/// components live here.
void registerPlatformerComponents(World world) {
  world.components.register<Gravity>(
    'gravity',
    (g) => g.toJson(),
    Gravity.fromJson,

    schema: gravitySchema,
  );
  world.components.register<PlatformBody>(
    'platformBody',
    (p) => p.toJson(),
    PlatformBody.fromJson,

    schema: platformBodySchema,
  );
  world.components.register<PlatformerController>(
    'platformerController',
    (p) => p.toJson(),
    PlatformerController.fromJson,

    schema: platformerControllerSchema,
  );
  world.components.register<MovementAnimationSet>(
    'movementAnimationSet',
    (m) => m.toJson(),
    MovementAnimationSet.fromJson,

    schema: movementAnimationSetSchema,
  );
  world.components.register<JumpAnimationSet>(
    'jumpAnimationSet',
    (j) => j.toJson(),
    JumpAnimationSet.fromJson,

    schema: jumpAnimationSetSchema,
  );
  world.components.register<JumpAnimationPhaseState>(
    'jumpAnimationPhaseState',
    (j) => j.toJson(),
    JumpAnimationPhaseState.fromJson,

    schema: jumpAnimationPhaseStateSchema,
  );
  world.components.register<Health>(
    'health',
    (h) => h.toJson(),
    Health.fromJson,

    schema: healthSchema,
  );
  world.components.register<Checkpoint>(
    'checkpoint',
    (c) => c.toJson(),
    Checkpoint.fromJson,

    schema: checkpointSchema,
  );
  world.components.register<LastCheckpoint>(
    'lastCheckpoint',
    (l) => l.toJson(),
    LastCheckpoint.fromJson,

    schema: lastCheckpointSchema,
  );
  world.components.register<Inventory>(
    'inventory',
    (i) => i.toJson(),
    Inventory.fromJson,

    schema: inventorySchema,
  );
  world.components.register<Projectile>(
    'projectile',
    (p) => p.toJson(),
    Projectile.fromJson,

    schema: projectileSchema,
  );
  world.components.register<HealthHudLink>(
    'healthHudLink',
    (h) => h.toJson(),
    HealthHudLink.fromJson,

    schema: healthHudLinkSchema,
  );
  world.components.register<WaterZone>(
    'waterZone',
    (w) => w.toJson(),
    WaterZone.fromJson,

    schema: waterZoneSchema,
  );
  world.components.register<Weapon>(
    'weapon',
    (w) => w.toJson(),
    Weapon.fromJson,

    schema: weaponSchema,
  );
  world.components.register<EnemyCombat>(
    'enemyCombat',
    (e) => e.toJson(),
    EnemyCombat.fromJson,

    schema: enemyCombatSchema,
  );
  world.components.register<Parry>(
    'parry',
    (p) => p.toJson(),
    Parry.fromJson,

    schema: parrySchema,
  );
}
