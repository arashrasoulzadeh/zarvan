import 'dart:math' as math;

import 'spatial_hash.dart';
import 'verlet_rope.dart';

/// Deterministic 2D circular rigid body with linear/angular velocity, mass,
/// moment of inertia, restitution, and drag.
class RigidBody2D {
  /// Creates a circular rigid body at `(x, y)`.
  RigidBody2D({
    required this.x,
    required this.y,
    this.vx = 0,
    this.vy = 0,
    this.angle = 0,
    this.angularVel = 0,
    this.radius = 15.0,
    this.mass = 1.0,
    this.restitution = 0.65,
    this.linearDrag = 0.85,
    this.angularDrag = 1.4,
    this.isStatic = false,
    this.isKinematic = false,
    this.collisionLayer = 1,
    this.collisionMask = -1,
    this.tag = '',
  }) : invMass = (isStatic || isKinematic || mass <= 0) ? 0.0 : 1.0 / mass,
       inertia = (isStatic || isKinematic || mass <= 0)
           ? 0.0
           : 0.5 * mass * radius * radius,
       invInertia = (isStatic || isKinematic || mass <= 0 || radius <= 0)
           ? 0.0
           : 2.0 / (mass * radius * radius);

  /// World X coordinate.
  double x;

  /// World Y coordinate.
  double y;

  /// Linear velocity along X.
  double vx;

  /// Linear velocity along Y.
  double vy;

  /// Rotation angle in radians.
  double angle;

  /// Angular velocity in radians per second.
  double angularVel;

  /// Circle collision radius in world units.
  double radius;

  /// Body mass (ignored when [isStatic] is true).
  double mass;

  /// Precomputed inverse mass (`0` for static bodies).
  double invMass;

  /// Moment of inertia for a uniform solid disc (`0.5 * m * r^2`).
  double inertia;

  /// Precomputed inverse moment of inertia (`0` for static bodies).
  double invInertia;

  /// Bounce coefficient in `[0, 1]`.
  double restitution;

  /// Exponential linear velocity damping rate per second.
  double linearDrag;

  /// Exponential angular velocity damping rate per second.
  double angularDrag;

  /// Static bodies never move or receive impulses.
  bool isStatic;

  /// Kinematic bodies move at their assigned velocity without receiving
  /// forces or collision impulses.
  bool isKinematic;

  /// Bitmask layer this body belongs to (default `1`).
  int collisionLayer;

  /// Bitmask of layers this body collides with (default `-1`, all layers).
  int collisionMask;

  /// Optional caller-defined tag.
  String tag;

  double _forceX = 0;
  double _forceY = 0;
  double _torque = 0;

  /// Accumulates a world-space force to be integrated during the next step.
  @pragma('vm:prefer-inline')
  void applyForce(double fx, double fy) {
    if (isStatic) return;
    _forceX += fx;
    _forceY += fy;
  }

  /// Accumulates torque in world units squared.
  @pragma('vm:prefer-inline')
  void applyTorque(double t) {
    if (isStatic) return;
    _torque += t;
  }

  /// Immediately changes linear velocity by `(ix, iy) / mass`.
  @pragma('vm:prefer-inline')
  void applyImpulse(double ix, double iy) {
    if (isStatic) return;
    vx += ix * invMass;
    vy += iy * invMass;
  }

  /// Immediately changes angular velocity by `j / inertia`.
  @pragma('vm:prefer-inline')
  void applyAngularImpulse(double j) {
    if (isStatic) return;
    angularVel += j * invInertia;
  }

  /// Resets accumulated forces and torque.
  void clearAccumulators() {
    _forceX = 0;
    _forceY = 0;
    _torque = 0;
  }

