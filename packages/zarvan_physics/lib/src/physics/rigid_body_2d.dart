import 'dart:math' as math;

import 'package:zarvan_core/zarvan_core.dart';

import 'collision_shapes_2d.dart';
import 'spatial_hash.dart';
import 'verlet_rope.dart';

/// Persistent contact manifold cached between consecutive steps for
/// warm-starting normal and tangential impulses.
class ContactManifold2D {
  ContactManifold2D({
    required this.normalX,
    required this.normalY,
    required this.penetration,
    required this.contactX,
    required this.contactY,
    this.accumulatedNormal = 0.0,
    this.accumulatedTangent = 0.0,
  });

  double normalX;
  double normalY;
  double penetration;
  double contactX;
  double contactY;
  double accumulatedNormal;
  double accumulatedTangent;
}

/// Deterministic 2D rigid body with linear/angular velocity, mass, moment of
/// inertia, restitution, per-body friction, sleeping, optional non-circle
/// [Collider] shape, and drag.
class RigidBody2D {
  /// Creates a rigid body at `(x, y)`.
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
    this.friction = 0.25,
    this.linearDrag = 0.85,
    this.angularDrag = 1.4,
    this.isStatic = false,
    this.isKinematic = false,
    this.allowSleep = false,
    this.isSleeping = false,
    this.sleepThreshold = 4.0,
    this.collisionLayer = 1,
    this.collisionMask = -1,
    this.shape,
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

  /// Per-body Coulomb friction coefficient (`>= 0`).
  double friction;

  /// Exponential linear velocity damping rate per second.
  double linearDrag;

  /// Exponential angular velocity damping rate per second.
  double angularDrag;

  /// Static bodies never move or receive impulses.
  bool isStatic;

  /// Kinematic bodies move at their assigned velocity without receiving
  /// forces or collision impulses.
  bool isKinematic;

  /// Whether low-speed dynamic bodies may enter sleep to skip integration.
  bool allowSleep;

  /// Whether this body is currently asleep.
  bool isSleeping;

  /// Speed below which a sleep-eligible body accumulates sleep time.
  double sleepThreshold;

  /// Accumulated time spent below [sleepThreshold].
  double sleepTimer = 0.0;

  /// Optional non-circle collision shape (when null, uses [radius] circle).
  Collider? shape;

  /// Bitmask layer this body belongs to (default `1`).
  int collisionLayer;

  /// Bitmask of layers this body collides with (default `-1`, all layers).
  int collisionMask;

  /// Optional caller-defined tag.
  String tag;

  /// Wakes a sleeping body immediately.
  void wake() {
    isSleeping = false;
    sleepTimer = 0.0;
  }

  /// Effective bounding radius accounting for optional [shape].
  double get effectiveRadius => shape?.boundingRadius ?? radius;

  double _forceX = 0;
  double _forceY = 0;
  double _torque = 0;

  /// Accumulates a world-space force to be integrated during the next step.
  @pragma('vm:prefer-inline')
  void applyForce(double fx, double fy) {
    if (isStatic) return;
    if (isSleeping && (fx != 0 || fy != 0)) wake();
    _forceX += fx;
    _forceY += fy;
  }

  /// Accumulates torque in world units squared.
  @pragma('vm:prefer-inline')
  void applyTorque(double t) {
    if (isStatic) return;
    if (isSleeping && t != 0) wake();
    _torque += t;
  }

  /// Immediately changes linear velocity by `(ix, iy) / mass`.
  @pragma('vm:prefer-inline')
  void applyImpulse(double ix, double iy) {
    if (isStatic) return;
    if (isSleeping && (ix != 0 || iy != 0)) wake();
    vx += ix * invMass;
    vy += iy * invMass;
  }

