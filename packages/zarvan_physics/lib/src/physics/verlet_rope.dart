import 'dart:math' as math;
import 'dart:typed_data';

/// Mutable force accumulator passed to [PhysicsForce.apply] to avoid
/// per-particle heap allocations during physics substeps.
class ForceAccumulator {
  /// Accumulated horizontal force.
  double fx = 0;

  /// Accumulated vertical force.
  double fy = 0;

  /// Resets both components to zero before evaluating forces for a body/node.
  @pragma('vm:prefer-inline')
  void reset() {
    fx = 0;
    fy = 0;
  }

  /// Adds a force vector `(x, y)` to the accumulator.
  @pragma('vm:prefer-inline')
  void add(double x, double y) {
    fx += x;
    fy += y;
  }
}

/// Extensible force contract shared by [VerletRope] nodes and
/// `RigidBodyWorld2D` bodies (gravity, drag, wind, vortices, custom fields).
abstract class PhysicsForce {
  /// Adds this force's contribution at `(x, y)` with velocity `(vx, vy)` and
  /// [mass] into [out] at simulation timestamp [time].
  void apply({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double mass,
    required double time,
    required ForceAccumulator out,
  });
}

/// Constant directional acceleration force (`F = m * g`).
class GravityForce extends PhysicsForce {
  /// Creates a constant gravity force in world units per second squared.
  GravityForce({this.gx = 0, this.gy = 24.0});

  /// Horizontal acceleration.
  double gx;

  /// Vertical acceleration.
  double gy;

  @override
  void apply({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double mass,
    required double time,
    required ForceAccumulator out,
  }) {
    out.add(gx * mass, gy * mass);
  }
}

/// Linear plus quadratic fluid/air drag (`F = -(c1 + c2 * |v|) * m * v`).
class FluidDragForce extends PhysicsForce {
  /// Creates a drag force with [linear] and [quadratic] damping coefficients.
  FluidDragForce({this.linear = 1.6, this.quadratic = 0.0022});

  /// Linear viscous damping coefficient.
  double linear;

  /// Quadratic aerodynamic drag coefficient.
  double quadratic;

  @override
  void apply({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double mass,
    required double time,
    required ForceAccumulator out,
  }) {
    final speedSq = vx * vx + vy * vy;
    if (speedSq < 1e-8) return;
    final speed = math.sqrt(speedSq);
    final mag = (linear + quadratic * speed) * mass;
    out.add(-vx * mag, -vy * mag);
  }
}

/// Deterministic harmonic wind field for organic ribbon and particle sway.
class WindForce extends PhysicsForce {
  /// Creates a wind force with optional base flow and smooth sinusoidal gusts.
  WindForce({
    this.baseX = 0,
    this.baseY = 0,
    this.gustStrength = 18.0,
    this.frequency = 1.1,
    this.spatialScale = 0.012,
  });

  /// Constant horizontal wind acceleration.
  double baseX;

  /// Constant vertical wind acceleration.
  double baseY;

  /// Amplitude of the harmonic gust oscillation.
  double gustStrength;

  /// Angular frequency of the gust wave (radians/second).
  double frequency;

  /// Spatial wave number scaling variation across world coordinates.
  double spatialScale;

  @override
  void apply({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double mass,
    required double time,
    required ForceAccumulator out,
  }) {
    final waveX = math.sin(time * frequency + y * spatialScale);
    final waveY = math.cos(time * frequency * 0.7 + x * spatialScale) * 0.35;
    out.add(
      (baseX + waveX * gustStrength) * mass,
      (baseY + waveY * gustStrength) * mass,
    );
  }
}

/// Radial pull plus tangential swirl vortex force field with quadratic falloff.
class VortexForce extends PhysicsForce {
  /// Creates a vortex centered at `(centerX, centerY)` affecting [radius].
  VortexForce({
    required this.centerX,
    required this.centerY,
    this.radius = 120.0,
    this.pullStrength = 160.0,
    this.swirlStrength = 260.0,
    this.spinDirection = 1.0,
    this.enabled = true,
  });

