import 'dart:math' as math;

/// One-way or bidirectional navigation jump link between two polygons.
class NavOffMeshLink {
  const NavOffMeshLink({
    required this.targetPolygonId,
    required this.cost,
    this.bidirectional = true,
  });

  final int targetPolygonId;
  final double cost;
  final bool bidirectional;
}

/// Convex walkable polygon node in a [NavMesh2D].
class NavPolygon2D {
  NavPolygon2D({
    required this.id,
    required this.vertices,
    List<int>? neighbors,
    List<NavOffMeshLink>? offMeshLinks,
    this.blocked = false,
  }) : neighbors = neighbors ?? [],
       offMeshLinks = offMeshLinks ?? [],
       centroid = _computeCentroid(vertices);

  final int id;
  final List<(double x, double y)> vertices;
  final List<int> neighbors;
  final List<NavOffMeshLink> offMeshLinks;
  final (double x, double y) centroid;

  /// Dynamic obstacle toggle (when true, A* skips this polygon).
  bool blocked;

  static (double, double) _computeCentroid(List<(double, double)> verts) {
    if (verts.isEmpty) return (0.0, 0.0);
    var sx = 0.0;
    var sy = 0.0;
    for (final (x, y) in verts) {
      sx += x;
      sy += y;
    }
    return (sx / verts.length, sy / verts.length);
  }

  /// Standard ray-casting point-in-polygon check.
  bool containsPoint(double px, double py) {
    var inside = false;
    for (var i = 0, j = vertices.length - 1; i < vertices.length; j = i++) {
      final (xi, yi) = vertices[i];
      final (xj, yj) = vertices[j];
      final cross = ((yi > py) != (yj > py)) &&
          (px < (xj - xi) * (py - yi) / ((yj - yi) == 0 ? 1e-12 : (yj - yi)) + xi);
      if (cross) inside = !inside;
    }
    return inside;
  }
}

/// Polygon-based 2D navigation mesh supporting deterministic A*, off-mesh
/// links, and dynamic obstacle toggles.
class NavMesh2D {
  NavMesh2D(Iterable<NavPolygon2D> polygons) {
    for (final p in polygons) {
      _polygons[p.id] = p;
    }
    for (final p in _polygons.values) {
      for (final link in p.offMeshLinks) {
        if (link.bidirectional) {
          final target = _polygons[link.targetPolygonId];
          if (target != null &&
              !target.offMeshLinks.any((l) => l.targetPolygonId == p.id)) {
            target.offMeshLinks.add(
              NavOffMeshLink(
                targetPolygonId: p.id,
                cost: link.cost,
                bidirectional: false,
              ),
            );
          }
        }
      }
    }
  }

  final Map<int, NavPolygon2D> _polygons = {};

  /// Looks up a polygon by [id].
  NavPolygon2D? polygonById(int id) => _polygons[id];

  /// All polygons currently registered in this mesh.
  Iterable<NavPolygon2D> get polygons => _polygons.values;

  /// Dynamically marks a polygon blocked/walkable (e.g. closed door/obstacle).
  void setObstacleBlocked(int polygonId, bool blocked) {
    _polygons[polygonId]?.blocked = blocked;
  }

  /// Finds the polygon containing `(x, y)`, or `null` if outside the mesh.
  NavPolygon2D? findPolygonAt(double x, double y) {
    for (final p in _polygons.values) {
      if (!p.blocked && p.containsPoint(x, y)) return p;
    }
    return null;
  }

  /// Finds a deterministic world-space path from `(fromX, fromY)` to
  /// `(toX, toY)` across polygon adjacency and off-mesh links.
  List<(double x, double y)> findPath({
    required double fromX,
    required double fromY,
    required double toX,
    required double toY,
  }) {
    final start = findPolygonAt(fromX, fromY);
    final goal = findPolygonAt(toX, toY);
    if (start == null || goal == null) return const [];
    if (start.id == goal.id) return [(toX, toY)];

    final gScore = <int, double>{start.id: 0.0};
    final fScore = <int, double>{
      start.id: _dist(start.centroid.$1, start.centroid.$2, goal.centroid.$1, goal.centroid.$2),
    };
    final cameFrom = <int, int>{};
    final heap = _NavMinHeap()..push(start.id, fScore[start.id]!);
    final closed = <int>{};

    while (heap.isNotEmpty) {
      final bestId = heap.pop();
      if (!closed.add(bestId)) continue;
      if (bestId == goal.id) {
        final polyPath = <NavPolygon2D>[];
        var cur = goal.id;
        while (cur != start.id) {
          polyPath.add(_polygons[cur]!);
          cur = cameFrom[cur]!;
        }
        polyPath.add(start);
        final out = <(double, double)>[];
        for (var i = polyPath.length - 2; i >= 1; i--) {
          out.add(polyPath[i].centroid);
        }
        out.add((toX, toY));
        return out;
      }

      final current = _polygons[bestId]!;
      final baseG = gScore[bestId]!;

      void relax(int nextId, double stepCost) {
        if (closed.contains(nextId)) return;
        final next = _polygons[nextId];
        if (next == null || next.blocked) return;
        final tentativeG = baseG + stepCost;
        if (tentativeG < (gScore[nextId] ?? double.infinity)) {
          cameFrom[nextId] = bestId;
          gScore[nextId] = tentativeG;
          final f =
              tentativeG +
              _dist(next.centroid.$1, next.centroid.$2, goal.centroid.$1, goal.centroid.$2);
          fScore[nextId] = f;
          heap.push(nextId, f);
        }
      }

      for (final nId in current.neighbors) {
        final n = _polygons[nId];
        if (n == null) continue;
        relax(
          nId,
          _dist(current.centroid.$1, current.centroid.$2, n.centroid.$1, n.centroid.$2),
        );
      }
      for (final link in current.offMeshLinks) {
        relax(link.targetPolygonId, link.cost);
      }
    }

    return const [];
  }

