import 'dart:math';
import 'dart:typed_data';

import 'package:zarvan_core/zarvan_core.dart';

import 'geometry_2d.dart';
import 'rigid_body_2d.dart';
import 'spatial_hash.dart';
/// Where a ray first hit something — a `TileMap` cell (`raycastTileMap`)
/// or an entity (`raycastEntities`). [entity] is set only for the
/// latter; a tile hit has no entity of its own (the `TileMap`'s own
/// entity isn't what was "hit," a specific cell was).
class RaycastHit {
  final double x;
  final double y;
  final double distance;
  final EntityId? entity;

  /// Unit surface normal X component at the hit point (0 when unavailable).
  final double normalX;

  /// Unit surface normal Y component at the hit point (0 when unavailable).
  final double normalY;

  RaycastHit({
    required this.x,
    required this.y,
    required this.distance,
    this.entity,
    this.normalX = 0,
    this.normalY = 0,
  });
}

/// Walks the grid cells a ray from ([fromX], [fromY]) to ([toX], [toY])
/// passes through, in order (a standard grid-DDA / "Amanatides & Woo"
/// traversal — checks every cell the ray actually crosses, so it can't
/// tunnel through a thin wall the way naively sampling points along the
/// segment at fixed intervals could), returning the first solid tile it
/// hits, or `null` if the ray reaches [toX]/[toY] without hitting one.
/// [origin] is the `TileMap` entity's own `Position` (the grid's
/// world-space top-left corner) — the same value `TileCollisionSystem`
/// reads.
///
/// Only `solidTileIds` block by default; pass [blockOneWay] to also
/// stop at a one-way tile (rarely what you want for a line-of-sight
/// check, since a one-way platform is meant to be seen/shot through
/// from below — off by default for that reason). Slope tiles never
/// block a raycast — they're a walkable-surface concept (see
/// `zarvan_gameplay`'s `resolveSlopeCircleAabb`), not a wall.
RaycastHit? raycastTileMap(
  TileMap map,
  Position origin,
  double fromX,
  double fromY,
  double toX,
  double toY, {
  bool blockOneWay = false,
}) {
  final localFromX = fromX - origin.x;
  final localFromY = fromY - origin.y;
  final dx = (toX - origin.x) - localFromX;
  final dy = (toY - origin.y) - localFromY;
  if (dx == 0 && dy == 0) return null;

  var col = (localFromX / map.tileWidth).floor();
  var row = (localFromY / map.tileHeight).floor();
  final endCol = ((toX - origin.x) / map.tileWidth).floor();
  final endRow = ((toY - origin.y) / map.tileHeight).floor();

  final stepX = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
  final stepY = dy > 0 ? 1 : (dy < 0 ? -1 : 0);

  double tMaxX, tDeltaX;
  if (dx != 0) {
    final nextBoundaryX = (stepX > 0 ? col + 1 : col) * map.tileWidth;
    tMaxX = (nextBoundaryX - localFromX) / dx;
    tDeltaX = map.tileWidth / dx.abs();
  } else {
    tMaxX = double.infinity;
    tDeltaX = double.infinity;
  }
  double tMaxY, tDeltaY;
  if (dy != 0) {
    final nextBoundaryY = (stepY > 0 ? row + 1 : row) * map.tileHeight;
    tMaxY = (nextBoundaryY - localFromY) / dy;
    tDeltaY = map.tileHeight / dy.abs();
  } else {
    tMaxY = double.infinity;
    tDeltaY = double.infinity;
  }

  final totalDistance = sqrt(dx * dx + dy * dy);
  var t = 0.0;
  var hitNormalX = 0.0;
  var hitNormalY = 0.0;
  while (true) {
    final tileId = map.tileAt(col, row);
    final blocks =
        map.solidTileIds.contains(tileId) ||
        (blockOneWay && map.oneWayTileIds.contains(tileId));
    if (blocks) {
      return RaycastHit(
        x: fromX + dx * t,
        y: fromY + dy * t,
        distance: totalDistance * t,
        normalX: hitNormalX,
        normalY: hitNormalY,
      );
    }
    if (col == endCol && row == endRow) return null;
    // A ray passing exactly (or nearly) through a grid corner has
    // tMaxX == tMaxY — which axis "wins" a strict < comparison there
    // is decided by float noise alone, and for a ray whose origin
    // moves continuously (e.g. a Light2D following a walking entity)
    // that noise flips sign from one call to the next, sending the
    // traversal down a different sequence of tiles for a
    // near-identical origin and producing a visibly jittering hit
    // distance. Stepping *both* axes together whenever they're this
    // close collapses the tie into one deterministic case instead of
    // an unstable point comparison — the corner tile diagonally ahead
    // gets tested either way, so this doesn't change which tile can
    // block the ray, only removes the frame-to-frame instability in
    // which of two equally-valid traversal orders gets there.
    const cornerEpsilon = 1e-6;
    final nearCorner = (tMaxX - tMaxY).abs() < cornerEpsilon;
    if (nearCorner) {
      t = tMaxX < tMaxY ? tMaxX : tMaxY;
      if (t > 1) return null;
      col += stepX;
      row += stepY;
      tMaxX += tDeltaX;
      tMaxY += tDeltaY;
      final inv = (stepX != 0 && stepY != 0) ? 0.7071067811865476 : 1.0;
      hitNormalX = -stepX * inv;
      hitNormalY = -stepY * inv;
    } else if (tMaxX < tMaxY) {
      t = tMaxX;
      if (t > 1) return null;
      col += stepX;
      tMaxX += tDeltaX;
      hitNormalX = -stepX.toDouble();
      hitNormalY = 0.0;
    } else {
      t = tMaxY;
      if (t > 1) return null;
      row += stepY;
      tMaxY += tDeltaY;
      hitNormalX = 0.0;
      hitNormalY = -stepY.toDouble();
    }
  }
}