  /// World X center of the vortex.
  double centerX;

  /// World Y center of the vortex.
  double centerY;

  /// Effective radius in world units.
  double radius;

  /// Peak inward radial acceleration near the rim.
  double pullStrength;

  /// Peak tangential swirl acceleration near the rim.
  double swirlStrength;

  /// `+1` for counter-clockwise swirl, `-1` for clockwise swirl.
  double spinDirection;

  /// Toggle to suspend the field without removing it from a force list.
  bool enabled;

  @override
  void apply({
    required double x,
    required double y,
    required double vx,
    required double vy,
    required double mass,
    required double time,
    required ForceAccumulator out,
  }) {
    if (!enabled || radius <= 0) return;
    final dx = centerX - x;
    final dy = centerY - y;
    final distSq = dx * dx + dy * dy;
    final rSq = radius * radius;
    if (distSq >= rSq || distSq < 1e-4) return;

    final dist = math.sqrt(distSq);
    final invDist = 1.0 / dist;
    final nx = dx * invDist;
    final ny = dy * invDist;

    final t = 1.0 - dist / radius;
    final falloff = t * t;
    final coreEase = dist < 22.0 ? dist / 22.0 : 1.0;

    final radial = pullStrength * falloff * coreEase * mass;
    final tangential = swirlStrength * falloff * coreEase * spinDirection * mass;
    out.add(nx * radial - ny * tangential, ny * radial + nx * tangential);
  }
}

/// Describes a self-intersection loop detected along a [VerletRope].
class RopeLoop {
  /// Creates a loop spanning `[startIndex, endIndex]` crossing at `(crossX, crossY)`.
  const RopeLoop({
    required this.startIndex,
    required this.endIndex,
    required this.crossX,
    required this.crossY,
  });

  /// Index of the earlier segment forming the loop.
  final int startIndex;

  /// Index of the ending vertex of the later crossing segment.
  final int endIndex;

  /// World X coordinate of the crossing point.
  final double crossX;

  /// World Y coordinate of the crossing point.
  final double crossY;
}

/// Output of one [VerletRope.step] call for coupling tension back to the head.
class VerletRopeStepResult {
  /// Creates a step summary with direct-span [tension] and restoring pull.
  const VerletRopeStepResult({
    required this.tension,
    required this.pullX,
    required this.pullY,
    required this.totalLength,
    required this.maxLength,
    this.activeLoop,
  });

  /// Direct-span ratio (`0` when slack, `1` when straight at rest length).
  final double tension;

  /// Horizontal Kelvin-Voigt restoring force acting back on the head.
  final double pullX;

  /// Vertical Kelvin-Voigt restoring force acting back on the head.
  final double pullY;

  /// Summed polyline length across all segments.
  final double totalLength;

  /// Maximum unstretched rest length (`(nodeCount - 1) * segmentLength`).
  final double maxLength;

  /// Newest self-intersection loop when `detectLoops` is enabled, or null.
  final RopeLoop? activeLoop;

  /// Whether direct-span tension is at or above the taut threshold (`0.90`).
  bool get isTaut => tension >= 0.90;
}

/// High-performance Structure-of-Arrays (SoA) Verlet rope simulation backed by
/// contiguous [Float64List] buffers (zero per-node heap objects).
///
/// Features:
/// - Extensible [PhysicsForce] pipeline
/// - Substepped integration for stability during rapid whips and loops
/// - Alternating Gauss-Seidel distance constraints plus 2-neighbor bend stiffness
/// - Zero-allocation self-intersection [findLatestLoop] and [isPointInLoop]
/// - Radial shockwave impulse helper ([applyRadialImpulse])
/// - Two-way Kelvin-Voigt spring-damper tension feedback on the tip
class VerletRope {
  /// Creates a rope with [nodeCount] particles spaced by [segmentLength].
  VerletRope({
    this.nodeCount = 36,
    this.segmentLength = 15.2,
    this.damping = 0.992,
    this.substeps = 3,
    this.constraintIterations = 12,
    this.bendStiffness = 0.14,
    this.tensionStiffness = 280.0,
    this.tensionDamping = 6.5,
    this.maxStretchRatio = 1.03,
    List<PhysicsForce>? forces,
  }) : assert(nodeCount >= 3, 'VerletRope needs at least 3 nodes.'),
       forces = forces ?? [],
       xs = Float64List(nodeCount),
       ys = Float64List(nodeCount),
       oldXs = Float64List(nodeCount),
       oldYs = Float64List(nodeCount),
       masses = Float64List(nodeCount)..fillRange(0, nodeCount, 1.0),
       invMasses = Float64List(nodeCount)..fillRange(0, nodeCount, 1.0);

