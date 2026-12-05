import 'package:zarvan_core/zarvan_core.dart' show World;

import 'physics/collision_system.dart';
import 'physics/movement_system.dart';
import 'physics/pushable_system.dart';
import 'physics/tile_animation_system.dart';

/// Installs the standard generic movement and collision systems in order.
///
/// Install alongside `SystemPresets.core`, which owns timers, optional AI,
/// tweens, and particles. Genre-specific systems remain with their gameplay
/// package.
void installPhysicsSystems(World world) {
  world
    ..addSystem(MovementSystem())
    ..addSystem(CollisionSystem(), after: ['movement'])
    ..addSystem(PushableSystem(), after: ['collision'])
    ..addSystem(TileAnimationSystem());
}