/// Finds the nearest `Collider` entity a ray from ([fromX], [fromY]) to
/// ([toX], [toY]) intersects (standard ray-vs-circle math), or `null`
/// if it misses everything. Pass [exclude] to skip an entity (typically
/// the one casting the ray, so it doesn't hit itself).
///
/// When [spatialHash] is provided (populated with collider entity positions),
/// traverses only the grid cells crossed by the ray (plus a cell margin derived
/// from [maxColliderRadius]) instead of scanning every collider in the world.
RaycastHit? raycastEntities(
  World world, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  EntityId? exclude,
  SpatialHash? spatialHash,
  double maxColliderRadius = 0,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();

  final dx = toX - fromX;
  final dy = toY - fromY;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-9) return null;
  final invLenSq = 1.0 / lenSq;

  EntityId? bestEntity;
  var bestT = double.infinity;

  if (spatialHash != null) {
    final cellSize = spatialHash.cellSize;
    final invCell = 1.0 / cellSize;
    var col = (fromX * invCell).floor();
    var row = (fromY * invCell).floor();
    final endCol = (toX * invCell).floor();
    final endRow = (toY * invCell).floor();

    final margin = maxColliderRadius > 0
        ? (maxColliderRadius * invCell).ceil()
        : 0;
    final marginT = margin > 0
        ? (margin * cellSize) / sqrt(lenSq)
        : 0.0;

    final stepX = dx > 0 ? 1 : (dx < 0 ? -1 : 0);
    final stepY = dy > 0 ? 1 : (dy < 0 ? -1 : 0);

    double tMaxX, tDeltaX;
    if (dx != 0) {
      final nextBoundaryX = (stepX > 0 ? col + 1 : col) * cellSize;
      tMaxX = (nextBoundaryX - fromX) / dx;
      tDeltaX = cellSize / dx.abs();
    } else {
      tMaxX = double.infinity;
      tDeltaX = double.infinity;
    }

    double tMaxY, tDeltaY;
    if (dy != 0) {
      final nextBoundaryY = (stepY > 0 ? row + 1 : row) * cellSize;
      tMaxY = (nextBoundaryY - fromY) / dy;
      tDeltaY = cellSize / dy.abs();
    } else {
      tMaxY = double.infinity;
      tDeltaY = double.infinity;
    }

    void testCell(int cx, int cy) {
      final bucket = spatialHash.bucketAtCell(cx, cy);
      if (bucket == null) return;
      for (var i = 0; i < bucket.length; i++) {
        final entity = bucket[i];
        if (entity == exclude) continue;
        final collider = colliders.get(entity);
        if (collider == null) continue;
        final pos = positions.get(entity);
        if (pos == null) continue;
        final t = _raySphereT(
          fromX,
          fromY,
          dx,
          dy,
          lenSq,
          invLenSq,
          pos,
          collider.radius,
        );
        if (t != null && t < bestT) {
          bestT = t;
          bestEntity = entity;
        }
      }
    }

    var firstStep = true;
    var lastStepX = 0;
    var lastStepY = 0;
    while (true) {
      if (margin == 0) {
        testCell(col, row);
      } else if (firstStep) {
        firstStep = false;
        for (var oy = -margin; oy <= margin; oy++) {
          for (var ox = -margin; ox <= margin; ox++) {
            testCell(col + ox, row + oy);
          }
        }
      } else if (lastStepX != 0) {
        final edgeX = col + margin * lastStepX;
        for (var oy = -margin; oy <= margin; oy++) {
          testCell(edgeX, row + oy);
        }
      } else if (lastStepY != 0) {
        final edgeY = row + margin * lastStepY;
        for (var ox = -margin; ox <= margin; ox++) {
          testCell(col + ox, edgeY);
        }
      }
      if (col == endCol && row == endRow) break;
      final nextT = tMaxX < tMaxY ? tMaxX : tMaxY;
      if (nextT > 1.0 || (bestEntity != null && nextT - marginT > bestT)) {
        break;
      }
      if (tMaxX < tMaxY) {
        col += stepX;
        tMaxX += tDeltaX;
        lastStepX = stepX;
        lastStepY = 0;
      } else {
        row += stepY;
        tMaxY += tDeltaY;
        lastStepX = 0;
        lastStepY = stepY;
      }
    }
  } else {
    for (var i = 0; i < colliders.length; i++) {
      final entity = colliders.entityAt(i);
      if (entity == exclude) continue;
      final pos = positions.get(entity);
      if (pos == null) continue;
      final radius = colliders.denseAt(i).radius;

      final t = _raySphereT(fromX, fromY, dx, dy, lenSq, invLenSq, pos, radius);
      if (t != null && t < bestT) {
        bestT = t;
        bestEntity = entity;
      }
    }
  }

  final hitEntity = bestEntity;
  if (hitEntity == null) return null;
  final hitX = fromX + dx * bestT;
  final hitY = fromY + dy * bestT;
  final center = positions.get(hitEntity)!;
  final nx = hitX - center.x;
  final ny = hitY - center.y;
  final nLen = sqrt(nx * nx + ny * ny);
  return RaycastHit(
    x: hitX,
    y: hitY,
    distance: sqrt(lenSq) * bestT,
    entity: hitEntity,
    normalX: nLen > 1e-9 ? nx / nLen : 0.0,
    normalY: nLen > 1e-9 ? ny / nLen : 0.0,
  );
}