  /// Total particle count along the rope.
  final int nodeCount;

  /// Rest distance between adjacent particles in world units.
  final double segmentLength;

  /// Velocity retention multiplier per second-step group (`0..1`).
  final double damping;

  /// Number of physics substeps performed per [step] call.
  final int substeps;

  /// Number of Gauss-Seidel relaxation passes per substep.
  final int constraintIterations;

  /// Elastic stiffness opposing sharp folds between 2-apart neighbors.
  final double bendStiffness;

  /// Hookean spring constant applied when direct span exceeds `0.88 * maxLength`.
  final double tensionStiffness;

  /// Radial damping applied against outward stretching velocity when taut.
  final double tensionDamping;

  /// Maximum stretch ratio permitted by [clampHeadPosition].
  final double maxStretchRatio;

  /// Active external/ambient forces applied to free particles each substep.
  final List<PhysicsForce> forces;

  /// Contiguous X positions for all particles.
  final Float64List xs;

  /// Contiguous Y positions for all particles.
  final Float64List ys;

  /// Previous X positions for Verlet velocity reconstruction.
  final Float64List oldXs;

  /// Previous Y positions for Verlet velocity reconstruction.
  final Float64List oldYs;

  /// Particle masses.
  final Float64List masses;

  /// Precomputed inverse particle masses.
  final Float64List invMasses;

  final ForceAccumulator _accum = ForceAccumulator();
  double _lastTension = 0;

  /// Maximum unstretched length of the rope.
  double get maxLength => (nodeCount - 1) * segmentLength;

  /// Most recent direct-span tension ratio.
  double get lastTension => _lastTension;

  /// Places particles evenly between `(anchorX, anchorY)` and `(headX, headY)`.
  void reset(double anchorX, double anchorY, double headX, double headY) {
    final denom = nodeCount - 1;
    final dx = headX - anchorX;
    final dy = headY - anchorY;
    for (var i = 0; i < nodeCount; i++) {
      final t = i / denom;
      final px = anchorX + dx * t;
      final py = anchorY + dy * t;
      xs[i] = px;
      ys[i] = py;
      oldXs[i] = px;
      oldYs[i] = py;
    }
    _lastTension = 0;
  }

  /// Applies a radial impulse to all free particles within [radius] of `(cx, cy)`.
  void applyRadialImpulse({
    required double cx,
    required double cy,
    required double radius,
    required double strength,
    required double dt,
  }) {
    final last = nodeCount - 1;
    final rSq = radius * radius;
    final invR = radius > 0 ? 1.0 / radius : 0.0;
    for (var i = 1; i < last; i++) {
      final dx = xs[i] - cx;
      final dy = ys[i] - cy;
      final dSq = dx * dx + dy * dy;
      if (dSq >= rSq || dSq < 1e-6) continue;
      final d = math.sqrt(dSq);
      final scale = ((1.0 - d * invR) * strength * invMasses[i] * dt) / d;
      oldXs[i] -= dx * scale;
      oldYs[i] -= dy * scale;
    }
  }