  /// Semi-implicit Euler integration over [dt] seconds.
  void integrate(double dt) {
    if (isStatic || dt <= 0) {
      clearAccumulators();
      return;
    }

    if (isKinematic) {
      x += vx * dt;
      y += vy * dt;
      angle += angularVel * dt;
      clearAccumulators();
      return;
    }

    vx += (_forceX * invMass) * dt;
    vy += (_forceY * invMass) * dt;
    angularVel += (_torque * invInertia) * dt;

    final linDamp = math.exp(-linearDrag * dt);
    final angDamp = math.exp(-angularDrag * dt);
    vx *= linDamp;
    vy *= linDamp;
    angularVel *= angDamp;

    x += vx * dt;
    y += vy * dt;
    angle += angularVel * dt;

    clearAccumulators();
  }

  /// Serializes this body's state for snapshots, saves, and rollback.
  Map<String, dynamic> toJson() => {
    'x': x,
    'y': y,
    'vx': vx,
    'vy': vy,
    'angle': angle,
    'angularVel': angularVel,
    'radius': radius,
    'mass': mass,
    'restitution': restitution,
    'linearDrag': linearDrag,
    'angularDrag': angularDrag,
    'isStatic': isStatic,
    'isKinematic': isKinematic,
    'collisionLayer': collisionLayer,
    'collisionMask': collisionMask,
    'tag': tag,
  };

  /// Restores a [RigidBody2D] from JSON produced by [toJson].
  factory RigidBody2D.fromJson(Map<String, dynamic> json) => RigidBody2D(
    x: (json['x'] as num).toDouble(),
    y: (json['y'] as num).toDouble(),
    vx: (json['vx'] as num?)?.toDouble() ?? 0,
    vy: (json['vy'] as num?)?.toDouble() ?? 0,
    angle: (json['angle'] as num?)?.toDouble() ?? 0,
    angularVel: (json['angularVel'] as num?)?.toDouble() ?? 0,
    radius: (json['radius'] as num?)?.toDouble() ?? 15.0,
    mass: (json['mass'] as num?)?.toDouble() ?? 1.0,
    restitution: (json['restitution'] as num?)?.toDouble() ?? 0.65,
    linearDrag: (json['linearDrag'] as num?)?.toDouble() ?? 0.85,
    angularDrag: (json['angularDrag'] as num?)?.toDouble() ?? 1.4,
    isStatic: json['isStatic'] as bool? ?? false,
    isKinematic: json['isKinematic'] as bool? ?? false,
    collisionLayer: (json['collisionLayer'] as num?)?.toInt() ?? 1,
    collisionMask: (json['collisionMask'] as num?)?.toInt() ?? -1,
    tag: json['tag'] as String? ?? '',
  );
}

/// Callback invoked once per colliding pair on the first solver iteration.
typedef CollisionCallback2D =
    void Function(RigidBody2D a, RigidBody2D b, double impactSpeed);

/// Pure-Dart 2D rigid-body physics world with shared [PhysicsForce] fields,
/// circle–circle impulse resolution, friction spin transfer, horizontal bounds,
/// and radial explosion shockwaves.
class RigidBodyWorld2D {
  /// Creates a rigid-body world bounded horizontally between [leftBound] and [rightBound].
  RigidBodyWorld2D({
    required this.leftBound,
    required this.rightBound,
    this.topBound,
    this.bottomBound,
    this.wallRestitution = 0.55,
    this.friction = 0.25,
    List<PhysicsForce>? forces,
  }) : forces = forces ?? [];

  /// Left horizontal wall coordinate.
  double leftBound;

  /// Right horizontal wall coordinate.
  double rightBound;

  /// Optional ceiling coordinate (`null` = unbounded).
  double? topBound;

  /// Optional floor coordinate (`null` = unbounded).
  double? bottomBound;

  /// Bounce coefficient for horizontal wall rebounds.
  double wallRestitution;

  /// Coulomb friction coefficient for tangential spin transfer.
  double friction;

  /// Bodies simulated in this world.
  final List<RigidBody2D> bodies = [];

  /// Global external forces applied to every dynamic body each step.
  final List<PhysicsForce> forces;

  final ForceAccumulator _accum = ForceAccumulator();
  SpatialHash? _broadphase;
  double _broadphaseCellSize = 0;
  double _broadphaseWidth = 0;

  /// Optional collision listener fired once per contacting pair per step.
  CollisionCallback2D? onCollision;