/// Finds all `Collider` entities intersected by a ray from ([fromX], [fromY])
/// to ([toX], [toY]), sorted nearest-first with unit surface normals.
List<RaycastHit> raycastEntitiesAll(
  World world, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final dx = toX - fromX;
  final dy = toY - fromY;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-9) return const [];
  final invLenSq = 1.0 / lenSq;
  final totalLen = sqrt(lenSq);

  final hits = <RaycastHit>[];
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final radius = colliders.denseAt(i).radius;
    final t = _raySphereT(fromX, fromY, dx, dy, lenSq, invLenSq, pos, radius);
    if (t == null) continue;
    final hitX = fromX + dx * t;
    final hitY = fromY + dy * t;
    final nx = hitX - pos.x;
    final ny = hitY - pos.y;
    final nLen = sqrt(nx * nx + ny * ny);
    hits.add(
      RaycastHit(
        x: hitX,
        y: hitY,
        distance: totalLen * t,
        entity: entity,
        normalX: nLen > 1e-9 ? nx / nLen : 0.0,
        normalY: nLen > 1e-9 ? ny / nLen : 0.0,
      ),
    );
  }
  hits.sort((a, b) => a.distance.compareTo(b.distance));
  return hits;
}

/// Tests a ray from ([fromX], [fromY]) to ([toX], [toY]) against an
/// axis-aligned rectangle `[minX, minY, maxX, maxY]` using the slab method.
/// Returns the first hit with its unit surface normal, or `null` if missed.
RaycastHit? raycastAabb({
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  required double minX,
  required double minY,
  required double maxX,
  required double maxY,
}) {
  final dx = toX - fromX;
  final dy = toY - fromY;
  var tMin = 0.0;
  var tMax = 1.0;
  var normalX = 0.0;
  var normalY = 0.0;

  if (dx.abs() < 1e-12) {
    if (fromX < minX || fromX > maxX) return null;
  } else {
    final invD = 1.0 / dx;
    var t1 = (minX - fromX) * invD;
    var t2 = (maxX - fromX) * invD;
    var nSign = -1.0;
    if (t1 > t2) {
      final tmp = t1;
      t1 = t2;
      t2 = tmp;
      nSign = 1.0;
    }
    if (t1 > tMin) {
      tMin = t1;
      normalX = nSign;
      normalY = 0.0;
    }
    if (t2 < tMax) tMax = t2;
    if (tMin > tMax) return null;
  }

  if (dy.abs() < 1e-12) {
    if (fromY < minY || fromY > maxY) return null;
  } else {
    final invD = 1.0 / dy;
    var t1 = (minY - fromY) * invD;
    var t2 = (maxY - fromY) * invD;
    var nSign = -1.0;
    if (t1 > t2) {
      final tmp = t1;
      t1 = t2;
      t2 = tmp;
      nSign = 1.0;
    }
    if (t1 > tMin) {
      tMin = t1;
      normalX = 0.0;
      normalY = nSign;
    }
    if (t2 < tMax) tMax = t2;
    if (tMin > tMax) return null;
  }

  if (tMin < 0 || tMin > 1) return null;
  return RaycastHit(
    x: fromX + dx * tMin,
    y: fromY + dy * tMin,
    distance: sqrt(dx * dx + dy * dy) * tMin,
    normalX: normalX,
    normalY: normalY,
  );
}

