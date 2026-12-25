import 'dart:typed_data';

/// Result of a 2D line-segment intersection test.
class SegmentHit2D {
  /// Creates an intersection result at `(x, y)` with normalized parameters [t]
  /// along segment A and [u] along segment B.
  const SegmentHit2D({
    required this.x,
    required this.y,
    required this.t,
    required this.u,
  });

  /// World X coordinate of the crossing point.
  final double x;

  /// World Y coordinate of the crossing point.
  final double y;

  /// Normalized intersection position along the first segment (`0..1`).
  final double t;

  /// Normalized intersection position along the second segment (`0..1`).
  final double u;
}

/// Computes the strict interior intersection between segments
/// `(ax, ay) -> (bx, by)` and `(cx, cy) -> (dx, dy)`.
///
/// Returns `null` when the segments are parallel, collinear, or do not cross
/// strictly inside `(0, 1)`.
SegmentHit2D? segmentIntersection2D(
  double ax,
  double ay,
  double bx,
  double by,
  double cx,
  double cy,
  double dx,
  double dy,
) {
  final abx = bx - ax;
  final aby = by - ay;
  final cdx = dx - cx;
  final cdy = dy - cy;

  final denom = abx * cdy - aby * cdx;
  if (denom.abs() < 1e-7) return null;

  final acx = cx - ax;
  final acy = cy - ay;
  final invDenom = 1.0 / denom;

  final t = (acx * cdy - acy * cdx) * invDenom;
  if (t <= 0.0 || t >= 1.0) return null;

  final u = (acx * aby - acy * abx) * invDenom;
  if (u <= 0.0 || u >= 1.0) return null;

  return SegmentHit2D(
    x: ax + abx * t,
    y: ay + aby * t,
    t: t,
    u: u,
  );
}

/// Zero-allocation ray-casting point-in-polygon check over a closed loop
/// slicing `(xs, ys)` from [startIndex] + 1 up to [endIndex], closed through
/// `(closeX, closeY)`.
bool pointInClosedTrail2D(
  double px,
  double py,
  Float64List xs,
  Float64List ys, {
  required int startIndex,
  required int endIndex,
  required double closeX,
  required double closeY,
}) {
  if (endIndex <= startIndex + 2 || endIndex > xs.length || endIndex > ys.length) {
    return false;
  }
  var inside = false;
  var jx = closeX;
  var jy = closeY;
  for (var i = startIndex + 1; i < endIndex; i++) {
    final ix = xs[i];
    final iy = ys[i];
    final denom = jy - iy;
    final intersects =
        ((iy > py) != (jy > py)) &&
        (px < (jx - ix) * (py - iy) / (denom == 0 ? 1e-9 : denom) + ix);
    if (intersects) inside = !inside;
    jx = ix;
    jy = iy;
  }
  final denom = jy - closeY;
  final intersects =
      ((closeY > py) != (jy > py)) &&
      (px < (jx - closeX) * (py - closeY) / (denom == 0 ? 1e-9 : denom) + closeX);
  if (intersects) inside = !inside;
  return inside;
}
