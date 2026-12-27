import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';

/// Deterministic narrow-phase contact result between two 2D colliders.
///
/// The unit normal points from shape `a` toward shape `b`.
class Contact2D {
  const Contact2D({
    required this.normalX,
    required this.normalY,
    required this.penetration,
    required this.contactX,
    required this.contactY,
  });

  final double normalX;
  final double normalY;
  final double penetration;
  final double contactX;
  final double contactY;

  Contact2D get flipped => Contact2D(
    normalX: -normalX,
    normalY: -normalY,
    penetration: penetration,
    contactX: contactX,
    contactY: contactY,
  );
}

/// Tests any pair of [Collider] primitives centered at `(ax, ay)` and `(bx, by)`.
///
/// Supports circle, AABB, OBB, capsule, convex/concave polygon, segment/chain,
/// and compound shapes. Returns `null` when separated.
Contact2D? testColliderPair(
  Collider a,
  double ax,
  double ay,
  Collider b,
  double bx,
  double by,
) {
  if (a.shape == ColliderShape.compound) {
    final kids = a.children;
    if (kids == null) return null;
    Contact2D? deepest;
    for (final child in kids) {
      final hit = testColliderPair(child, ax, ay, b, bx, by);
      if (hit != null &&
          (deepest == null || hit.penetration > deepest.penetration)) {
        deepest = hit;
      }
    }
    return deepest;
  }
  if (b.shape == ColliderShape.compound) {
    return testColliderPair(b, bx, by, a, ax, ay)?.flipped;
  }

  // Circle vs Circle
  if (a.shape == ColliderShape.circle && b.shape == ColliderShape.circle) {
    return _circleVsCircle(ax, ay, a.radius, bx, by, b.radius);
  }

  // AABB vs AABB
  if (a.shape == ColliderShape.aabb && b.shape == ColliderShape.aabb) {
    return _aabbVsAabb(
      ax,
      ay,
      a.halfWidth,
      a.halfHeight,
      bx,
      by,
      b.halfWidth,
      b.halfHeight,
    );
  }

  // Circle vs AABB / OBB
  if (a.shape == ColliderShape.circle &&
      (b.shape == ColliderShape.aabb || b.shape == ColliderShape.obb)) {
    return _circleVsObb(
      ax,
      ay,
      a.radius,
      bx,
      by,
      b.halfWidth,
      b.halfHeight,
      b.shape == ColliderShape.obb ? b.angle : 0.0,
    );
  }
  if ((a.shape == ColliderShape.aabb || a.shape == ColliderShape.obb) &&
      b.shape == ColliderShape.circle) {
    return _circleVsObb(
      bx,
      by,
      b.radius,
      ax,
      ay,
      a.halfWidth,
      a.halfHeight,
      a.shape == ColliderShape.obb ? a.angle : 0.0,
    )?.flipped;
  }

  // Capsule vs Circle
  if (a.shape == ColliderShape.capsule && b.shape == ColliderShape.circle) {
    return _capsuleVsCircle(a, ax, ay, bx, by, b.radius);
  }
  if (a.shape == ColliderShape.circle && b.shape == ColliderShape.capsule) {
    return _capsuleVsCircle(b, bx, by, ax, ay, a.radius)?.flipped;
  }

  // Capsule vs Capsule
  if (a.shape == ColliderShape.capsule && b.shape == ColliderShape.capsule) {
    return _capsuleVsCapsule(a, ax, ay, b, bx, by);
  }

  // Segment chain vs Circle
  if (a.shape == ColliderShape.segment && b.shape == ColliderShape.circle) {
    return _segmentVsCircle(a, ax, ay, bx, by, b.radius);
  }
  if (a.shape == ColliderShape.circle && b.shape == ColliderShape.segment) {
    return _segmentVsCircle(b, bx, by, ax, ay, a.radius)?.flipped;
  }

  // General polygon / OBB / AABB SAT fallback
  final polyA = _asWorldPolygon(a, ax, ay);
  final polyB = _asWorldPolygon(b, bx, by);
  if (polyA != null && polyB != null) {
    return _polygonVsPolygon(polyA, polyB);
  }
  if (polyA != null && b.shape == ColliderShape.circle) {
    return _polygonVsCircle(polyA, bx, by, b.radius);
  }
  if (a.shape == ColliderShape.circle && polyB != null) {
    return _polygonVsCircle(polyB, ax, ay, a.radius)?.flipped;
  }

  // Bounding-circle fallback for exotic segment/capsule combos
  return _circleVsCircle(ax, ay, a.boundingRadius, bx, by, b.boundingRadius);
}