/// Returns all `Collider` entities overlapping a circle centered at
/// ([cx], [cy]) with [radius], sorted nearest-first.
List<EntityId> queryCircle(
  World world, {
  required double cx,
  required double cy,
  required double radius,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final matches = <(EntityId, double)>[];
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final rSum = radius + colliders.denseAt(i).radius;
    final dx = pos.x - cx;
    final dy = pos.y - cy;
    final dSq = dx * dx + dy * dy;
    if (dSq <= rSum * rSum) {
      matches.add((entity, dSq));
    }
  }
  matches.sort((a, b) => a.$2.compareTo(b.$2));
  return [for (final m in matches) m.$1];
}

/// Returns all `Collider` entities overlapping the axis-aligned rectangle
/// `[minX, minY, maxX, maxY]` (circle-vs-AABB test), sorted by entity ID for
/// deterministic iteration order.
List<EntityId> queryAabb(
  World world, {
  required double minX,
  required double minY,
  required double maxX,
  required double maxY,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final matches = <EntityId>[];
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final r = colliders.denseAt(i).radius;
    final closestX = pos.x.clamp(minX, maxX);
    final closestY = pos.y.clamp(minY, maxY);
    final dx = pos.x - closestX;
    final dy = pos.y - closestY;
    if (dx * dx + dy * dy <= r * r) {
      matches.add(entity);
    }
  }
  matches.sort();
  return matches;
}

/// Returns all `Collider` entities overlapping a closed polygon defined by
/// vertex coordinates [xs] and [ys] (same length, `>= 3`), sorted by entity ID.
///
/// Tests whether each collider's center lies inside the polygon (via
/// `pointInClosedTrail2D`) or within its `radius` of any polygon edge.
List<EntityId> queryPolygon(
  World world, {
  required Float64List xs,
  required Float64List ys,
  EntityId? exclude,
}) {
  final n = xs.length;
  if (n < 3 || ys.length != n) return const [];
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final matches = <EntityId>[];

  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    if (pointInClosedTrail2D(
      pos.x,
      pos.y,
      xs,
      ys,
      startIndex: 0,
      endIndex: n,
      closeX: xs[0],
      closeY: ys[0],
    )) {
      matches.add(entity);
      continue;
    }
    final rSq = colliders.denseAt(i).radius * colliders.denseAt(i).radius;
    var hit = false;
    for (var j = 0; j < n; j++) {
      final k = (j + 1) % n;
      final ex = xs[k] - xs[j];
      final ey = ys[k] - ys[j];
      final eLenSq = ex * ex + ey * ey;
      final t = eLenSq > 1e-12
          ? (((pos.x - xs[j]) * ex + (pos.y - ys[j]) * ey) / eLenSq).clamp(0.0, 1.0)
          : 0.0;
      final cx = xs[j] + ex * t;
      final cy = ys[j] + ey * t;
      final dx = pos.x - cx;
      final dy = pos.y - cy;
      if (dx * dx + dy * dy <= rSq) {
        hit = true;
        break;
      }
    }
    if (hit) matches.add(entity);
  }
  matches.sort();
  return matches;
}