  /// Immediately changes angular velocity by `j / inertia`.
  @pragma('vm:prefer-inline')
  void applyAngularImpulse(double j) {
    if (isStatic) return;
    if (isSleeping && j != 0) wake();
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
    if (isStatic || isSleeping || dt <= 0) {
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

    if (allowSleep) {
      final speedSq = vx * vx + vy * vy;
      if (speedSq <= sleepThreshold * sleepThreshold &&
          angularVel.abs() <= 0.1) {
        sleepTimer += dt;
        if (sleepTimer >= 0.5) {
          vx = 0;
          vy = 0;
          angularVel = 0;
          isSleeping = true;
        }
      } else {
        sleepTimer = 0;
      }
    }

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
    'friction': friction,
    'linearDrag': linearDrag,
    'angularDrag': angularDrag,
    'isStatic': isStatic,
    'isKinematic': isKinematic,
    if (allowSleep) 'allowSleep': allowSleep,
    if (isSleeping) 'isSleeping': isSleeping,
    if (sleepTimer != 0) 'sleepTimer': sleepTimer,
    'collisionLayer': collisionLayer,
    'collisionMask': collisionMask,
    if (shape != null) 'shape': shape!.toJson(),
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
    friction: (json['friction'] as num?)?.toDouble() ?? 0.25,
    linearDrag: (json['linearDrag'] as num?)?.toDouble() ?? 0.85,
    angularDrag: (json['angularDrag'] as num?)?.toDouble() ?? 1.4,
    isStatic: json['isStatic'] as bool? ?? false,
    isKinematic: json['isKinematic'] as bool? ?? false,
    allowSleep: json['allowSleep'] as bool? ?? false,
    isSleeping: json['isSleeping'] as bool? ?? false,
    collisionLayer: (json['collisionLayer'] as num?)?.toInt() ?? 1,
    collisionMask: (json['collisionMask'] as num?)?.toInt() ?? -1,
    shape: json['shape'] is Map<String, dynamic>
        ? Collider.fromJson(json['shape'] as Map<String, dynamic>)
        : null,
    tag: json['tag'] as String? ?? '',
  )..sleepTimer = (json['sleepTimer'] as num?)?.toDouble() ?? 0.0;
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
    this.tileMap,
    this.tileMapOriginX = 0.0,
    this.tileMapOriginY = 0.0,
    this.enableCcd = false,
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

  /// Default Coulomb friction coefficient for tangential spin transfer.
  double friction;

  /// Optional solid [TileMap] collided against dynamic bodies.
  TileMap? tileMap;

  /// World-space top-left X of [tileMap].
  double tileMapOriginX;

  /// World-space top-left Y of [tileMap].
  double tileMapOriginY;

  /// Enables sub-stepped continuous collision detection for fast bodies.
  bool enableCcd;

  /// Bodies simulated in this world.
  final List<RigidBody2D> bodies = [];

  /// Global external forces applied to every dynamic body each step.
  final List<PhysicsForce> forces;

  /// Persistent contact manifolds keyed by `(i << 20) | j` for warm-starting.
  final Map<int, ContactManifold2D> manifolds = {};
  final Set<int> _activeManifoldKeys = {};

  final ForceAccumulator _accum = ForceAccumulator();
  SpatialHash? _broadphase;
  double _broadphaseCellSize = 0;
  double _broadphaseWidth = 0;

  /// Optional collision listener fired once per contacting pair per step.
  CollisionCallback2D? onCollision;

  /// Registers [body] in the world.
  void add(RigidBody2D body) => bodies.add(body);

  /// Removes [body] from the world.
  void remove(RigidBody2D body) {
    bodies.remove(body);
    manifolds.clear();
  }

  /// Removes all bodies and cached manifolds from the world.
  void clear() {
    bodies.clear();
    manifolds.clear();
  }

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
    manifolds.clear();
    final raw = (json['bodies'] as List?) ?? const [];
    for (final entry in raw) {
      bodies.add(RigidBody2D.fromJson(entry as Map<String, dynamic>));
    }
  }

  /// Creates a deterministic snapshot map suitable for rollback buffers.
  Map<String, dynamic> captureSnapshot() => toJson();

  /// Restores state from a snapshot created by [captureSnapshot].
  void restoreSnapshot(Map<String, dynamic> snapshot) =>
      restoreFromJson(snapshot);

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

  /// Advances forces, integrates bodies, and resolves wall, tilemap, and pair
  /// collisions (with optional CCD substepping and manifold warm-starting).
  void step(double dt, {double time = 0.0, int velocityIterations = 2}) {
    if (dt <= 0) return;
    final clampedDt = dt < (1 / 25) ? dt : (1 / 25);

    var substeps = 1;
    if (enableCcd) {
      for (var i = 0; i < bodies.length; i++) {
        final b = bodies[i];
        if (b.isStatic || b.isSleeping) continue;
        final speed = math.sqrt(b.vx * b.vx + b.vy * b.vy);
        final stepDist = speed * clampedDt;
        final limit = math.max(1.0, b.effectiveRadius * 0.5);
        if (stepDist > limit) {
          final needed = (stepDist / limit).ceil().clamp(1, 8);
          if (needed > substeps) substeps = needed;
        }
      }
    }

    final subDt = clampedDt / substeps;
    for (var s = 0; s < substeps; s++) {
      _stepSingle(subDt, time: time + s * subDt, velocityIterations: velocityIterations);
    }
  }