  /// Advances the Verlet chain by [dt] seconds with pinned endpoints.
  VerletRopeStepResult step(
    double dt, {
    required double anchorX,
    required double anchorY,
    required double headX,
    required double headY,
    double headVx = 0.0,
    double headVy = 0.0,
    double time = 0.0,
    bool detectLoops = true,
  }) {
    if (dt <= 0) {
      final tipDx = headX - anchorX;
      final tipDy = headY - anchorY;
      final tipDist = math.sqrt(tipDx * tipDx + tipDy * tipDy);
      return VerletRopeStepResult(
        tension: maxLength > 0 ? tipDist / maxLength : 0,
        pullX: 0,
        pullY: 0,
        totalLength: _polylineLength(),
        maxLength: maxLength,
        activeLoop: detectLoops ? findLatestLoop() : null,
      );
    }

    final clampedDt = dt < (1 / 25) ? dt : (1 / 25);
    final stepCount = substeps > 1 ? substeps : 1;
    final subDt = clampedDt / stepCount;
    final invSubDt = 1.0 / subDt;
    final subDtSq = subDt * subDt;
    final subDamping = math.pow(damping, 1.0 / stepCount).toDouble();
    final last = nodeCount - 1;
    final rest = segmentLength;
    final bendRest = rest * 2.0;
    final bendRestSq = bendRest * bendRest;
    final maxNodeDisp = rest * 1.15;
    final maxNodeDispSq = maxNodeDisp * maxNodeDisp;
    final forceCount = forces.length;

    for (var s = 0; s < stepCount; s++) {
      final subTime = time + s * subDt;

      for (var i = 1; i < last; i++) {
        final px = xs[i];
        final py = ys[i];
        var vx = (px - oldXs[i]) * subDamping;
        var vy = (py - oldYs[i]) * subDamping;

        final dispSq = vx * vx + vy * vy;
        if (dispSq > maxNodeDispSq) {
          final scale = maxNodeDisp / math.sqrt(dispSq);
          vx *= scale;
          vy *= scale;
        }

        final estVx = vx * invSubDt;
        final estVy = vy * invSubDt;
        final m = masses[i];

        _accum.reset();
        for (var f = 0; f < forceCount; f++) {
          forces[f].apply(
            x: px,
            y: py,
            vx: estVx,
            vy: estVy,
            mass: m,
            time: subTime,
            out: _accum,
          );
        }

        final im = invMasses[i];
        oldXs[i] = px;
        oldYs[i] = py;
        xs[i] = px + vx + (_accum.fx * im) * subDtSq;
        ys[i] = py + vy + (_accum.fy * im) * subDtSq;
      }

      for (var iter = 0; iter < constraintIterations; iter++) {
        xs[0] = anchorX;
        ys[0] = anchorY;
        xs[last] = headX;
        ys[last] = headY;

        final forward = (iter & 1) == 0;
        if (forward) {
          for (var i = 0; i < last; i++) {
            _solveDistance(i, i + 1, rest, last);
          }
        } else {
          for (var i = last - 1; i >= 0; i--) {
            _solveDistance(i, i + 1, rest, last);
          }
        }

        if (bendStiffness > 0 && forward) {
          for (var i = 0; i < last - 1; i++) {
            final ib = i + 2;
            final dx = xs[ib] - xs[i];
            final dy = ys[ib] - ys[i];
            final distSq = dx * dx + dy * dy;
            if (distSq < 1e-9 || distSq >= bendRestSq) continue;
            final dist = math.sqrt(distSq);
            final diff = ((dist - bendRest) / dist) * bendStiffness;
            if (i == 0) {
              xs[ib] -= dx * diff;
              ys[ib] -= dy * diff;
            } else if (ib == last) {
              xs[i] += dx * diff;
              ys[i] += dy * diff;
            } else {
              final half = diff * 0.5;
              xs[i] += dx * half;
              ys[i] += dy * half;
              xs[ib] -= dx * half;
              ys[ib] -= dy * half;
            }
          }
        }
      }
    }

    xs[0] = anchorX;
    ys[0] = anchorY;
    oldXs[0] = anchorX;
    oldYs[0] = anchorY;
    xs[last] = headX;
    ys[last] = headY;
    oldXs[last] = headX;
    oldYs[last] = headY;

    final tipDx = headX - anchorX;
    final tipDy = headY - anchorY;
    final tipDist = math.sqrt(tipDx * tipDx + tipDy * tipDy);
    final tension = maxLength > 0 ? tipDist / maxLength : 0.0;
    _lastTension = tension;

    var pullX = 0.0;
    var pullY = 0.0;
    final tautStart = maxLength * 0.88;
    if (tipDist > tautStart && tipDist > 1e-6) {
      final invDist = 1.0 / tipDist;
      final nx = tipDx * invDist;
      final ny = tipDy * invDist;
      final over = tipDist - tautStart;
      final radialVel = headVx * nx + headVy * ny;
      final dampTerm = radialVel > 0 ? radialVel * tensionDamping : 0.0;
      final force = over * tensionStiffness + dampTerm;
      if (force > 0) {
        pullX = -nx * force;
        pullY = -ny * force;
      }
    }

    return VerletRopeStepResult(
      tension: tension,
      pullX: pullX,
      pullY: pullY,
      totalLength: _polylineLength(),
      maxLength: maxLength,
      activeLoop: detectLoops ? findLatestLoop() : null,
    );
  }

