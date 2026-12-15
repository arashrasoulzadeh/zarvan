
import 'package:zarvan_core/zarvan_core.dart';
/// Sets a `Pushable` entity's `Velocity.x` from whether something solid
/// is currently overlapping it horizontally — see `Pushable`'s doc
/// comment for the "no wall-blocking here, pair with
/// `PlatformerController` for that" design. Any other `Collider`
/// entity can push (not just the player), matching how a pushed crate
/// doesn't care whether it's the player or an enemy shoving it.
///
/// Only counts a pusher roughly at the same height (within the
/// pushable's own radius vertically) as actually pushing — otherwise a
/// player jumping over a crate, or one resting on a much taller stack,
/// would "push" it purely from an overlap that isn't really a
/// horizontal shove. Pushed from both sides at once cancels out to no
/// movement, the same as a real object squeezed between two pushers.
///
/// Harmless (a no-op loop) in a world with no `Pushable` entities, so
/// it's fine to always register alongside other genre-general systems.
class PushableSystem implements System {
  @override
  String get name => 'pushable';

  @override
  void update(World world, double dt) {
    final pushables = world.componentsOf<Pushable>();
    if (pushables.length == 0) return;
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final colliders = world.componentsOf<Collider>();
    final colliderCount = colliders.length;

    for (var i = 0; i < pushables.length; i++) {
      final entity = pushables.entityAt(i);
      final pushable = pushables.denseAt(i);
      final pos = positions.get(entity);
      final vel = velocities.get(entity);
      final collider = colliders.get(entity);
      if (pos == null || vel == null || collider == null) continue;

      final px = pos.x;
      final py = pos.y;
      final r = collider.radius;
      var pushDirection = 0;
      for (var j = 0; j < colliderCount; j++) {
        final other = colliders.entityAt(j);
        if (other == entity) continue;
        final otherPos = positions.get(other);
        if (otherPos == null) continue;

        final dy = py - otherPos.y;
        if (dy > r || dy < -r) continue; // not roughly level

        final dx = px - otherPos.x;
        if (dx == 0) continue;
        final minDist = r + colliders.denseAt(j).radius;
        if (dx >= minDist || dx <= -minDist) {
          continue; // not overlapping horizontally
        }

        pushDirection += dx > 0 ? 1 : -1;
      }

      vel.x = pushDirection == 0
          ? 0
          : pushable.pushSpeed * (pushDirection > 0 ? 1 : -1);
    }
  }
}