Contact2D? _circleVsCircle(
  double ax,
  double ay,
  double ar,
  double bx,
  double by,
  double br,
) {
  final dx = bx - ax;
  final dy = by - ay;
  final minDist = ar + br;
  final dSq = dx * dx + dy * dy;
  if (dSq >= minDist * minDist) return null;
  final d = dSq > 1e-12 ? math.sqrt(dSq) : 0.0;
  final nx = d > 1e-12 ? dx / d : 1.0;
  final ny = d > 1e-12 ? dy / d : 0.0;
  return Contact2D(
    normalX: nx,
    normalY: ny,
    penetration: minDist - d,
    contactX: ax + nx * ar,
    contactY: ay + ny * ar,
  );
}

Contact2D? _aabbVsAabb(
  double ax,
  double ay,
  double ahw,
  double ahh,
  double bx,
  double by,
  double bhw,
  double bhh,
) {
  final dx = bx - ax;
  final px = (ahw + bhw) - dx.abs();
  if (px <= 0) return null;
  final dy = by - ay;
  final py = (ahh + bhh) - dy.abs();
  if (py <= 0) return null;
  if (px < py) {
    final nx = dx < 0 ? -1.0 : 1.0;
    return Contact2D(
      normalX: nx,
      normalY: 0.0,
      penetration: px,
      contactX: ax + nx * ahw,
      contactY: (ay + by) * 0.5,
    );
  }
  final ny = dy < 0 ? -1.0 : 1.0;
  return Contact2D(
    normalX: 0.0,
    normalY: ny,
    penetration: py,
    contactX: (ax + bx) * 0.5,
    contactY: ay + ny * ahh,
  );
}

Contact2D? _circleVsObb(
  double cx,
  double cy,
  double r,
  double bx,
  double by,
  double hw,
  double hh,
  double angle,
) {
  final cosA = math.cos(-angle);
  final sinA = math.sin(-angle);
  final dx = cx - bx;
  final dy = cy - by;
  final localX = dx * cosA - dy * sinA;
  final localY = dx * sinA + dy * cosA;
  final clampedX = localX.clamp(-hw, hw);
  final clampedY = localY.clamp(-hh, hh);
  final diffX = localX - clampedX;
  final diffY = localY - clampedY;
  final dSq = diffX * diffX + diffY * diffY;
  if (dSq >= r * r) return null;

  double lnx, lny, pen;
  if (dSq > 1e-12) {
    final d = math.sqrt(dSq);
    lnx = -diffX / d;
    lny = -diffY / d;
    pen = r - d;
  } else {
    final penX = hw - localX.abs();
    final penY = hh - localY.abs();
    if (penX < penY) {
      lnx = localX < 0 ? 1.0 : -1.0;
      lny = 0.0;
      pen = penX + r;
    } else {
      lnx = 0.0;
      lny = localY < 0 ? 1.0 : -1.0;
      pen = penY + r;
    }
  }

  final cosW = math.cos(angle);
  final sinW = math.sin(angle);
  final wnx = lnx * cosW - lny * sinW;
  final wny = lnx * sinW + lny * cosW;
  final wcx = bx + clampedX * cosW - clampedY * sinW;
  final wcy = by + clampedX * sinW + clampedY * cosW;
  return Contact2D(
    normalX: wnx,
    normalY: wny,
    penetration: pen,
    contactX: wcx,
    contactY: wcy,
  );
}

((double, double), (double, double)) _capsuleEndpoints(
  Collider c,
  double x,
  double y,
) {
  final ux = -math.sin(c.angle) * c.halfHeight;
  final uy = math.cos(c.angle) * c.halfHeight;
  return ((x - ux, y - uy), (x + ux, y + uy));
}