  /// Registers [body] in the world.
  void add(RigidBody2D body) => bodies.add(body);

  /// Removes [body] from the world.
  void remove(RigidBody2D body) => bodies.remove(body);

  /// Removes all bodies from the world.
  void clear() => bodies.clear();

  /// Serializes world bounds, material defaults, and all bodies for save/rollback.
  Map<String, dynamic> toJson() => {
    'leftBound': leftBound,
    'rightBound': rightBound,
    if (topBound != null) 'topBound': topBound,
    if (bottomBound != null) 'bottomBound': bottomBound,
    'wallRestitution': wallRestitution,
    'friction': friction,
    'bodies': [for (final b in bodies) b.toJson()],
  };

  /// Restores bodies and bounds from JSON produced by [toJson].
  /// Force fields remain owned by the caller.
  void restoreFromJson(Map<String, dynamic> json) {
    leftBound = (json['leftBound'] as num).toDouble();
    rightBound = (json['rightBound'] as num).toDouble();
    topBound = (json['topBound'] as num?)?.toDouble();
    bottomBound = (json['bottomBound'] as num?)?.toDouble();
    wallRestitution = (json['wallRestitution'] as num?)?.toDouble() ?? 0.55;
    friction = (json['friction'] as num?)?.toDouble() ?? 0.25;
    bodies.clear();
    final raw = (json['bodies'] as List?) ?? const [];
    for (final entry in raw) {
      bodies.add(RigidBody2D.fromJson(entry as Map<String, dynamic>));
    }
  }

  /// Applies a radial impulse shockwave to all dynamic bodies inside [radius].
  void applyRadialExplosion({
    required double cx,
    required double cy,
    required double radius,
    required double impulseStrength,
    RigidBody2D? ignore,
  }) {
    final rSq = radius * radius;
    for (var i = 0; i < bodies.length; i++) {
      final b = bodies[i];
      if (b.isStatic || identical(b, ignore)) continue;
      final dx = b.x - cx;
      final dy = b.y - cy;
      final dSq = dx * dx + dy * dy;
      if (dSq >= rSq || dSq < 1e-6) continue;
      final dist = math.sqrt(dSq);
      final falloff = 1.0 - dist / radius;
      final mag = impulseStrength * falloff * falloff;
      b.applyImpulse((dx / dist) * mag, (dy / dist) * mag);
      b.applyAngularImpulse((dx >= 0 ? 1 : -1) * mag * 0.45);
    }
  }

