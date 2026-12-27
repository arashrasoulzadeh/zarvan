/// Deterministic 2D collision, movement, tile, and spatial systems.
///
/// Shared component data such as `Position`, `Velocity`, `Collider`, and
/// `TileMap` is owned by `zarvan_core`; this package supplies behavior over
/// those data contracts.
library;

export 'src/physics/collision_shapes_2d.dart';
export 'src/physics/collision_system.dart';
export 'src/physics/collision_job.dart';
export 'src/physics/geometry_2d.dart';
export 'src/physics/joint.dart';
export 'src/physics/rigid_body_2d.dart';
export 'src/physics/verlet_rope.dart';
export 'src/physics/level_mechanics.dart';
export 'src/physics/movement_system.dart';
export 'src/physics/pathfinding.dart';
export 'src/physics/procedural_generation.dart';
export 'src/physics/pushable_system.dart';
export 'src/physics/raycast.dart';
export 'src/physics/spatial_hash.dart';
export 'src/physics/tile_animation_system.dart';
export 'src/physics/world_movement.dart';
export 'src/physics/world_spatial.dart';
export 'src/ecs/event_helpers.dart';
export 'src/ui/trigger_helpers.dart';
export 'src/register_physics_components.dart';
export 'src/install_physics_systems.dart';
export 'src/physics/line_of_sight.dart';
export 'src/physics/nav_mesh_2d.dart';
export 'src/physics/physics_ecs_wrappers.dart';
