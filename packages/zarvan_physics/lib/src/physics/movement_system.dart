
import 'package:zarvan_core/zarvan_core.dart';
/// Integrates Position by Velocity and bounces entities off world bounds.
/// Iterates the smaller of the two stores' dense arrays for cache-friendly
/// access, skipping entities that lack the other component.
class MovementSystem implements System {
  @override
  String get name => 'movement';

  @override
  void update(World world, double dt) {
    final positions = world.componentsOf<Position>();
    final velocities = world.componentsOf<Velocity>();
    final colliders = world.componentsOf<Collider>();
    final hasColliders = colliders.length > 0;
    final worldW = world.width;
    final worldH = world.height;

    for (var i = 0; i < velocities.length; i++) {
      final entity = velocities.entityAt(i);
      final pos = positions.get(entity);
      if (pos == null) continue;
      final vel = velocities.denseAt(i);
      final radius = hasColliders ? (colliders.get(entity)?.radius ?? 0.0) : 0.0;

      var x = pos.x + vel.x * dt;
      var y = pos.y + vel.y * dt;

      final maxX = worldW - radius;
      if (x < radius) {
        vel.x = -vel.x;
        x = radius;
      } else if (x > maxX) {
        vel.x = -vel.x;
        x = maxX;
      }
      final maxY = worldH - radius;
      if (y < radius) {
        vel.y = -vel.y;
        y = radius;
      } else if (y > maxY) {
        vel.y = -vel.y;
        y = maxY;
      }
      pos.x = x;
      pos.y = y;
    }
  }
}