/// Sweeps a circle of [radius] from ([fromX], [fromY]) to ([toX], [toY])
/// against all `Collider` entities (Minkowski sum circle-vs-circle test),
/// returning the nearest contact with its surface normal, or `null` if missed.
RaycastHit? circleCast(
  World world, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  required double radius,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final dx = toX - fromX;
  final dy = toY - fromY;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-9) return null;
  final invLenSq = 1.0 / lenSq;
  final totalLen = sqrt(lenSq);

  EntityId? bestEntity;
  var bestT = double.infinity;
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final combinedR = colliders.denseAt(i).radius + radius;
    final t = _raySphereT(fromX, fromY, dx, dy, lenSq, invLenSq, pos, combinedR);
    if (t != null && t < bestT) {
      bestT = t;
      bestEntity = entity;
    }
  }
  final hitEntity = bestEntity;
  if (hitEntity == null) return null;
  final center = positions.get(hitEntity)!;
  final hitCenterX = fromX + dx * bestT;
  final hitCenterY = fromY + dy * bestT;
  final nx = hitCenterX - center.x;
  final ny = hitCenterY - center.y;
  final nLen = sqrt(nx * nx + ny * ny);
  final unx = nLen > 1e-9 ? nx / nLen : 0.0;
  final uny = nLen > 1e-9 ? ny / nLen : 0.0;
  final rTarget = colliders.get(hitEntity)!.radius;
  return RaycastHit(
    x: center.x + unx * rTarget,
    y: center.y + uny * rTarget,
    distance: totalLen * bestT,
    entity: hitEntity,
    normalX: unx,
    normalY: uny,
  );
}

/// Sweeps an axis-aligned box of half-extents ([halfWidth], [halfHeight])
/// from ([fromX], [fromY]) to ([toX], [toY]) against all `Collider` entities,
/// returning the nearest hit with unit surface normal, or `null` if missed.
RaycastHit? boxCast(
  World world, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  required double halfWidth,
  required double halfHeight,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  RaycastHit? best;
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final col = colliders.denseAt(i);
    final padX = col.shape == ColliderShape.aabb
        ? col.halfWidth + halfWidth
        : col.boundingRadius + halfWidth;
    final padY = col.shape == ColliderShape.aabb
        ? col.halfHeight + halfHeight
        : col.boundingRadius + halfHeight;
    final hit = raycastAabb(
      fromX: fromX,
      fromY: fromY,
      toX: toX,
      toY: toY,
      minX: pos.x - padX,
      minY: pos.y - padY,
      maxX: pos.x + padX,
      maxY: pos.y + padY,
    );
    if (hit != null && (best == null || hit.distance < best.distance)) {
      best = RaycastHit(
        x: hit.x,
        y: hit.y,
        distance: hit.distance,
        entity: entity,
        normalX: hit.normalX,
        normalY: hit.normalY,
      );
    }
  }
  return best;
}

/// Sweeps a vertical capsule of [radius] and segment half-length [halfHeight]
/// from ([fromX], [fromY]) to ([toX], [toY]) against all `Collider` entities,
/// returning the nearest hit with unit surface normal, or `null` if missed.
RaycastHit? capsuleCast(
  World world, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  required double radius,
  required double halfHeight,
  EntityId? exclude,
}) {
  final positions = world.componentsOf<Position>();
  final colliders = world.componentsOf<Collider>();
  final dx = toX - fromX;
  final dy = toY - fromY;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-9) return null;
  final invLenSq = 1.0 / lenSq;
  final totalLen = sqrt(lenSq);

  RaycastHit? best;
  for (var i = 0; i < colliders.length; i++) {
    final entity = colliders.entityAt(i);
    if (entity == exclude) continue;
    final pos = positions.get(entity);
    if (pos == null) continue;
    final rTarget = colliders.denseAt(i).boundingRadius;
    final combinedR = rTarget + radius;

    // Test top hemisphere, bottom hemisphere, and middle vertical slab.
    final candidates = <RaycastHit>[];
    for (final oy in [-halfHeight, halfHeight]) {
      final t = _raySphereT(
        fromX,
        fromY + oy,
        dx,
        dy,
        lenSq,
        invLenSq,
        pos,
        combinedR,
      );
      if (t != null) {
        final hx = fromX + dx * t;
        final hy = (fromY + oy) + dy * t;
        final nx = hx - pos.x;
        final ny = hy - pos.y;
        final nLen = sqrt(nx * nx + ny * ny);
        final unx = nLen > 1e-9 ? nx / nLen : 0.0;
        final uny = nLen > 1e-9 ? ny / nLen : 0.0;
        candidates.add(
          RaycastHit(
            x: pos.x + unx * rTarget,
            y: pos.y + uny * rTarget,
            distance: totalLen * t,
            entity: entity,
            normalX: unx,
            normalY: uny,
          ),
        );
      }
    }
    final slab = raycastAabb(
      fromX: fromX,
      fromY: fromY,
      toX: toX,
      toY: toY,
      minX: pos.x - combinedR,
      minY: pos.y - (halfHeight + rTarget),
      maxX: pos.x + combinedR,
      maxY: pos.y + (halfHeight + rTarget),
    );
    if (slab != null) {
      candidates.add(
        RaycastHit(
          x: slab.x,
          y: slab.y,
          distance: slab.distance,
          entity: entity,
          normalX: slab.normalX,
          normalY: slab.normalY,
        ),
      );
    }

    for (final c in candidates) {
      if (best == null || c.distance < best.distance) {
        best = c;
      }
    }
  }
  return best;
}