  static double _dist(double x1, double y1, double x2, double y2) {
    final dx = x2 - x1;
    final dy = y2 - y1;
    return math.sqrt(dx * dx + dy * dy);
  }
}

class _NavMinHeap {
  final List<int> _ids = [];
  final List<double> _fs = [];

  bool get isNotEmpty => _ids.isNotEmpty;

  void push(int id, double f) {
    var i = _ids.length;
    _ids.add(id);
    _fs.add(f);
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (_fs[p] < f || (_fs[p] == f && _ids[p] <= id)) break;
      _ids[i] = _ids[p];
      _fs[i] = _fs[p];
      i = p;
    }
    _ids[i] = id;
    _fs[i] = f;
  }

  int pop() {
    final top = _ids[0];
    final lastId = _ids.removeLast();
    final lastF = _fs.removeLast();
    final len = _ids.length;
    if (len > 0) {
      var i = 0;
      while (true) {
        final left = (i << 1) + 1;
        if (left >= len) break;
        var best = left;
        final right = left + 1;
        if (right < len &&
            (_fs[right] < _fs[left] ||
                (_fs[right] == _fs[left] && _ids[right] < _ids[left]))) {
          best = right;
        }
        if (_fs[best] < lastF ||
            (_fs[best] == lastF && _ids[best] < lastId)) {
          _ids[i] = _ids[best];
          _fs[i] = _fs[best];
          i = best;
        } else {
          break;
        }
      }
      _ids[i] = lastId;
      _fs[i] = lastF;
    }
    return top;
  }
}

/// Agent kinematic snapshot used by [computeRvoVelocity].
class RvoAgent {
  const RvoAgent({
    required this.x,
    required this.y,
    required this.vx,
    required this.vy,
    required this.radius,
    this.maxSpeed = 120.0,
  });

  final double x;
  final double y;
  final double vx;
  final double vy;
  final double radius;
  final double maxSpeed;
}

/// Deterministic reciprocal velocity-obstacle (RVO) avoidance solver.
///
/// Samples candidate velocities around `(preferredVx, preferredVy)` and picks
/// the lowest-penalty velocity that avoids predicted collisions with
/// [neighbors] within [timeHorizon] seconds.
(double vx, double vy) computeRvoVelocity({
  required RvoAgent agent,
  required List<RvoAgent> neighbors,
  required double preferredVx,
  required double preferredVy,
  double timeHorizon = 1.5,
  int radialSamples = 12,
  double? maxNeighborDist,
}) {
  if (neighbors.isEmpty) return (preferredVx, preferredVy);
  final maxDistSq = maxNeighborDist == null
      ? double.infinity
      : maxNeighborDist * maxNeighborDist;

  double penalty(double cvx, double cvy) {
    final dpx = cvx - preferredVx;
    final dpy = cvy - preferredVy;
    var score = math.sqrt(dpx * dpx + dpy * dpy);
    for (var i = 0; i < neighbors.length; i++) {
      final n = neighbors[i];
      final relX = n.x - agent.x;
      final relY = n.y - agent.y;
      if (relX * relX + relY * relY > maxDistSq) continue;
      // Reciprocal average velocity in RVO space.
      final rvx = (cvx + agent.vx) * 0.5 - n.vx;
      final rvy = (cvy + agent.vy) * 0.5 - n.vy;
      final combinedR = agent.radius + n.radius;
      final rSpeedSq = rvx * rvx + rvy * rvy;
      if (rSpeedSq < 1e-6) continue;
      final ttc = ((relX * rvx + relY * rvy) / rSpeedSq).clamp(0.0, timeHorizon);
      final cx = relX - rvx * ttc;
      final cy = relY - rvy * ttc;
      final distSq = cx * cx + cy * cy;
      if (distSq < combinedR * combinedR) {
        final dist = math.sqrt(distSq);
        final penetration = (combinedR - dist) / combinedR;
        final urgency = 1.0 - (ttc / (timeHorizon + 1e-6));
        score += 500.0 * (0.25 + urgency) * (0.5 + penetration);
      }
    }
    return score;
  }

  var bestVx = preferredVx;
  var bestVy = preferredVy;
  var bestScore = penalty(preferredVx, preferredVy);

  if (bestScore > math.sqrt(0) && radialSamples > 0) {
    final baseSpeed = math.min(
      agent.maxSpeed,
      math.max(20.0, math.sqrt(preferredVx * preferredVx + preferredVy * preferredVy)),
    );
    for (final speedScale in [1.0, 0.5]) {
      final speed = baseSpeed * speedScale;
      for (var i = 0; i < radialSamples; i++) {
        final a = (i * 2.0 * math.pi) / radialSamples;
        final cvx = math.cos(a) * speed;
        final cvy = math.sin(a) * speed;
        final s = penalty(cvx, cvy);
        if (s < bestScore) {
          bestScore = s;
          bestVx = cvx;
          bestVy = cvy;
        }
      }
    }
  }
  return (bestVx, bestVy);
}
