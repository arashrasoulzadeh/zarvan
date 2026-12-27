import 'package:zarvan_core/zarvan_core.dart';
import 'raycast.dart';
import 'spatial_hash.dart';

/// Spatial questions on [World] without wiring a [SpatialHash] by hand.
extension WorldSpatial on World {
  /// The nearest collider a ray from ([fromX], [fromY]) to ([toX], [toY])
  /// hits, or null; [exclude] skips the caster. See [raycastEntities].
  RaycastHit? raycast(
    double fromX,
    double fromY,
    double toX,
    double toY, {
    EntityId? exclude,
    SpatialHash? spatialHash,
    double maxColliderRadius = 0,
  }) => raycastEntities(
    this,
    fromX: fromX,
    fromY: fromY,
    toX: toX,
    toY: toY,
    exclude: exclude,
    spatialHash: spatialHash,
    maxColliderRadius: maxColliderRadius,
  );

  /// Sweeps an AABB of half-extents ([halfWidth], [halfHeight]) along a segment.
  RaycastHit? boxCastEntities(
    double fromX,
    double fromY,
    double toX,
    double toY, {
    required double halfWidth,
    required double halfHeight,
    EntityId? exclude,
  }) => boxCast(
    this,
    fromX: fromX,
    fromY: fromY,
    toX: toX,
    toY: toY,
    halfWidth: halfWidth,
    halfHeight: halfHeight,
    exclude: exclude,
  );

  /// Sweeps a vertical capsule of [radius] and [halfHeight] along a segment.
  RaycastHit? capsuleCastEntities(
    double fromX,
    double fromY,
    double toX,
    double toY, {
    required double radius,
    required double halfHeight,
    EntityId? exclude,
  }) => capsuleCast(
    this,
    fromX: fromX,
    fromY: fromY,
    toX: toX,
    toY: toY,
    radius: radius,
    halfHeight: halfHeight,
    exclude: exclude,
  );

  /// Entities with a [Position] within [radius] of ([x], [y]), nearest first.
  ///
  /// When [spatialHash] is provided (populated with entity positions), scans
  /// only the grid cells overlapping the query circle's bounding box instead of
  /// every positioned entity in the world. Without it, performs a plain O(n)
  /// scan. [exclude] skips one entity.
  List<EntityId> findNear(
    double x,
    double y,
    double radius, {
    EntityId? exclude,
    SpatialHash? spatialHash,
  }) {
    final positions = componentsOf<Position>();
    final limit = radius * radius;
    final hits = <(double, EntityId)>[];
    if (spatialHash != null) {
      final invCell = 1.0 / spatialHash.cellSize;
      final minCx = ((x - radius) * invCell).floor();
      final maxCx = ((x + radius) * invCell).floor();
      final minCy = ((y - radius) * invCell).floor();
      final maxCy = ((y + radius) * invCell).floor();
      for (var cy = minCy; cy <= maxCy; cy++) {
        for (var cx = minCx; cx <= maxCx; cx++) {
          final bucket = spatialHash.bucketAtCell(cx, cy);
          if (bucket == null) continue;
          for (var i = 0; i < bucket.length; i++) {
            final id = bucket[i];
            if (id == exclude) continue;
            final p = positions.get(id);
            if (p == null) continue;
            final dx = p.x - x, dy = p.y - y;
            final d = dx * dx + dy * dy;
            if (d <= limit) hits.add((d, id));
          }
        }
      }
    } else {
      for (var i = 0; i < positions.length; i++) {
        final id = positions.entityAt(i);
        if (id == exclude) continue;
        final p = positions.denseAt(i);
        final dx = p.x - x, dy = p.y - y;
        final d = dx * dx + dy * dy;
        if (d <= limit) hits.add((d, id));
      }
    }
    hits.sort((a, b) {
      final c = a.$1.compareTo(b.$1);
      return c != 0 ? c : a.$2.compareTo(b.$2);
    });
    return [for (final h in hits) h.$2];
  }
}