  /// Advances forces, integrates bodies, and resolves wall and pair collisions.
  void step(double dt, {double time = 0.0, int velocityIterations = 2}) {
    if (dt <= 0) return;
    final clampedDt = dt < (1 / 25) ? dt : (1 / 25);
    final forceCount = forces.length;

    for (var i = 0; i < bodies.length; i++) {
      final b = bodies[i];
      if (b.isStatic) continue;

      if (forceCount > 0 && !b.isKinematic) {
        _accum.reset();
        for (var f = 0; f < forceCount; f++) {
          forces[f].apply(
            x: b.x,
            y: b.y,
            vx: b.vx,
            vy: b.vy,
            mass: b.mass,
            time: time,
            out: _accum,
          );
        }
        b.applyForce(_accum.fx, _accum.fy);
      }

      b.integrate(clampedDt);

      final minX = leftBound + b.radius;
      final maxX = rightBound - b.radius;
      if (b.x < minX) {
        b.x = minX;
        if (b.vx < 0) {
          b.vx = -b.vx * wallRestitution;
          b.angularVel += b.vy * 0.015;
        }
      } else if (b.x > maxX) {
        b.x = maxX;
        if (b.vx > 0) {
          b.vx = -b.vx * wallRestitution;
          b.angularVel -= b.vy * 0.015;
        }
      }
      if (topBound != null) {
        final minY = topBound! + b.radius;
        if (b.y < minY) {
          b.y = minY;
          if (b.vy < 0) b.vy = -b.vy * wallRestitution;
        }
      }
      if (bottomBound != null) {
        final maxY = bottomBound! - b.radius;
        if (b.y > maxY) {
          b.y = maxY;
          if (b.vy > 0) b.vy = -b.vy * wallRestitution;
        }
      }
    }

    final count = bodies.length;
    void resolvePair(int i, int j, int iter) {
      final a = bodies[i];
      final b = bodies[j];
      if ((a.isStatic || a.isKinematic) && (b.isStatic || b.isKinematic)) return;
      if ((a.collisionLayer & b.collisionMask) == 0 ||
          (b.collisionLayer & a.collisionMask) == 0) {
        return;
      }

      final dx = b.x - a.x;
      final dy = b.y - a.y;
      final minDist = a.radius + b.radius;
      final distSq = dx * dx + dy * dy;
      if (distSq >= minDist * minDist) return;

      final dist = distSq > 1e-9 ? math.sqrt(distSq) : 0.001;
      final nx = dx / dist;
      final ny = dy / dist;
      final invMassSum = a.invMass + b.invMass;
      if (invMassSum <= 0) return;

      final penetration = minDist - dist;
      const slop = 0.25;
      const percent = 0.72;
      if (penetration > slop) {
        final corr = ((penetration - slop) / invMassSum) * percent;
        if (!a.isStatic) {
          a.x -= nx * corr * a.invMass;
          a.y -= ny * corr * a.invMass;
        }
        if (!b.isStatic) {
          b.x += nx * corr * b.invMass;
          b.y += ny * corr * b.invMass;
        }
      }

      final rvx = b.vx - a.vx;
      final rvy = b.vy - a.vy;
      final velAlongNormal = rvx * nx + rvy * ny;
      if (velAlongNormal > 0) return;

      final e = math.min(a.restitution, b.restitution);
      final jNormal = -(1.0 + e) * velAlongNormal / invMassSum;

      final ix = nx * jNormal;
      final iy = ny * jNormal;
      if (!a.isStatic) {
        a.vx -= ix * a.invMass;
        a.vy -= iy * a.invMass;
      }
      if (!b.isStatic) {
        b.vx += ix * b.invMass;
        b.vy += iy * b.invMass;
      }

      final tx = -ny;
      final ty = nx;
      final vt = rvx * tx + rvy * ty;
      final jt = (-vt / invMassSum).clamp(
        -jNormal * friction,
        jNormal * friction,
      );
      if (!a.isStatic) {
        a.vx -= tx * jt * a.invMass;
        a.vy -= ty * jt * a.invMass;
        a.angularVel -= jt * a.radius * a.invInertia * 0.6;
      }
      if (!b.isStatic) {
        b.vx += tx * jt * b.invMass;
        b.vy += ty * jt * b.invMass;
        b.angularVel += jt * b.radius * b.invInertia * 0.6;
      }

      if (iter == 0 && onCollision != null) {
        onCollision!(a, b, -velAlongNormal);
      }
    }

    if (count > 64) {
      var maxR = 1.0;
      for (var i = 0; i < count; i++) {
        if (bodies[i].radius > maxR) maxR = bodies[i].radius;
      }
      final cellSize = maxR * 2.5;
      final worldW = math.max(1.0, rightBound - leftBound);
      var hash = _broadphase;
      if (hash == null ||
          _broadphaseCellSize != cellSize ||
          _broadphaseWidth != worldW) {
        hash = _broadphase = SpatialHash(
          cellSize: cellSize,
          worldWidth: worldW,
          expectedCapacity: count,
        );
        _broadphaseCellSize = cellSize;
        _broadphaseWidth = worldW;
      }
      for (var iter = 0; iter < velocityIterations; iter++) {
        hash.clear();
        for (var i = 0; i < count; i++) {
          final b = bodies[i];
          hash.insert(i, b.x - leftBound, b.y);
        }
        hash.forEachNearbyPair((i, j) => resolvePair(i, j, iter));
      }
    } else {
      for (var iter = 0; iter < velocityIterations; iter++) {
        for (var i = 0; i < count; i++) {
          for (var j = i + 1; j < count; j++) {
            resolvePair(i, j, iter);
          }
        }
      }
    }
  }
}
