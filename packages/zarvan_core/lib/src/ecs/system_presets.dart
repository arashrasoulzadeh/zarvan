import '../ai/ai_system.dart';
import '../rendering/tween_system.dart';
import 'behavior.dart';
import 'countdown_timer.dart';
import 'world_view.dart';
import 'world.dart';

/// Ready-made groups of systems, added in a verified order with one call.
///
/// Genre-specific presets already exist where the genre's code lives:
/// `installPlatformerSystems` (zarvan_platformer) and `installStrategySystems`
/// (zarvan_strategy); their orders are pinned by golden tests. Core cannot
/// depend on them, so this class covers only what is genre-general.
abstract final class SystemPresets {
  /// Adds engine-level systems: timers, optional AI and generic tweens.
  /// Install movement/collision behavior with `installPhysicsSystems` from
  /// `zarvan_physics`.
  ///
  /// Pass [behaviors] to also run entity AI (`AIState` components).
  /// Components are not registered here: call `registerCoreComponents` first
  /// (or use `GameBuilder`, which does both).
  ///
  /// Order, with phases: `countdownTimer`, `ai` (pre-physics); `tween`
  /// (physics). Physics ordering is installed and
  /// validated by `zarvan_physics`.
  static void core(
    World world, {
    BehaviorRegistry? behaviors,
    LineOfSightCheck? lineOfSight,
  }) {
    world.addSystem(CountdownTimerSystem(), phase: SystemPhase.prePhysics);
    if (behaviors != null) {
      world.addSystem(
        AISystem(behaviors, lineOfSight: lineOfSight),
        phase: SystemPhase.prePhysics,
      );
    }
    world.addSystem(TweenSystem());
  }
}