/// Hit result produced by [raycastRigidBodies].
class RigidBodyRaycastHit {
  const RigidBodyRaycastHit({
    required this.body,
    required this.x,
    required this.y,
    required this.distance,
    required this.normalX,
    required this.normalY,
  });

  final RigidBody2D body;
  final double x;
  final double y;
  final double distance;
  final double normalX;
  final double normalY;
}

/// Raycasts from ([fromX], [fromY]) to ([toX], [toY]) against all bodies in
/// [rigidWorld], returning the nearest hit with its unit surface normal.
RigidBodyRaycastHit? raycastRigidBodies(
  RigidBodyWorld2D rigidWorld, {
  required double fromX,
  required double fromY,
  required double toX,
  required double toY,
  RigidBody2D? exclude,
}) {
  final dx = toX - fromX;
  final dy = toY - fromY;
  final lenSq = dx * dx + dy * dy;
  if (lenSq < 1e-9) return null;
  final invLenSq = 1.0 / lenSq;
  final totalLen = sqrt(lenSq);

  RigidBodyRaycastHit? best;
  for (final body in rigidWorld.bodies) {
    if (identical(body, exclude)) continue;
    final shape = body.shape;
    if (shape != null && shape.shape == ColliderShape.aabb) {
      final hit = raycastAabb(
        fromX: fromX,
        fromY: fromY,
        toX: toX,
        toY: toY,
        minX: body.x - shape.halfWidth,
        minY: body.y - shape.halfHeight,
        maxX: body.x + shape.halfWidth,
        maxY: body.y + shape.halfHeight,
      );
      if (hit != null && (best == null || hit.distance < best.distance)) {
        best = RigidBodyRaycastHit(
          body: body,
          x: hit.x,
          y: hit.y,
          distance: hit.distance,
          normalX: hit.normalX,
          normalY: hit.normalY,
        );
      }
      continue;
    }

    final r = body.effectiveRadius;
    final t = _raySphereT(
      fromX,
      fromY,
      dx,
      dy,
      lenSq,
      invLenSq,
      Position(body.x, body.y),
      r,
    );
    if (t == null) continue;
    final dist = totalLen * t;
    if (best != null && dist >= best.distance) continue;
    final hx = fromX + dx * t;
    final hy = fromY + dy * t;
    final nx = hx - body.x;
    final ny = hy - body.y;
    final nLen = sqrt(nx * nx + ny * ny);
    best = RigidBodyRaycastHit(
      body: body,
      x: hx,
      y: hy,
      distance: dist,
      normalX: nLen > 1e-9 ? nx / nLen : 0.0,
      normalY: nLen > 1e-9 ? ny / nLen : 0.0,
    );
  }
  return best;
}

/// The segment-parameter `t` (0..1 along `from` -> `from + (dx,dy)`)
/// where the ray first enters [center]'s circle of [radius], or `null`
/// if it never does (including entirely behind `from` or past the
/// segment's end).
double? _raySphereT(
  double fromX,
  double fromY,
  double dx,
  double dy,
  double lenSq,
  double invLenSq,
  Position center,
  double radius,
) {
  final ocx = fromX - center.x;
  final ocy = fromY - center.y;
  final halfB = ocx * dx + ocy * dy;
  final c = ocx * ocx + ocy * ocy - radius * radius;
  final discriminant = halfB * halfB - lenSq * c;
  if (discriminant < 0) return null;

  final sqrtDisc = sqrt(discriminant);
  var t = (-halfB - sqrtDisc) * invLenSq;
  if (t < 0) {
    t = (-halfB + sqrtDisc) * invLenSq; // `from` may already be inside the circle
  }
  if (t < 0 || t > 1) return null;
  return t;
}