  /// Scans non-adjacent segments from head backward and returns the newest
  /// self-intersection [RopeLoop], or null when no loop exists.
  RopeLoop? findLatestLoop() {
    final segCount = nodeCount - 1;
    if (segCount < 6) return null;

    for (var i = segCount - 1; i >= 4; i--) {
      final ax = xs[i];
      final ay = ys[i];
      final bx = xs[i + 1];
      final by = ys[i + 1];
      final abx = bx - ax;
      final aby = by - ay;

      for (var j = i - 4; j >= 0; j--) {
        final cx = xs[j];
        final cy = ys[j];
        final dx = xs[j + 1];
        final dy = ys[j + 1];
        final cdx = dx - cx;
        final cdy = dy - cy;

        final denom = abx * cdy - aby * cdx;
        if (denom.abs() < 1e-7) continue;

        final acx = cx - ax;
        final acy = cy - ay;
        final invDenom = 1.0 / denom;
        final t = (acx * cdy - acy * cdx) * invDenom;
        if (t <= 0.0 || t >= 1.0) continue;

        final u = (acx * aby - acy * abx) * invDenom;
        if (u <= 0.0 || u >= 1.0) continue;

        return RopeLoop(
          startIndex: j,
          endIndex: i + 1,
          crossX: ax + abx * t,
          crossY: ay + aby * t,
        );
      }
    }
    return null;
  }

  /// Ray-casting point-in-loop test against [loop] on the current rope nodes.
  bool isPointInLoop(double px, double py, RopeLoop loop) {
    final start = loop.startIndex;
    final end = loop.endIndex;
    if (end <= start + 2 || end >= nodeCount) return false;

    var inside = false;
    var jx = loop.crossX;
    var jy = loop.crossY;

    for (var i = start + 1; i < end; i++) {
      final ix = xs[i];
      final iy = ys[i];
      final intersects =
          ((iy > py) != (jy > py)) &&
          (px <
              (jx - ix) * (py - iy) / ((jy - iy) == 0 ? 1e-9 : (jy - iy)) + ix);
      if (intersects) inside = !inside;
      jx = ix;
      jy = iy;
    }

    final ix = loop.crossX;
    final iy = loop.crossY;
    final intersects =
        ((iy > py) != (jy > py)) &&
        (px <
            (jx - ix) * (py - iy) / ((jy - iy) == 0 ? 1e-9 : (jy - iy)) + ix);
    if (intersects) inside = !inside;
    return inside;
  }

  /// Clamps a candidate tip position to `maxLength * maxStretchRatio` from anchor.
  (double x, double y, bool clamped) clampHeadPosition({
    required double anchorX,
    required double anchorY,
    required double headX,
    required double headY,
  }) {
    final limit = maxLength * maxStretchRatio;
    final dx = headX - anchorX;
    final dy = headY - anchorY;
    final distSq = dx * dx + dy * dy;
    if (distSq <= limit * limit || distSq < 1e-12) {
      return (headX, headY, false);
    }
    final scale = limit / math.sqrt(distSq);
    return (anchorX + dx * scale, anchorY + dy * scale, true);
  }

