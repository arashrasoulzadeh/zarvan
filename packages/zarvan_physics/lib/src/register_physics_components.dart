import 'package:zarvan_core/zarvan_core.dart' show World;

import 'physics/joint.dart';
import 'physics/level_mechanics.dart';

/// Registers the physics-specific components owned by this package.
///
/// Call this after `registerCoreComponents` when using joints, conveyors,
/// or teleporters. Shared components such as `Position`, `Velocity`,
/// `Collider`, and `TileMap` are registered by core.
void registerPhysicsComponents(World world) {
  registerJointComponents(world);
  registerLevelMechanicsComponents(world);
}