(double, double) _closestPointOnSegment(
  double px,
  double py,
  double ax,
  double ay,
  double bx,
  double by,
) {
  final ex = bx - ax;
  final ey = by - ay;
  final lenSq = ex * ex + ey * ey;
  if (lenSq < 1e-12) return (ax, ay);
  final t = (((px - ax) * ex + (py - ay) * ey) / lenSq).clamp(0.0, 1.0);
  return (ax + ex * t, ay + ey * t);
}

Contact2D? _capsuleVsCircle(
  Collider cap,
  double ax,
  double ay,
  double bx,
  double by,
  double br,
) {
  final (p0, p1) = _capsuleEndpoints(cap, ax, ay);
  final (cx, cy) = _closestPointOnSegment(bx, by, p0.$1, p0.$2, p1.$1, p1.$2);
  return _circleVsCircle(cx, cy, cap.radius, bx, by, br);
}

Contact2D? _capsuleVsCapsule(
  Collider a,
  double ax,
  double ay,
  Collider b,
  double bx,
  double by,
) {
  final (a0, a1) = _capsuleEndpoints(a, ax, ay);
  final (b0, b1) = _capsuleEndpoints(b, bx, by);
  // Sample endpoints and mutual projections deterministically.
  Contact2D? deepest;
  for (final p in [a0, a1]) {
    final (qbX, qbY) = _closestPointOnSegment(p.$1, p.$2, b0.$1, b0.$2, b1.$1, b1.$2);
    final hit = _circleVsCircle(p.$1, p.$2, a.radius, qbX, qbY, b.radius);
    if (hit != null &&
        (deepest == null || hit.penetration > deepest.penetration)) {
      deepest = hit;
    }
  }
  for (final q in [b0, b1]) {
    final (paX, paY) = _closestPointOnSegment(q.$1, q.$2, a0.$1, a0.$2, a1.$1, a1.$2);
    final hit = _circleVsCircle(paX, paY, a.radius, q.$1, q.$2, b.radius);
    if (hit != null &&
        (deepest == null || hit.penetration > deepest.penetration)) {
      deepest = hit;
    }
  }
  return deepest;
}

Contact2D? _segmentVsCircle(
  Collider seg,
  double ax,
  double ay,
  double bx,
  double by,
  double br,
) {
  final verts = seg.vertices;
  if (verts == null || verts.length < 2) return null;
  final cosA = math.cos(seg.angle);
  final sinA = math.sin(seg.angle);
  Contact2D? deepest;
  for (var i = 0; i < verts.length - 1; i++) {
    final (x0, y0) = verts[i];
    final (x1, y1) = verts[i + 1];
    final wx0 = ax + x0 * cosA - y0 * sinA;
    final wy0 = ay + x0 * sinA + y0 * cosA;
    final wx1 = ax + x1 * cosA - y1 * sinA;
    final wy1 = ay + x1 * sinA + y1 * cosA;
    final (cx, cy) = _closestPointOnSegment(bx, by, wx0, wy0, wx1, wy1);
    final hit = _circleVsCircle(cx, cy, seg.halfWidth, bx, by, br);
    if (hit != null &&
        (deepest == null || hit.penetration > deepest.penetration)) {
      deepest = hit;
    }
  }
  return deepest;
}

List<(double, double)>? _asWorldPolygon(Collider c, double x, double y) {
  final cosA = math.cos(c.angle);
  final sinA = math.sin(c.angle);
  switch (c.shape) {
    case ColliderShape.aabb:
      return [
        (x - c.halfWidth, y - c.halfHeight),
        (x + c.halfWidth, y - c.halfHeight),
        (x + c.halfWidth, y + c.halfHeight),
        (x - c.halfWidth, y + c.halfHeight),
      ];
    case ColliderShape.obb:
      final corners = [
        (-c.halfWidth, -c.halfHeight),
        (c.halfWidth, -c.halfHeight),
        (c.halfWidth, c.halfHeight),
        (-c.halfWidth, c.halfHeight),
      ];
      return [
        for (final (lx, ly) in corners)
          (x + lx * cosA - ly * sinA, y + lx * sinA + ly * cosA),
      ];
    case ColliderShape.polygon:
      final verts = c.vertices;
      if (verts == null || verts.length < 3) return null;
      return [
        for (final (lx, ly) in verts)
          (x + lx * cosA - ly * sinA, y + lx * sinA + ly * cosA),
      ];
    default:
      return null;
  }
}