  void _stepSingle(double dt, {required double time, required int velocityIterations}) {
    final forceCount = forces.length;
    final map = tileMap;

    for (var i = 0; i < bodies.length; i++) {
      final b = bodies[i];
      if (b.isStatic) continue;

      if (forceCount > 0 && !b.isKinematic && !b.isSleeping) {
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

      b.integrate(dt);
      if (b.isSleeping) continue;

      final boundR = b.effectiveRadius;
      final minX = leftBound + boundR;
      final maxX = rightBound - boundR;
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
        final minY = topBound! + boundR;
        if (b.y < minY) {
          b.y = minY;
          if (b.vy < 0) b.vy = -b.vy * wallRestitution;
        }
      }
      if (bottomBound != null) {
        final maxY = bottomBound! - boundR;
        if (b.y > maxY) {
          b.y = maxY;
          if (b.vy > 0) b.vy = -b.vy * wallRestitution;
        }
      }

      if (map != null && !b.isKinematic) {
        _resolveTileMap(b, map);
      }
    }

    final count = bodies.length;
    final activeManifoldKeys = _activeManifoldKeys..clear();

    void resolvePair(int i, int j, int iter) {
      final a = bodies[i];
      final b = bodies[j];
      if ((a.isStatic || a.isKinematic) && (b.isStatic || b.isKinematic)) return;
      if (a.isSleeping && b.isSleeping) return;
      if ((a.collisionLayer & b.collisionMask) == 0 ||
          (b.collisionLayer & a.collisionMask) == 0) {
        return;
      }

      double nx, ny, penetration, contactX, contactY;
      if (a.shape != null || b.shape != null) {
        final shapeA = a.shape ?? Collider(a.radius);
        final shapeB = b.shape ?? Collider(b.radius);
        final contact = testColliderPair(shapeA, a.x, a.y, shapeB, b.x, b.y);
        if (contact == null) return;
        nx = contact.normalX;
        ny = contact.normalY;
        penetration = contact.penetration;
        contactX = contact.contactX;
        contactY = contact.contactY;
      } else {
        final dx = b.x - a.x;
        final dy = b.y - a.y;
        final minDist = a.radius + b.radius;
        final distSq = dx * dx + dy * dy;
        if (distSq >= minDist * minDist) return;
        final dist = distSq > 1e-9 ? math.sqrt(distSq) : 0.001;
        nx = dx / dist;
        ny = dy / dist;
        penetration = minDist - dist;
        contactX = a.x + nx * a.radius;
        contactY = a.y + ny * a.radius;
      }

      if (a.isSleeping) a.wake();
      if (b.isSleeping) b.wake();

      final invMassSum = a.invMass + b.invMass;
      if (invMassSum <= 0) return;

      final lo = i < j ? i : j;
      final hi = i < j ? j : i;
      final pairKey = (lo << 20) | hi;
      activeManifoldKeys.add(pairKey);
      final manifold = manifolds[pairKey];

      // Warm-start previous step's accumulated impulse on iteration 0.
      if (iter == 0 && manifold != null) {
        final warmNormal = manifold.accumulatedNormal * 0.5;
        final tx = -nx;
        final ty = ny;
        final warmTan = manifold.accumulatedTangent * 0.5;
        final wx = nx * warmNormal + tx * warmTan;
        final wy = ny * warmNormal + ty * warmTan;
        if (!a.isStatic && !a.isKinematic) {
          a.vx -= wx * a.invMass;
          a.vy -= wy * a.invMass;
        }
        if (!b.isStatic && !b.isKinematic) {
          b.vx += wx * b.invMass;
          b.vy += wy * b.invMass;
        }
      }

      const slop = 0.25;
      const percent = 0.72;
      if (penetration > slop) {
        final corr = ((penetration - slop) / invMassSum) * percent;
        if (!a.isStatic && !a.isKinematic) {
          a.x -= nx * corr * a.invMass;
          a.y -= ny * corr * a.invMass;
        }
        if (!b.isStatic && !b.isKinematic) {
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
      if (!a.isStatic && !a.isKinematic) {
        a.vx -= ix * a.invMass;
        a.vy -= iy * a.invMass;
      }
      if (!b.isStatic && !b.isKinematic) {
        b.vx += ix * b.invMass;
        b.vy += iy * b.invMass;
      }

      final mu = math.sqrt(math.max(0.0, a.friction) * math.max(0.0, b.friction));
      final tx = -ny;
      final ty = nx;
      final vt = rvx * tx + rvy * ty;
      final jt = (-vt / invMassSum).clamp(-jNormal * mu, jNormal * mu);
      if (!a.isStatic && !a.isKinematic) {
        a.vx -= tx * jt * a.invMass;
        a.vy -= ty * jt * a.invMass;
        a.angularVel -= jt * a.radius * a.invInertia * 0.6;
      }
      if (!b.isStatic && !b.isKinematic) {
        b.vx += tx * jt * b.invMass;
        b.vy += ty * jt * b.invMass;
        b.angularVel += jt * b.radius * b.invInertia * 0.6;
      }

      if (manifold == null) {
        manifolds[pairKey] = ContactManifold2D(
          normalX: nx,
          normalY: ny,
          penetration: penetration,
          contactX: contactX,
          contactY: contactY,
          accumulatedNormal: jNormal,
          accumulatedTangent: jt,
        );
      } else {
        manifold
          ..normalX = nx
          ..normalY = ny
          ..penetration = penetration
          ..contactX = contactX
          ..contactY = contactY
          ..accumulatedNormal = jNormal
          ..accumulatedTangent = jt;
      }

      if (iter == 0 && onCollision != null) {
        onCollision!(a, b, -velAlongNormal);
      }
    }

    if (count > 64) {
      var maxR = 1.0;
      for (var i = 0; i < count; i++) {
        final er = bodies[i].effectiveRadius;
        if (er > maxR) maxR = er;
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

    manifolds.removeWhere((k, _) => !activeManifoldKeys.contains(k));
  }

  void _resolveTileMap(RigidBody2D b, TileMap map) {
    final r = b.effectiveRadius;
    final tw = map.tileWidth;
    final th = map.tileHeight;
    final minCol = ((b.x - r - tileMapOriginX) / tw).floor().clamp(0, map.cols - 1);
    final maxCol = ((b.x + r - tileMapOriginX) / tw).floor().clamp(0, map.cols - 1);
    final minRow = ((b.y - r - tileMapOriginY) / th).floor().clamp(0, map.rows - 1);
    final maxRow = ((b.y + r - tileMapOriginY) / th).floor().clamp(0, map.rows - 1);

    for (var row = minRow; row <= maxRow; row++) {
      for (var col = minCol; col <= maxCol; col++) {
        if (!map.solidTileIds.contains(map.tileAt(col, row))) continue;
        final rx0 = tileMapOriginX + col * tw;
        final ry0 = tileMapOriginY + row * th;
        final rx1 = rx0 + tw;
        final ry1 = ry0 + th;
        final cx = b.x.clamp(rx0, rx1);
        final cy = b.y.clamp(ry0, ry1);
        final dx = b.x - cx;
        final dy = b.y - cy;
        final dSq = dx * dx + dy * dy;
        if (dSq >= r * r) continue;
        final dist = dSq > 1e-9 ? math.sqrt(dSq) : 0.001;
        final nx = dSq > 1e-9 ? dx / dist : 0.0;
        final ny = dSq > 1e-9 ? dy / dist : -1.0;
        final pen = r - dist;
        b.x += nx * pen;
        b.y += ny * pen;
        final vn = b.vx * nx + b.vy * ny;
        if (vn < 0) {
          b.vx -= (1.0 + math.min(b.restitution, wallRestitution)) * vn * nx;
          b.vy -= (1.0 + math.min(b.restitution, wallRestitution)) * vn * ny;
        }
      }
    }
  }
}

/// [SnapshotExtension] adapter that lets a [RigidBodyWorld2D] participate
/// automatically in [WorldSnapshot] capture/restore and [RollbackSession]
/// rewind/reconciliation without coupling `zarvan_core` to `zarvan_physics`.
class RigidBodyWorldSnapshotExtension implements SnapshotExtension {
  RigidBodyWorldSnapshotExtension(
    this.rigidWorld, {
    this.key = 'rigid_body_world_2d',
  });

  final RigidBodyWorld2D rigidWorld;

  @override
  final String key;

  @override
  Map<String, dynamic> capture() => rigidWorld.captureSnapshot();

  @override
  void restore(Map<String, dynamic> data) => rigidWorld.restoreSnapshot(data);
}
