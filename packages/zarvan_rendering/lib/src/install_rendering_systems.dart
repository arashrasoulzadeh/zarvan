import 'dart:math';

import 'package:zarvan_core/zarvan_core.dart';

import 'rendering/particle_system.dart';

/// Installs the renderer-owned particle simulation system.
///
/// The system uses a random stream derived from `world.seed`, so a seeded
/// world emits the same particles across runs. Generic timing belongs to Core;
/// call `SystemPresets.core` separately if the world needs its tween system.
void installRenderingSystems(World world) {
  world.addSystem(
    ParticleSystem(random: Random(world.seed)),
    phase: SystemPhase.late,
  );
}