  @pragma('vm:prefer-inline')
  void _solveDistance(int ia, int ib, double rest, int last) {
    final dx = xs[ib] - xs[ia];
    final dy = ys[ib] - ys[ia];
    final distSq = dx * dx + dy * dy;
    if (distSq < 1e-12) {
      if (ib < last) ys[ib] += rest * 0.3;
      return;
    }
    final dist = math.sqrt(distSq);
    final diff = (dist - rest) / dist;
    if (ia == 0) {
      xs[ib] -= dx * diff;
      ys[ib] -= dy * diff;
    } else if (ib == last) {
      xs[ia] += dx * diff;
      ys[ia] += dy * diff;
    } else {
      final half = diff * 0.5;
      xs[ia] += dx * half;
      ys[ia] += dy * half;
      xs[ib] -= dx * half;
      ys[ib] -= dy * half;
    }
  }

  double _polylineLength() {
    var sum = 0.0;
    for (var i = 0; i < nodeCount - 1; i++) {
      final dx = xs[i + 1] - xs[i];
      final dy = ys[i + 1] - ys[i];
      sum += math.sqrt(dx * dx + dy * dy);
    }
    return sum;
  }

  /// Clamps every rope node above [floorY] (screen/world Y pointing downward)
  /// and damps horizontal sliding velocity by [friction] (`0..1`).
  void resolveFloor(double floorY, {double friction = 0.85}) {
    final damp = friction.clamp(0.0, 1.0);
    for (var i = 0; i < nodeCount; i++) {
      if (ys[i] > floorY) {
        final vx = xs[i] - oldXs[i];
        ys[i] = floorY;
        oldYs[i] = floorY;
        oldXs[i] = xs[i] - vx * damp;
      }
    }
  }

  /// Pushes every rope node outside a circular world obstacle centered at
  /// ([cx], [cy]) with [radius].
  void resolveCircleObstacle(double cx, double cy, double radius) {
    if (radius <= 0) return;
    final rSq = radius * radius;
    for (var i = 0; i < nodeCount; i++) {
      final dx = xs[i] - cx;
      final dy = ys[i] - cy;
      final dSq = dx * dx + dy * dy;
      if (dSq >= rSq) continue;
      if (dSq < 1e-12) {
        ys[i] = cy - radius;
        continue;
      }
      final dist = math.sqrt(dSq);
      final scale = radius / dist;
      xs[i] = cx + dx * scale;
      ys[i] = cy + dy * scale;
    }
  }

  /// Tears/splits this rope at node [index] into two independent [VerletRope]
  /// instances while preserving current positions and velocities.
  ///
  /// Requires `index >= 2` and `nodeCount - index >= 3` so both halves satisfy
  /// `VerletRope`'s minimum node count (`>= 3`).
  (VerletRope, VerletRope) splitAt(int index) {
    final leftCount = index + 1;
    final rightCount = nodeCount - index;
    if (leftCount < 3 || rightCount < 3) {
      throw ArgumentError(
        'Cannot split VerletRope($nodeCount) at $index: both halves need >= 3 nodes.',
      );
    }
    VerletRope slice(int start, int count) {
      final half = VerletRope(
        nodeCount: count,
        segmentLength: segmentLength,
        damping: damping,
        substeps: substeps,
        constraintIterations: constraintIterations,
        bendStiffness: bendStiffness,
        tensionStiffness: tensionStiffness,
        tensionDamping: tensionDamping,
        maxStretchRatio: maxStretchRatio,
        forces: List<PhysicsForce>.from(forces),
      );
      for (var i = 0; i < count; i++) {
        half.xs[i] = xs[start + i];
        half.ys[i] = ys[start + i];
        half.oldXs[i] = oldXs[start + i];
        half.oldYs[i] = oldYs[start + i];
        half.masses[i] = masses[start + i];
        half.invMasses[i] = invMasses[start + i];
      }
      return half;
    }

    return (slice(0, leftCount), slice(index, rightCount));
  }
}