(double min, double max) _project(
  List<(double, double)> poly,
  double ax,
  double ay,
) {
  var minP = double.infinity;
  var maxP = double.negativeInfinity;
  for (final (px, py) in poly) {
    final p = px * ax + py * ay;
    if (p < minP) minP = p;
    if (p > maxP) maxP = p;
  }
  return (minP, maxP);
}

Contact2D? _polygonVsPolygon(
  List<(double, double)> a,
  List<(double, double)> b,
) {
  var minOverlap = double.infinity;
  var bestNx = 1.0;
  var bestNy = 0.0;

  bool testAxes(List<(double, double)> poly) {
    for (var i = 0; i < poly.length; i++) {
      final (x0, y0) = poly[i];
      final (x1, y1) = poly[(i + 1) % poly.length];
      final ex = x1 - x0;
      final ey = y1 - y0;
      final len = math.sqrt(ex * ex + ey * ey);
      if (len < 1e-12) continue;
      final nx = -ey / len;
      final ny = ex / len;
      final (aMin, aMax) = _project(a, nx, ny);
      final (bMin, bMax) = _project(b, nx, ny);
      final overlap = math.min(aMax, bMax) - math.max(aMin, bMin);
      if (overlap <= 0) return false;
      if (overlap < minOverlap) {
        minOverlap = overlap;
        bestNx = nx;
        bestNy = ny;
      }
    }
    return true;
  }

  if (!testAxes(a) || !testAxes(b)) return null;

  var acx = 0.0, acy = 0.0, bcx = 0.0, bcy = 0.0;
  for (final (x, y) in a) {
    acx += x;
    acy += y;
  }
  acx /= a.length;
  acy /= a.length;
  for (final (x, y) in b) {
    bcx += x;
    bcy += y;
  }
  bcx /= b.length;
  bcy /= b.length;

  if ((bcx - acx) * bestNx + (bcy - acy) * bestNy < 0) {
    bestNx = -bestNx;
    bestNy = -bestNy;
  }
  return Contact2D(
    normalX: bestNx,
    normalY: bestNy,
    penetration: minOverlap,
    contactX: (acx + bcx) * 0.5,
    contactY: (acy + bcy) * 0.5,
  );
}

Contact2D? _polygonVsCircle(
  List<(double, double)> poly,
  double cx,
  double cy,
  double r,
) {
  var inside = false;
  var bestDistSq = double.infinity;
  var bestQx = 0.0;
  var bestQy = 0.0;

  for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
    final (xi, yi) = poly[i];
    final (xj, yj) = poly[j];
    final intersect = ((yi > cy) != (yj > cy)) &&
        (cx < (xj - xi) * (cy - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) + xi);
    if (intersect) inside = !inside;

    final (qx, qy) = _closestPointOnSegment(cx, cy, xi, yi, xj, yj);
    final dx = cx - qx;
    final dy = cy - qy;
    final dSq = dx * dx + dy * dy;
    if (dSq < bestDistSq) {
      bestDistSq = dSq;
      bestQx = qx;
      bestQy = qy;
    }
  }

  if (!inside && bestDistSq >= r * r) return null;
  final d = math.sqrt(bestDistSq);
  var nx = d > 1e-12 ? (cx - bestQx) / d : 1.0;
  var ny = d > 1e-12 ? (cy - bestQy) / d : 0.0;
  if (inside) {
    nx = -nx;
    ny = -ny;
  }
  return Contact2D(
    normalX: nx,
    normalY: ny,
    penetration: inside ? r + d : r - d,
    contactX: bestQx,
    contactY: bestQy,
  );
}
