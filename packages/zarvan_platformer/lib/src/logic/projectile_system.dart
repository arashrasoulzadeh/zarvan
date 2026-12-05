import 'dart:math' as math;
import 'package:zarvan_physics/zarvan_physics.dart';

import 'package:zarvan_core/zarvan_core.dart';

import 'health.dart';
import 'projectile.dart';

/// Sweeps moving projectiles against damageable targets, ages each one,
/// and destroys it once `elapsed` reaches `lifetimeSeconds`. Collision
/// events still flow through `CollisionEvent` and
/// `installProjectileDamage`; wall/tile collision remains game-specific.
class ProjectileSystem implements System {
  @override
  String get name => 'projectile';

  @override
  void update(World world, double dt) {
    final projectiles = world.componentsOf<Projectile>();
    final positions = world.componentsOf<Position>();
    final colliders = world.componentsOf<Collider>();
    final health = world.componentsOf<Health>();
    final expired = <EntityId>[];
    for (var i = 0; i < projectiles.length; i++) {
      final id = projectiles.entityAt(i);
      final projectile = projectiles.denseAt(i);
      final position = positions.get(id);
      final projectileCollider = colliders.get(id);
      final previous = projectile.previousPosition;

      if (position != null && projectileCollider != null && previous != null) {
        final hits = <({double t, EntityId id})>[];
        for (var j = 0; j < health.length; j++) {
          final targetId = health.entityAt(j);
          if (targetId == projectile.owner) continue;
          final targetPosition = positions.get(targetId);
          final targetCollider = colliders.get(targetId);
          if (targetPosition == null || targetCollider == null) continue;
          if ((projectileCollider.collisionGroup &
                      targetCollider.collisionMask) ==
                  0 ||
              (targetCollider.collisionGroup &
                      projectileCollider.collisionMask) ==
                  0) {
            continue;
          }

          final t = _segmentCircleHit(
            previous.x,
            previous.y,
            position.x,
            position.y,
            targetPosition.x,
            targetPosition.y,
            projectileCollider.radius + targetCollider.radius,
          );
          if (t != null) hits.add((t: t, id: targetId));
        }
        hits.sort((a, b) => a.t.compareTo(b.t));
        for (final hit in hits) {
          world.events.emit(CollisionEvent(id, hit.id));
        }
        projectile.previousPosition = Position(position.x, position.y);
      } else if (position != null) {
        // Components added by hand or restored from a save have no prior
        // runtime sample. Start tracking now without inventing a path.
        projectile.previousPosition = Position(position.x, position.y);
      }

      projectile.elapsed += dt;
      if (projectile.elapsed >= projectile.lifetimeSeconds) {
        expired.add(id);
      }
    }
    // Destroyed after the scan, not inline -- World.destroy triggers a
    // swap-remove in every component store, which would otherwise
    // shuffle indices out from under this loop mid-iteration (same
    // reasoning as ParticleSystem's _age).
    for (final id in expired) {
      world.destroy(id);
    }
  }

  /// Returns the first normalized time the segment enters the circle, or
  /// null if the segment misses it. A zero-length segment still detects an
  /// overlap at the current point.
  double? _segmentCircleHit(
    double startX,
    double startY,
    double endX,
    double endY,
    double centerX,
    double centerY,
    double radius,
  ) {
    final dx = endX - startX;
    final dy = endY - startY;
    final offsetX = startX - centerX;
    final offsetY = startY - centerY;
    final c = offsetX * offsetX + offsetY * offsetY - radius * radius;
    if (c <= 0) return 0;

    final a = dx * dx + dy * dy;
    if (a == 0) return null;
    final b = 2 * (offsetX * dx + offsetY * dy);
    final discriminant = b * b - 4 * a * c;
    if (discriminant < 0) return null;
    final t = (-b - math.sqrt(discriminant)) / (2 * a);
    return t >= 0 && t <= 1 ? t : null;
  }
}
